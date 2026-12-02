import * as admin from "firebase-admin";
import { onCall, HttpsError } from "firebase-functions/v2/https";
import * as crypto from "crypto";
import { TWILIO_ACCOUNT_SID, TWILIO_AUTH_TOKEN, TWILIO_FROM_NUMBER } from "./config/secretos";

// ─────────────────────────────────────────────────────────────────────────────
// SMS OTP via Twilio — firma electrónica avanzada (eIDAS art. 26)
//
// enviarOtpSms(empleadoId, docId) → genera OTP, envía SMS, guarda hash
// verificarOtpSms(empleadoId, docId, codigo) → verifica código
// ─────────────────────────────────────────────────────────────────────────────


const OTP_TTL_MIN   = 10;
const OTP_MAX_INT   = 3;

function generarOtp(): string {
  return (100000 + (crypto.randomInt(0, 900000))).toString();
}

function hashOtp(codigo: string, empleadoId: string, docId: string): string {
  return crypto.createHash("sha256")
    .update(`${codigo}:${empleadoId}:${docId}`)
    .digest("hex");
}

async function enviarSmsTwilio(to: string, body: string): Promise<void> {
  const sid = TWILIO_ACCOUNT_SID.value();
  const url = `https://api.twilio.com/2010-04-01/Accounts/${sid}/Messages.json`;
  const params = new URLSearchParams({ From: TWILIO_FROM_NUMBER.value(), To: to, Body: body });
  const res = await fetch(url, {
    method: "POST",
    headers: {
      Authorization: "Basic " + Buffer.from(`${sid}:${TWILIO_AUTH_TOKEN.value()}`).toString("base64"),
      "Content-Type": "application/x-www-form-urlencoded",
    },
    body: params.toString(),
  });
  const data = await res.json() as { status?: string; error_message?: string; sid?: string };
  if (!res.ok || data.error_message) {
    throw new HttpsError("internal", `Twilio error: ${data.error_message ?? res.status}`);
  }
}

function normalizarTelefono(tel: string): string {
  const t = tel.trim().replace(/\s+/g, "");
  if (t.startsWith("+")) return t;
  if (t.startsWith("00")) return "+" + t.slice(2);
  if (t.length === 9) return "+34" + t;   // España sin prefijo
  return t;
}

// ── ENVIAR OTP ────────────────────────────────────────────────────────────────

export const enviarOtpSms = onCall({ region: "europe-west1", secrets: ["TWILIO_ACCOUNT_SID", "TWILIO_AUTH_TOKEN"] }, async (req) => {
  const { empleadoId, docId } = req.data as {
    empleadoId: string;
    docId: string;
  };

  if (!empleadoId || !docId) {
    throw new HttpsError("invalid-argument", "empleadoId y docId son obligatorios");
  }
  // Solo el propio empleado firma: antes cualquiera disparaba SMS (coste Twilio).
  if (req.auth?.uid !== empleadoId) throw new HttpsError("permission-denied", "Solo el empleado puede firmar");

  // Leer teléfono del empleado
  const userSnap = await admin.firestore().collection("usuarios").doc(empleadoId).get();
  if (!userSnap.exists) throw new HttpsError("not-found", "Empleado no encontrado");
  const telefono = ((userSnap.data()?.telefono as string) ?? "").trim();
  if (!telefono) throw new HttpsError("failed-precondition", "El empleado no tiene teléfono registrado");

  // Verificar que el documento existe y está pendiente de firma
  const docSnap = await admin.firestore()
    .collection("usuarios").doc(empleadoId)
    .collection("documentos").doc(docId).get();
  if (!docSnap.exists) throw new HttpsError("not-found", "Documento no encontrado");

  const codigo = generarOtp();
  const hash   = hashOtp(codigo, empleadoId, docId);
  const expira = new Date(Date.now() + OTP_TTL_MIN * 60 * 1000);
  const telNorm = normalizarTelefono(telefono);
  const docNombre = (docSnap.data()?.nombre as string) ?? "documento";

  // Guardar OTP hasheado en Firestore
  await admin.firestore()
    .collection("usuarios").doc(empleadoId)
    .collection("otps_firma").doc(docId)
    .set({
      hash,
      expira_en: admin.firestore.Timestamp.fromDate(expira),
      intentos: 0,
      metodo: "twilio_sms",
      creado_en: admin.firestore.FieldValue.serverTimestamp(),
    });

  // Enviar SMS via Twilio
  const mensaje = `Fluix: Tu código para firmar "${docNombre}" es ${codigo}. Caduca en ${OTP_TTL_MIN} min. No lo compartas.`;
  await enviarSmsTwilio(telNorm, mensaje);

  return {
    ok: true,
    telefonoParcial: telNorm.slice(0, -4).replace(/\d/g, "*") + telNorm.slice(-4),
  };
});

// ── VERIFICAR OTP ─────────────────────────────────────────────────────────────

export const verificarOtpSms = onCall({ region: "europe-west1" }, async (req) => {
  const { empleadoId, docId, codigo } = req.data as {
    empleadoId: string;
    docId: string;
    codigo: string;
  };

  if (!empleadoId || !docId || !codigo) {
    throw new HttpsError("invalid-argument", "Faltan parámetros");
  }
  if (req.auth?.uid !== empleadoId) throw new HttpsError("permission-denied", "Solo el empleado puede firmar");

  const otpRef = admin.firestore()
    .collection("usuarios").doc(empleadoId)
    .collection("otps_firma").doc(docId);

  const snap = await otpRef.get();
  if (!snap.exists) throw new HttpsError("not-found", "No hay OTP activo para este documento");

  const data = snap.data()!;
  const expira = (data.expira_en as admin.firestore.Timestamp).toDate();
  const intentos = (data.intentos as number) ?? 0;

  if (new Date() > expira) {
    await otpRef.delete();
    throw new HttpsError("deadline-exceeded", "El código ha caducado. Solicita uno nuevo.");
  }

  if (intentos >= OTP_MAX_INT) {
    await otpRef.delete();
    throw new HttpsError("resource-exhausted", "Demasiados intentos. Solicita un nuevo código.");
  }

  const hashIngresado = hashOtp(codigo, empleadoId, docId);
  if (hashIngresado !== data.hash) {
    await otpRef.update({ intentos: admin.firestore.FieldValue.increment(1) });
    throw new HttpsError("unauthenticated", `Código incorrecto. Intentos restantes: ${OTP_MAX_INT - intentos - 1}`);
  }

  // Código correcto → eliminar OTP
  await otpRef.delete();
  return { ok: true };
});
