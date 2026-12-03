/**
 * resendWebhook.ts
 * ─────────────────────────────────────────────────────────────────────────────
 * Webhook de Resend: guarda en Firestore los emails rebotados, las quejas de
 * spam, los retrasos de entrega y los envíos fallidos, para que aparezcan en el
 * informe diario (informeSaludDiario) y en el documento afectado.
 *
 * Eventos: email.bounced, email.complained, email.delivery_delayed, email.failed
 * (los demás se aceptan con 200 y se ignoran).
 *
 * CONFIGURACIÓN (una vez, sin desplegar nada más):
 *   1. Resend → Webhooks → Add endpoint:
 *        https://europe-west1-planeaapp-4bea4.cloudfunctions.net/resendWebhook
 *      con los eventos anteriores.
 *   2. Copiar su «Signing secret» (whsec_…) a Secret Manager:
 *        firebase functions:secrets:set RESEND_WEBHOOK_SECRET
 *
 * Seguridad: firma Svix (cabeceras svix-id, svix-timestamp, svix-signature)
 * verificada con HMAC-SHA256 y tolerancia de 5 minutos.
 * ─────────────────────────────────────────────────────────────────────────────
 */

import * as admin from "firebase-admin";
import * as crypto from "crypto";
import { onRequest } from "firebase-functions/v2/https";
import { COL_REGISTRO_EMAILS, registrarIncidencia } from "./utils/saludEnvios";
import { RESEND_WEBHOOK_SECRET } from "./config/secretos";

const REGION = "europe-west1";
export const COL_EVENTOS_RESEND = "eventos_resend";

const TIPOS_GUARDADOS = new Set([
  "email.bounced",
  "email.complained",
  "email.delivery_delayed",
  "email.failed",
]);

const TOLERANCIA_SEGUNDOS = 5 * 60;

/** Verifica la firma Svix que usa Resend. Exportada para poder probarla. */
export function verificarFirmaSvix(opts: {
  secreto: string;
  id: string;
  timestamp: string;
  firmas: string;
  cuerpo: Buffer | string;
  ahoraSeg?: number;
}): boolean {
  const { secreto, id, timestamp, firmas } = opts;
  if (!secreto || !id || !timestamp || !firmas) return false;
  const ts = Number(timestamp);
  const ahora = opts.ahoraSeg ?? Math.floor(Date.now() / 1000);
  if (!Number.isFinite(ts) || Math.abs(ahora - ts) > TOLERANCIA_SEGUNDOS) return false;

  const clave = Buffer.from(secreto.startsWith("whsec_") ? secreto.slice(6) : secreto, "base64");
  const cuerpo = typeof opts.cuerpo === "string" ? opts.cuerpo : opts.cuerpo.toString("utf8");
  const esperada = Buffer.from(
    crypto.createHmac("sha256", clave).update(`${id}.${timestamp}.${cuerpo}`).digest("base64")
  );

  // La cabecera puede traer varias firmas: "v1,xxx v1,yyy"
  return firmas.split(" ").some((parte) => {
    const [version, firma] = parte.split(",");
    if (version !== "v1" || !firma) return false;
    const recibida = Buffer.from(firma);
    return recibida.length === esperada.length && crypto.timingSafeEqual(recibida, esperada);
  });
}

function textoDetalle(tipo: string, data: Record<string, any>): string {
  if (tipo === "email.bounced") {
    const b = data.bounce || {};
    return [b.type, b.subType, b.message].filter(Boolean).join(" · ") || "Rebotado";
  }
  if (tipo === "email.failed") return (data.failed?.reason as string) || "Envío fallido";
  if (tipo === "email.complained") return "El destinatario lo marcó como spam";
  if (tipo === "email.delivery_delayed") return "Entrega retrasada";
  return tipo;
}

