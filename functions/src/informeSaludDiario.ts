/**
 * informeSaludDiario.ts
 * ─────────────────────────────────────────────────────────────────────────────
 * Todos los días a las 08:00 (Europe/Madrid) revisa las últimas 24 h y envía
 * un resumen por email (DESTINATARIO) y como notificación en la app SOLO al
 * propietario de la plataforma (nunca a clientes; ver notificarPropietario).
 *
 * Revisa:
 *   1. Emails fallidos (registro_emails, lo escribe registrarEnvioEmail).
 *   2. Rebotes, quejas, retrasos y fallos que avisa Resend (eventos_resend).
 *   3. Incidencias de webhooks y procesos (incidencias): firma de Stripe
 *      inválida, claves sin configurar, errores procesando pagos…
 *   4. Pedidos web de Nazarí pagados sin email de confirmación, sin enlace
 *      del ebook o sin aviso interno.
 *   5. Pedidos marcados como enviados sin email de envío al cliente.
 *   6. Reservas confirmadas o canceladas sin email al cliente.
 *   7. Cualquier campo *Error en los documentos revisados en 4–6.
 *
 * Si todo está bien lo dice en una línea. Cada revisión que no se pueda hacer
 * aparece como problema (nunca se omite en silencio). El resultado se guarda en
 * informes_salud/{AAAA-MM-DD}.
 * ─────────────────────────────────────────────────────────────────────────────
 */

import * as admin from "firebase-admin";
import { onSchedule } from "firebase-functions/v2/scheduler";
import { enviarEmail } from "./resend_service";
import { COL_INCIDENCIAS, COL_REGISTRO_EMAILS, registrarEnvioEmail } from "./utils/saludEnvios";
import { COL_EVENTOS_RESEND } from "./resendWebhook";

const REGION = "europe-west1";
const DESTINATARIO = "info@fluixtech.com";
const VENTANA_HORAS = 24;
const NAZARI_EID = "0PoomHYDUJf5w8tDFRLhFi9iURF3";
/** Empresa de Fluix (la misma que ConstantesApp.empresaPropietariaId en la app). */
const EMPRESA_PROPIETARIA_ID = "37KyODVYpXYD04VwG3Vf";
const MAX_LINEAS = 25;

type Doc = admin.firestore.QueryDocumentSnapshot;

interface Seccion {
  titulo: string;
  lineas: string[];
}

function db() { return admin.firestore(); }

/** Ejecuta una consulta y, si falla, lo convierte en un problema visible. */
async function consultar(
  q: admin.firestore.Query, etiqueta: string, avisos: string[]
): Promise<Doc[]> {
  try {
    return (await q.get()).docs;
  } catch (e) {
    const msg = e instanceof Error ? e.message : String(e);
    console.error(`[informeSalud] No se pudo revisar ${etiqueta}:`, e);
    avisos.push(`No se pudo revisar ${etiqueta}: ${msg}`);
    return [];
  }
}

function porId(docs: Doc[]): Doc[] {
  const m = new Map<string, Doc>();
  for (const d of docs) m.set(d.ref.path, d);
  return [...m.values()];
}

function minus(s: unknown): string { return String(s ?? "").toLowerCase(); }

/** Campos cuyo nombre termina en Error/_error y tienen valor. */
function camposError(d: Doc): string[] {
  return Object.entries(d.data())
    .filter(([k, v]) => /(Error|_error)$/.test(k) && v !== null && v !== undefined && v !== "" && v !== false)
    .map(([k, v]) => `${d.ref.path} · ${k}: ${String(v).slice(0, 200)}`);
}

function ref8(id: string): string { return id.slice(0, 8).toUpperCase(); }

// ── 1–3: registros centrales ──────────────────────────────────────────────────

