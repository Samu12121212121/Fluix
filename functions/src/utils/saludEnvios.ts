/**
 * utils/saludEnvios.ts
 * ─────────────────────────────────────────────────────────────────────────────
 * Evita los «fallos silenciosos»: cada envío de email y cada problema en un
 * webhook queda registrado en Firestore, para que el informe diario
 * (informeSaludDiario) y la app puedan verlo.
 *
 *  • registrarEnvioEmail(): tras CADA envío con Resend.
 *      - console.error si falló (lo recoge Cloud Logging / Monitoring).
 *      - En el documento afectado: <campo>Enviado, <campo>Id, <campo>At y
 *        <campo>Error (se borra si el envío sale bien).
 *      - Una línea en `registro_emails` (también los envíos correctos: el
 *        webhook de Resend usa el id para saber a qué documento afecta un rebote).
 *
 *  • registrarIncidencia(): problemas en webhooks o procesos (firma inválida,
 *    clave sin configurar, error procesando un evento…). Se agrupan por hora en
 *    `incidencias/{origen}_{tipo}_{AAAAMMDDHH}` con un contador, para no crear un
 *    documento por petición.
 * ─────────────────────────────────────────────────────────────────────────────
 */

import * as admin from "firebase-admin";
import type { EmailResult } from "../resend_service";

export const COL_REGISTRO_EMAILS = "registro_emails";
export const COL_INCIDENCIAS = "incidencias";

/** Días que se conservan los registros (campo `expira_en`, para una política TTL). */
const DIAS_CONSERVAR = 90;

function expiraEn(): admin.firestore.Timestamp {
  return admin.firestore.Timestamp.fromDate(new Date(Date.now() + DIAS_CONSERVAR * 86400000));
}

export interface RegistroEmail {
  /** Cloud Function que envía (p. ej. "stripeWebhookNazari"). */
  funcion: string;
  /** Qué email es (p. ej. "confirmacion_pedido"). */
  tipo: string;
  destinatario: string;
  resultado: EmailResult;
  empresaId?: string | null;
  /** Documento al que se refiere el email (pedido, reserva…). */
  ref?: admin.firestore.DocumentReference | null;
  /** Prefijo de los campos de estado en `ref` (p. ej. "emailConfirmacion"). */
  campo?: string;
}

/** Convierte una excepción en un EmailResult fallido. */
export function resultadoDeError(e: unknown): EmailResult {
  return { exito: false, error: e instanceof Error ? e.message : String(e) };
}

/**
 * Registra el resultado de un envío. No lanza nunca: si el propio registro
 * falla, lo deja en console.error. Devuelve `resultado.exito`.
 */
export async function registrarEnvioEmail(r: RegistroEmail): Promise<boolean> {
  const ok = r.resultado.exito === true;
  const error = ok ? null : (r.resultado.error || "Error desconocido de Resend");
  const docPath = r.ref?.path ?? null;

  if (!ok) {
    console.error(
      `❌ [email] ${r.funcion}/${r.tipo} → ${r.destinatario} FALLIDO: ${error}` +
      (docPath ? ` (doc: ${docPath})` : "")
    );
  }

  const ahora = admin.firestore.FieldValue.serverTimestamp();

  if (r.ref && r.campo) {
    const c = r.campo;
    const campos: Record<string, unknown> = ok
      ? {
          [`${c}Enviado`]: true,
          [`${c}Id`]: r.resultado.id || null,
          [`${c}At`]: ahora,
          [`${c}Error`]: admin.firestore.FieldValue.delete(),
        }
      : {
          [`${c}Enviado`]: false,
          [`${c}At`]: ahora,
          [`${c}Error`]: error,
        };
    try {
      await r.ref.update(campos);
    } catch (e) {
      const msg = e instanceof Error ? e.message.split("\n")[0] : String(e);
      console.error(`[email] No se pudo guardar el estado en ${docPath}: ${msg}`);
    }
  }

  try {
    await admin.firestore().collection(COL_REGISTRO_EMAILS).add({
      funcion: r.funcion,
      tipo: r.tipo,
      destinatario: r.destinatario,
      exito: ok,
      error,
      resend_id: r.resultado.id || null,
      empresa_id: r.empresaId || null,
      doc_path: docPath,
      campo: r.campo || null,
      fecha: ahora,
      expira_en: expiraEn(),
    });
  } catch (e) {
    console.error("[email] No se pudo escribir en registro_emails:", e);
  }

  return ok;
}

/**
 * Registra una incidencia (webhook rechazado, clave ausente, error interno…).
 * No lanza nunca.
 */
export async function registrarIncidencia(i: {
  origen: string;
  tipo: string;
  detalle: string;
  empresaId?: string | null;
  docPath?: string | null;
}): Promise<void> {
  console.error(`❌ [incidencia] ${i.origen}/${i.tipo}: ${i.detalle}`);
  const hora = new Date().toISOString().slice(0, 13).replace(/[-T]/g, "");
  const id = `${i.origen}_${i.tipo}_${hora}`.replace(/[^A-Za-z0-9_]/g, "_");
  const ahora = admin.firestore.FieldValue.serverTimestamp();
  try {
    const ref = admin.firestore().collection(COL_INCIDENCIAS).doc(id);
    await ref.set({
      origen: i.origen,
      tipo: i.tipo,
      ultimo_detalle: i.detalle.slice(0, 1000),
      empresa_id: i.empresaId || null,
      doc_path: i.docPath || null,
      contador: admin.firestore.FieldValue.increment(1),
      ultima: ahora,
      expira_en: expiraEn(),
    }, { merge: true });
  } catch (e) {
    console.error("[incidencia] No se pudo registrar:", e);
  }
}