export const resendWebhook = onRequest(
  { region: REGION, cors: false, secrets: [RESEND_WEBHOOK_SECRET] },
  async (req, res) => {
    if (req.method !== "POST") { res.status(405).send("POST only"); return; }

    const secreto = (RESEND_WEBHOOK_SECRET.value() || "").trim();
    if (!secreto) {
      await registrarIncidencia({
        origen: "resendWebhook", tipo: "sin_clave",
        detalle: "RESEND_WEBHOOK_SECRET vacío: no se pueden verificar los eventos de Resend",
      });
      // 500 → Resend reintenta y el evento no se pierde cuando se configure.
      res.status(500).send("Webhook no configurado");
      return;
    }

    const svixId = String(req.headers["svix-id"] || "");
    const cuerpo = (req as unknown as { rawBody?: Buffer }).rawBody;
    const valida = !!cuerpo && verificarFirmaSvix({
      secreto,
      id: svixId,
      timestamp: String(req.headers["svix-timestamp"] || ""),
      firmas: String(req.headers["svix-signature"] || ""),
      cuerpo,
    });
    if (!valida) {
      await registrarIncidencia({
        origen: "resendWebhook", tipo: "firma_invalida",
        detalle: "Evento de Resend con firma inválida o caducada. ¿RESEND_WEBHOOK_SECRET es el del endpoint?",
      });
      res.status(401).send("Firma inválida");
      return;
    }

    const evento = (req.body || {}) as { type?: string; created_at?: string; data?: Record<string, any> };
    const tipo = String(evento.type || "");
    if (!TIPOS_GUARDADOS.has(tipo)) {
      res.status(200).json({ recibido: true, ignorado: tipo });
      return;
    }

    const data = evento.data || {};
    const emailId = String(data.email_id || "");
    const detalle = textoDetalle(tipo, data);
    const db = admin.firestore();

    try {
      // ¿Qué email era? (registro_emails guarda el id de Resend de cada envío)
      let registro: Record<string, any> | null = null;
      if (emailId) {
        const snap = await db.collection(COL_REGISTRO_EMAILS)
          .where("resend_id", "==", emailId).limit(1).get();
        if (!snap.empty) registro = snap.docs[0].data();
      }

      // svix-id como id del documento: los reintentos de Resend no duplican.
      await db.collection(COL_EVENTOS_RESEND).doc(svixId || db.collection(COL_EVENTOS_RESEND).doc().id).set({
        tipo,
        email_id: emailId || null,
        destinatario: Array.isArray(data.to) ? data.to.join(", ") : (data.to || null),
        remitente: data.from || null,
        asunto: data.subject || null,
        detalle,
        fecha_evento: evento.created_at || null,
        funcion: registro?.funcion || null,
        tipo_email: registro?.tipo || null,
        empresa_id: registro?.empresa_id || null,
        doc_path: registro?.doc_path || null,
        recibido_en: admin.firestore.FieldValue.serverTimestamp(),
        expira_en: admin.firestore.Timestamp.fromDate(new Date(Date.now() + 90 * 86400000)),
      }, { merge: true });

      // Dejar constancia en el documento afectado (pedido, reserva…).
      const campo = registro?.campo as string | undefined;
      const docPath = registro?.doc_path as string | undefined;
      if (campo && docPath && (tipo === "email.bounced" || tipo === "email.failed")) {
        await db.doc(docPath).update({
          [`${campo}Enviado`]: false,
          [`${campo}Error`]: `${tipo === "email.bounced" ? "Rebotado" : "Fallido"}: ${detalle}`,
        }).catch((e) => console.error(`[resendWebhook] No se pudo actualizar ${docPath}:`, e));
      } else if (campo && docPath && tipo === "email.complained") {
        await db.doc(docPath).update({ [`${campo}Queja`]: true })
          .catch((e) => console.error(`[resendWebhook] No se pudo actualizar ${docPath}:`, e));
      }

      console.warn(`[resendWebhook] ${tipo} → ${data.to} (${emailId}): ${detalle}`);
      res.status(200).json({ recibido: true });
    } catch (e) {
      console.error("[resendWebhook] Error guardando el evento:", e);
      res.status(500).send("Error interno"); // Resend reintentará
    }
  }
);