async function revisarRegistros(desde: admin.firestore.Timestamp, avisos: string[]) {
  const emails = await consultar(
    db().collection(COL_REGISTRO_EMAILS).where("fecha", ">=", desde), "registro_emails", avisos);
  const correctos = emails.filter((d) => d.data().exito === true).length;
  const fallidos = emails.filter((d) => d.data().exito !== true).map((d) => {
    const r = d.data();
    return `${r.funcion} · ${r.tipo} → ${r.destinatario}: ${r.error}${r.doc_path ? ` (${r.doc_path})` : ""}`;
  });

  const eventos = (await consultar(
    db().collection(COL_EVENTOS_RESEND).where("recibido_en", ">=", desde), "eventos_resend", avisos
  )).map((d) => {
    const e = d.data();
    const tipo = String(e.tipo || "").replace("email.", "");
    return `${tipo} → ${e.destinatario}: ${e.detalle}` +
      (e.funcion ? ` [${e.funcion}${e.doc_path ? ` · ${e.doc_path}` : ""}]` : "") +
      (e.asunto ? ` «${String(e.asunto).slice(0, 80)}»` : "");
  });

  const incidencias = (await consultar(
    db().collection(COL_INCIDENCIAS).where("ultima", ">=", desde), "incidencias", avisos
  )).map((d) => {
    const i = d.data();
    return `${i.origen} · ${i.tipo} ×${i.contador ?? 1}: ${i.ultimo_detalle}`;
  });

  return { correctos, fallidos, eventos, incidencias };
}

// ── 4: pedidos web de Nazarí ──────────────────────────────────────────────────

async function revisarNazari(desde: admin.firestore.Timestamp, avisos: string[], errores: string[]) {
  const col = db().collection("empresas").doc(NAZARI_EID).collection("pedidos_web_nazari");
  const docs = porId([
    ...await consultar(col.where("fecha_pago", ">=", desde), "pedidos Nazarí (fecha_pago)", avisos),
    ...await consultar(col.where("fecha_creacion", ">=", desde), "pedidos Nazarí (fecha_creacion)", avisos),
  ]);
  const lineas: string[] = [];
  for (const d of docs) {
    const p = d.data();
    errores.push(...camposError(d));
    if (p.estado_pago !== "pagado" || p.metodo_pago === "simulacion" || p.simulacion === true) continue;
    const quien = `#${ref8(d.id)} ${p.email || p.cliente_email || "(sin email)"}`;
    const items = (p.items || []) as Array<{ es_ebook?: boolean }>;
    if (!(p.email || p.cliente_email)) {
      lineas.push(`${quien}: pagado pero sin email del comprador`);
      continue;
    }
    if (items.some((i) => !i.es_ebook) && p.emailConfirmacionEnviado !== true) {
      lineas.push(`${quien}: pagado sin email de confirmación` +
        (p.emailConfirmacionError ? ` (${p.emailConfirmacionError})` : " (no se intentó)"));
    }
    if (items.some((i) => i.es_ebook) && p.emailEbookEnviado !== true) {
      lineas.push(`${quien}: ebook pagado sin enlace de descarga enviado` +
        (p.emailEbookError ? ` (${p.emailEbookError})` : ""));
    }
    if (p.emailNotificado !== true) {
      lineas.push(`${quien}: no salió el aviso interno a Nazarí`);
    }
  }
  return lineas;
}

// ── 5 y 6: pedidos y reservas de todas las empresas ──────────────────────────

async function revisarEmpresas(desde: admin.firestore.Timestamp, avisos: string[], errores: string[]) {
  const pedidos: string[] = [];
  const reservas: string[] = [];
  const empresas = await consultar(db().collection("empresas").select("nombre"), "empresas", avisos);

  for (const emp of empresas) {
    const base = emp.ref;
    const nombre = String(emp.data().nombre || emp.id);

    const peds = porId([
      ...await consultar(base.collection("pedidos").where("fecha_actualizacion", ">=", desde),
        `pedidos de ${nombre}`, avisos),
    ]);
    for (const d of peds) {
      const p = d.data();
      errores.push(...camposError(d));
      const correo = p.cliente_correo || p.cliente_email;
      if (p.estado === "enviado" && correo && p.emailEnvioEnviado !== true) {
        pedidos.push(`${nombre} · pedido ${d.id} (${correo}): enviado sin email de envío` +
          (p.emailEnvioError ? ` (${p.emailEnvioError})` : " (no se intentó)"));
      }
    }

    const ress = porId([
      ...await consultar(base.collection("reservas").where("fecha_modificacion", ">=", desde),
        `reservas de ${nombre} (fecha_modificacion)`, avisos),
      ...await consultar(base.collection("reservas").where("fecha_creacion", ">=", desde),
        `reservas de ${nombre} (fecha_creacion)`, avisos),
    ]);
    for (const d of ress) {
      const r = d.data();
      errores.push(...camposError(d));
      const correo = r.email_cliente || r.correo_cliente || r.usuario_email || r.cliente_email || r.email;
      if (!correo) continue;
      const estado = minus(r.estado);
      const notificada = r.email_cliente_notificado === true;
      if (estado === "confirmada" && !notificada && r.emailConfirmacionEnviado !== true) {
        reservas.push(`${nombre} · reserva ${d.id} (${correo}): confirmada sin email al cliente` +
          (r.emailConfirmacionError ? ` (${r.emailConfirmacionError})` : " (no se intentó)"));
      }
      if ((estado === "cancelada" || estado === "rechazada") && !notificada && r.emailCancelacionEnviado !== true) {
        reservas.push(`${nombre} · reserva ${d.id} (${correo}): ${estado} sin email al cliente` +
          (r.emailCancelacionError ? ` (${r.emailCancelacionError})` : " (no se intentó)"));
      }
    }
  }
  return { pedidos, reservas };
}

