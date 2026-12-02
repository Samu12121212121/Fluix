/**
 * whatsappCredenciales.ts — Credenciales de WhatsApp Business por empresa.
 *
 * - access_token  → Secret Manager («whatsapp-token-{empresaId}»).
 * - verify_token  → solo su hash (sirve para verificar el webhook de Meta).
 * - Índice whatsapp_numeros/{phoneNumberId} → empresa, para que el webhook
 *   sepa a qué negocio pertenece cada mensaje entrante (solo backend).
 * En configuracion/whatsapp_bot quedan los ajustes no secretos del bot.
 */

import * as admin from "firebase-admin";
import { onCall, HttpsError } from "firebase-functions/v2/https";
import { verificarAdminEmpresa } from "./utils/authGuard";
import { WHATSAPP_ACTIVO } from "./config/secretos";
import { guardarSecreto, idSecreto, leerSecreto, sha256 } from "./utils/secretos";

const REGION = "europe-west1";
const db = () => admin.firestore();
const refConfig = (empresaId: string) =>
  db().collection("empresas").doc(empresaId).collection("configuracion").doc("whatsapp_bot");

export interface CredencialesWhatsApp {
  phoneNumberId: string;
  accessToken: string;
}

/** Credenciales para enviar mensajes (solo uso interno del backend). */
export async function credencialesWhatsApp(empresaId: string): Promise<CredencialesWhatsApp | null> {
  const ref = refConfig(empresaId);
  const cfg = (await ref.get()).data();
  if (!cfg?.phone_number_id) return null;

  const token = await leerSecreto(idSecreto("whatsapp-token", empresaId));
  if (token) return { phoneNumberId: cfg.phone_number_id, accessToken: token };

  // Formato antiguo (token en Firestore): se mueve a Secret Manager
  if (cfg.access_token) {
    await guardarSecreto(idSecreto("whatsapp-token", empresaId), cfg.access_token);
    await ref.update({
      access_token: admin.firestore.FieldValue.delete(),
      access_token_configurado: true,
    });
    return { phoneNumberId: cfg.phone_number_id, accessToken: cfg.access_token };
  }
  return null;
}

/** Empresa a la que pertenece un número de WhatsApp Business. */
export async function empresaPorNumeroWhatsApp(phoneNumberId: string): Promise<string | null> {
  const s = await db().collection("whatsapp_numeros").doc(phoneNumberId).get();
  return (s.data()?.empresa_id as string) ?? null;
}

/** ¿Algún negocio usa este verify_token? (verificación del webhook de Meta) */
export async function verifyTokenValido(token: string): Promise<boolean> {
  const s = await db().collection("whatsapp_numeros")
    .where("verify_token_hash", "==", sha256(token)).limit(1).get();
  return !s.empty;
}

export const guardarCredencialesWhatsApp = onCall({ region: REGION }, async (request) => {
  const { empresaId, phoneNumberId, accessToken, verifyToken } =
    (request.data ?? {}) as Record<string, string | undefined>;
  if (!empresaId || !phoneNumberId || !/^\d{5,30}$/.test(phoneNumberId)) {
    throw new HttpsError("invalid-argument", "Falta la empresa o el Phone Number ID no es válido");
  }
  await verificarAdminEmpresa(request, empresaId);
  if (!WHATSAPP_ACTIVO.value()) {
    throw new HttpsError("failed-precondition", "WhatsApp está desactivado en Fluix por ahora.");
  }

  const otro = await empresaPorNumeroWhatsApp(phoneNumberId);
  if (otro && otro !== empresaId) {
    throw new HttpsError("already-exists", "Ese número ya está conectado a otro negocio");
  }

  const ref = refConfig(empresaId);
  const anterior = (await ref.get()).data() ?? {};

  if (accessToken) {
    await guardarSecreto(idSecreto("whatsapp-token", empresaId), accessToken.trim());
  }
  const verifyHash = verifyToken ? sha256(verifyToken.trim()) : (anterior.verify_token_hash as string | undefined);

  await ref.set({
    phone_number_id: phoneNumberId,
    ...(accessToken ? { access_token_configurado: true } : {}),
    ...(verifyHash ? { verify_token_hash: verifyHash } : {}),
    access_token: admin.firestore.FieldValue.delete(),
    verify_token: admin.firestore.FieldValue.delete(),
    ultima_actualizacion: admin.firestore.FieldValue.serverTimestamp(),
  }, { merge: true });

  const batch = db().batch();
  if (anterior.phone_number_id && anterior.phone_number_id !== phoneNumberId) {
    batch.delete(db().collection("whatsapp_numeros").doc(String(anterior.phone_number_id)));
  }
  batch.set(db().collection("whatsapp_numeros").doc(phoneNumberId), {
    empresa_id: empresaId,
    ...(verifyHash ? { verify_token_hash: verifyHash } : {}),
  });
  await batch.commit();
  return { ok: true };
});
