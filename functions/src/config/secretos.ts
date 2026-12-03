/**
 * config/secretos.ts — Secretos (Secret Manager) y parámetros de configuración.
 *
 * Cada Cloud Function declara en `secrets: [...]` SOLO los que usa (también
 * los que usan los helpers a los que llama). Un secreto no declarado no llega
 * a la función: así los despliegues desde GitHub Actions funcionan igual que
 * desde un ordenador con functions/.env.
 *
 * Crear o rotar un secreto:
 *   firebase functions:secrets:set NOMBRE --project planeaapp-4bea4
 * y volver a desplegar las funciones que lo declaran.
 *
 * ⚠️ Un nombre que esté aquí como secreto NO puede estar también en
 * functions/.env (el despliegue falla por conflicto): bórralo de ese fichero.
 */

import { defineBoolean, defineSecret, defineString } from "firebase-functions/params";

// ── Email ────────────────────────────────────────────────────────────────────
export const RESEND_API_KEY = defineSecret("RESEND_API_KEY");
export const RESEND_WEBHOOK_SECRET = defineSecret("RESEND_WEBHOOK_SECRET"); // resendWebhook (firma Svix)

// ── Stripe: cuenta de Fluix (suscripciones y tiendas de clientes) ────────────
export const STRIPE_SECRET_KEY = defineSecret("STRIPE_SECRET_KEY");
export const STRIPE_SECRET_KEY_TEST = defineSecret("STRIPE_SECRET_KEY_TEST");

// ── Stripe: cuenta de Editorial Nazarí (ebooks y pedidos web) ────────────────
export const STRIPE_SECRET_KEY_NAZARI = defineSecret("STRIPE_SECRET_KEY_NAZARI");

// ── Stripe: secreto de firma de CADA destino de webhook ──────────────────────
// Cada destino del dashboard de Stripe tiene su propio «Signing secret»
// (whsec_…). Si hay destino LIVE y TEST para la misma función, se guardan los
// dos en el mismo secreto separados por coma: "whsec_live,whsec_test".
export const STRIPE_WEBHOOK_SECRET = defineSecret("STRIPE_WEBHOOK_SECRET");               // stripeWebhook
export const STRIPE_WEBHOOK_SECRET_TIENDA = defineSecret("STRIPE_WEBHOOK_SECRET_TIENDA"); // stripeWebhookTienda
export const STRIPE_WEBHOOK_SECRET_NAZARI = defineSecret("STRIPE_WEBHOOK_SECRET_NAZARI"); // stripeWebhookNazari

// ── Otros secretos ───────────────────────────────────────────────────────────
/** Clave que las webs de Nazarí/Acentuarte envían para regenerar su caché. */
export const CACHE_REGEN_KEY = defineSecret("CACHE_REGEN_KEY");
/** Cabecera X-Fluix-Secret de la web de venta (webhookPagoWeb). */
export const FLUIX_WEBHOOK_SECRET = defineSecret("FLUIX_WEBHOOK_SECRET");
export const ANTHROPIC_API_KEY = defineSecret("ANTHROPIC_API_KEY");
export const TWILIO_ACCOUNT_SID = defineSecret("TWILIO_ACCOUNT_SID");
export const TWILIO_AUTH_TOKEN = defineSecret("TWILIO_AUTH_TOKEN");
// El client id de OAuth no es secreto, pero no está en el repo y CI no tiene
// .env: se guarda junto a su client secret en Secret Manager.
export const GOOGLE_OAUTH_CLIENT_ID = defineSecret("GOOGLE_OAUTH_CLIENT_ID");
export const GOOGLE_OAUTH_CLIENT_SECRET = defineSecret("GOOGLE_OAUTH_CLIENT_SECRET");

// ── Parámetros NO secretos (con valor por defecto; se pueden sobrescribir en
//    functions/.env.planeaapp-4bea4 sin tocar el código) ─────────────────────
export const IBAN_TRANSFERENCIA = defineString("IBAN_TRANSFERENCIA", {
  default: "ES86 3058 3007 1127 2030 7780",
  description: "IBAN que se muestra a los clientes de Editorial Nazarí para pagar por transferencia",
});
export const TITULAR_CUENTA = defineString("TITULAR_CUENTA", {
  default: "Editorial Nazarí",
  description: "Titular de la cuenta de transferencias de Editorial Nazarí",
});
export const BIZUM_NUMERO = defineString("BIZUM_NUMERO", {
  default: "+34 620 32 75 27",
  description: "Número de Bizum que se muestra a los clientes de Editorial Nazarí",
});
export const TWILIO_FROM_NUMBER = defineString("TWILIO_FROM_NUMBER", {
  default: "+14326662498",
  description: "Número remitente de los SMS (Twilio)",
});
export const CORREO_CONTACTO_FLUIX = defineString("CORREO_CONTACTO_FLUIX", {
  default: "hola@fluixtech.com",
  description: "reply_to de los emails propios de Fluix (bienvenida, facturas de Fluix, reset de contraseña)",
});
/**
 * Interruptor del bot y los envíos de WhatsApp. Apagado por defecto: el
 * webhook responde 200 sin leer los mensajes (no se llama a la IA) y las
 * funciones de envío se niegan. Para encenderlo: WHATSAPP_ACTIVO=true en
 * functions/.env (o al desplegar) y volver a desplegar.
 */
export const WHATSAPP_ACTIVO = defineBoolean("WHATSAPP_ACTIVO", {
  default: false,
  description: "Activa el bot y los envíos de WhatsApp (gastan IA y mensajes de Meta)",
});
/** Id del procesador de Document AI (ya estaba en Secret Manager). */
export const DOCAI_PROCESSOR_ID = defineSecret("DOCAI_PROCESSOR_ID");