// ── Composición y envío ───────────────────────────────────────────────────────

function recortar(lineas: string[]): string[] {
  return lineas.length > MAX_LINEAS
    ? [...lineas.slice(0, MAX_LINEAS), `… y ${lineas.length - MAX_LINEAS} más`]
    : lineas;
}

function escapar(s: string): string {
  return s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
}

function construirHtml(resumen: string, secciones: Seccion[]): string {
  const cuerpo = secciones.map((s) =>
    `<h3 style="margin:20px 0 6px;font-size:15px;color:#b91c1c;">${escapar(s.titulo)} (${s.lineas.length})</h3>` +
    `<ul style="margin:0;padding-left:18px;font-size:13px;color:#333;">` +
    recortar(s.lineas).map((l) => `<li style="margin:3px 0;">${escapar(l)}</li>`).join("") + "</ul>"
  ).join("");
  return `<!DOCTYPE html><html lang="es"><head><meta charset="UTF-8"></head>
<body style="font-family:Arial,Helvetica,sans-serif;max-width:720px;margin:0 auto;padding:16px;">
<h2 style="font-size:18px;margin:0 0 8px;">Informe de salud de Fluix</h2>
<p style="font-size:14px;margin:0 0 12px;">${escapar(resumen)}</p>${cuerpo}
<p style="color:#999;font-size:11px;margin-top:24px;">Revisión automática de las últimas ${VENTANA_HORAS} h · informeSaludDiario</p>
</body></html>`;
}

/**
 * Notificación SOLO al propietario de la plataforma, nunca a clientes.
 * Destinatarios: usuarios con es_plataforma_admin == true cuya empresa es la
 * empresa propietaria de Fluix (EMPRESA_PROPIETARIA_ID). La bandeja va a la
 * empresa propietaria y el push solo a los dispositivos de ese usuario (no a
 * todos los de la empresa), para que ningún cliente ni empleado lo reciba.
 */
async function notificarPropietario(titulo: string, cuerpo: string): Promise<void> {
  const admins = await db().collection("usuarios")
    .where("es_plataforma_admin", "==", true).get();
  const destinatarios = admins.docs.filter((a) => a.data().empresa_id === EMPRESA_PROPIETARIA_ID);
  if (destinatarios.length === 0) {
    console.error("[informeSalud] Ningún admin de plataforma en la empresa propietaria: no se notifica en la app");
    return;
  }

  try {
    await db().collection("notificaciones").doc(EMPRESA_PROPIETARIA_ID).collection("items").add({
      titulo, cuerpo, tipo: "informeSalud", modulo_destino: "",
      timestamp: admin.firestore.FieldValue.serverTimestamp(), leida: false,
    });
  } catch (e) {
    console.error("[informeSalud] No se pudo escribir la notificación en la bandeja:", e);
  }

  const tokens = new Set<string>();
  for (const a of destinatarios) {
    const t = a.data().token_dispositivo as string | undefined;
    if (t && t.length > 10) tokens.add(t);
    try {
      const disp = await db().collection("empresas").doc(EMPRESA_PROPIETARIA_ID)
        .collection("dispositivos").doc(a.id).get();
      const td = disp.data()?.token as string | undefined;
      if (td && td.length > 10 && disp.data()?.activo !== false) tokens.add(td);
    } catch (e) {
      console.error(`[informeSalud] No se pudo leer el dispositivo de ${a.id}:`, e);
    }
  }
  if (tokens.size === 0) {
    console.warn("[informeSalud] Sin dispositivos del propietario: solo bandeja y email");
    return;
  }
  try {
    const r = await admin.messaging().sendEachForMulticast({
      tokens: [...tokens],
      notification: { title: titulo, body: cuerpo.split("\n")[0] },
      data: { tipo: "informe_salud" },
    });
    if (r.failureCount > 0) console.warn(`[informeSalud] Push: ${r.failureCount} de ${tokens.size} fallidos`);
  } catch (e) {
    console.error("[informeSalud] Error enviando el push:", e);
  }
}

