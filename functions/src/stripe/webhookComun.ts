/**
 * stripe/webhookComun.ts — Piezas comunes de los webhooks de Stripe.
 *
 * Contrato de los tres webhooks (stripeWebhook, stripeWebhookTienda,
 * stripeWebhookNazari):
 *  - Firma verificada con el secreto de SU destino (puede llevar varios
 *    whsec_ separados por coma: live y test, o el viejo y el nuevo al rotar).
 *  - 200 solo cuando el evento se ha procesado bien (o ya estaba procesado).
 *    Cualquier fallo devuelve 5xx para que Stripe lo reintente.
 *  - Idempotencia por evento en `stripe_processed_events/{id}`:
 *      estado "procesando" → otra instancia está con él (503, reintento luego)
 *      estado "ok"         → duplicado, 200 sin hacer nada
 *      estado "error"      → se vuelve a intentar
 *    Los documentos antiguos sin `estado` cuentan como procesados.
 *  - Errores: console.error estructurado (Cloud Logging) + `ultimo_error` e
 *    `intentos` en el documento del evento.
 */

import * as admin from "firebase-admin";
import Stripe from "stripe";
import type { Request } from "firebase-functions/v2/https";

export const API_VERSION = "2024-06-20" as const;

/** Un claim "procesando" más antiguo que esto se considera abandonado. */
const CLAIM_CADUCA_MS = 5 * 60 * 1000;

export function listaSecretos(valor: string | undefined): string[] {
  return (valor ?? "").split(",").map((s) => s.trim()).filter(Boolean);
}

/**
 * Verifica la firma con cada secreto. Devuelve el evento o null.
 * constructEvent no hace llamadas de red: la clave de API no importa aquí.
 */
export function verificarEvento(req: Request, secretos: string[]): Stripe.Event | null {
  const sig = req.headers["stripe-signature"];
  const raw = (req as unknown as { rawBody?: Buffer }).rawBody;
  if (typeof sig !== "string" || !raw || secretos.length === 0) return null;
  const verificador = new Stripe("sk_verificacion", { apiVersion: API_VERSION });
  for (const s of secretos) {
    try {
      return verificador.webhooks.constructEvent(raw, sig, s);
    } catch { /* probar el siguiente */ }
  }
  return null;
}

/**
 * Una sesión de Checkout está cobrada cuando su pago se ha completado. Con
 * métodos diferidos (SEPA, transferencia…) `checkout.session.completed` llega
 * con `payment_status: "unpaid"` y el cobro se confirma después con
 * `checkout.session.async_payment_succeeded`.
 */
export function sesionCobrada(session: Stripe.Checkout.Session): boolean {
  return session.payment_status === "paid" || session.payment_status === "no_payment_required";
}

export type ResultadoEvento = "ok" | "duplicado" | "en_curso";

/**
 * Ejecuta `fn` una sola vez por evento. Si `fn` lanza, el evento queda en
 * "error" y se relanza la excepción (el webhook debe responder 500).
 */
export async function procesarUnaVez(
  webhook: string,
  docId: string,
  event: Stripe.Event,
  fn: () => Promise<void>,
): Promise<ResultadoEvento> {
  const db = admin.firestore();
  const ref = db.collection("stripe_processed_events").doc(docId);

  const reclamo = await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (snap.exists) {
      const d = snap.data()!;
      const estado = d.estado as string | undefined;
      if (estado === undefined || estado === "ok") return "duplicado" as const;
      const desde = (d.reclamado_en as admin.firestore.Timestamp | undefined)?.toMillis() ?? 0;
      if (estado === "procesando" && Date.now() - desde < CLAIM_CADUCA_MS) return "en_curso" as const;
    }
    tx.set(ref, {
      webhook,
      event_id: event.id,
      event_type: event.type,
      livemode: event.livemode,
      estado: "procesando",
      reclamado_en: admin.firestore.Timestamp.now(),
      intentos: admin.firestore.FieldValue.increment(1),
    }, { merge: true });
    return "reclamado" as const;
  });
  if (reclamo !== "reclamado") return reclamo;

  try {
    await fn();
  } catch (e) {
    const mensaje = e instanceof Error ? e.message : String(e);
    console.error(JSON.stringify({
      severity: "ERROR", webhook, event_id: event.id, event_type: event.type,
      livemode: event.livemode, error: mensaje,
    }));
    await ref.set({
      estado: "error",
      ultimo_error: mensaje.slice(0, 1000),
      error_en: admin.firestore.FieldValue.serverTimestamp(),
    }, { merge: true }).catch(() => undefined);
    throw e;
  }
  await ref.set({
    estado: "ok",
    procesado_en: admin.firestore.FieldValue.serverTimestamp(),
    ultimo_error: admin.firestore.FieldValue.delete(),
  }, { merge: true });
  return "ok";
}

/** Respuesta HTTP según el resultado; centraliza el contrato de códigos. */
export async function responderEvento(
  res: { status: (c: number) => { json: (b: unknown) => void } },
  webhook: string,
  docId: string,
  event: Stripe.Event,
  fn: () => Promise<void>,
): Promise<void> {
  try {
    const r = await procesarUnaVez(webhook, docId, event, fn);
    if (r === "en_curso") {
      res.status(503).json({ error: "Evento en proceso; reintentar" });
      return;
    }
    res.status(200).json({ received: true, duplicado: r === "duplicado" });
  } catch {
    res.status(500).json({ error: "Error procesando el evento" });
  }
}