export async function generarInformeSalud(): Promise<{ problemas: number; resumen: string }> {
  const ahora = new Date();
  const desde = admin.firestore.Timestamp.fromDate(new Date(ahora.getTime() - VENTANA_HORAS * 3600000));
  const avisos: string[] = [];
  const errores: string[] = [];

  const reg = await revisarRegistros(desde, avisos);
  const nazari = await revisarNazari(desde, avisos, errores);
  const emp = await revisarEmpresas(desde, avisos, errores);

  const secciones: Seccion[] = [
    { titulo: "Pedidos pagados sin email (Nazarí)", lineas: nazari },
    { titulo: "Pedidos enviados sin email de envío", lineas: emp.pedidos },
    { titulo: "Reservas sin email al cliente", lineas: emp.reservas },
    { titulo: "Emails fallidos al enviar", lineas: reg.fallidos },
    { titulo: "Rebotes, quejas y retrasos (Resend)", lineas: reg.eventos },
    { titulo: "Incidencias en webhooks y procesos", lineas: reg.incidencias },
    { titulo: "Campos *Error en documentos revisados", lineas: [...new Set(errores)] },
    { titulo: "Revisiones que no se pudieron hacer", lineas: avisos },
  ].filter((s) => s.lineas.length > 0);

  const problemas = secciones.reduce((n, s) => n + s.lineas.length, 0);
  const resumen = problemas === 0
    ? `✅ Todo en orden: ${reg.correctos} emails enviados sin fallos, rebotes ni incidencias en las últimas ${VENTANA_HORAS} h.`
    : `⚠️ ${problemas} problema${problemas !== 1 ? "s" : ""} en las últimas ${VENTANA_HORAS} h ` +
      `(${reg.correctos} emails enviados correctamente, ${reg.fallidos.length} fallidos).`;

  const fecha = ahora.toLocaleDateString("es-ES", { timeZone: "Europe/Madrid" });
  const asunto = problemas === 0
    ? `✅ Fluix ${fecha}: todo en orden`
    : `⚠️ Fluix ${fecha}: ${problemas} problema${problemas !== 1 ? "s" : ""} detectado${problemas !== 1 ? "s" : ""}`;

  // Guardar el informe (también sirve para ver el histórico).
  const idInforme = ahora.toLocaleDateString("sv-SE", { timeZone: "Europe/Madrid" });
  await db().collection("informes_salud").doc(idInforme).set({
    fecha: admin.firestore.FieldValue.serverTimestamp(),
    problemas,
    resumen,
    secciones: secciones.map((s) => ({ titulo: s.titulo, lineas: recortar(s.lineas) })),
    emails_correctos: reg.correctos,
  }).catch((e) => console.error("[informeSalud] No se pudo guardar el informe:", e));

  // Email
  const r = await enviarEmail({
    from: "Fluix Salud <noreply@fluixtech.com>",
    to: DESTINATARIO,
    subject: asunto,
    html: construirHtml(resumen, secciones),
  });
  await registrarEnvioEmail({
    funcion: "informeSaludDiario", tipo: "informe_salud", destinatario: DESTINATARIO, resultado: r,
    ref: db().collection("informes_salud").doc(idInforme), campo: "email",
  });

  // Notificación en la app (bandeja + push) solo al propietario de la plataforma.
  const cuerpoNotif = problemas === 0
    ? resumen
    : resumen + "\n" + secciones.map((s) => `• ${s.titulo}: ${s.lineas.length}`).join("\n");
  await notificarPropietario(problemas === 0 ? "✅ Fluix: todo en orden" : "⚠️ Fluix: problemas detectados", cuerpoNotif);

  console.log(`[informeSalud] ${resumen}`);
  return { problemas, resumen };
}

export const informeSaludDiario = onSchedule(
  {
    schedule: "0 8 * * *",
    timeZone: "Europe/Madrid",
    region: REGION,
    secrets: ["RESEND_API_KEY"],
    timeoutSeconds: 300,
  },
  async () => {
    await generarInformeSalud();
  }
);
