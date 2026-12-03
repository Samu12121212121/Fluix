/**
 * invitaciones.ts
 * ─────────────────────────────────────────────────────────────────────────────
 * Cloud Functions para el sistema de invitación de empleados por email.
 *
 * Trigger:  onDocumentCreated en invitaciones/{token}
 *           → envía el email con el deep link al empleado invitado.
 *
 * Estructura del documento:
 *   token, email, rol, empresa_id, empresa_nombre, creado_por,
 *   expira, usado, fecha_creacion
 *
 * Deep link generado:  fluixcrm://invite?token={token}
 * ─────────────────────────────────────────────────────────────────────────────
 */

import * as admin from "firebase-admin";
import { onDocumentCreated } from "firebase-functions/v2/firestore";
import { onCall, HttpsError } from "firebase-functions/v2/https";
import { enviarInvitacion } from "./resend_service";
import { registrarEnvioEmail, resultadoDeError } from "./utils/saludEnvios";

const REGION = "europe-west1";

// ── CLOUD FUNCTION ───────────────────────────────────────────────────────────

export const onInvitacionCreada = onDocumentCreated(
  // RESEND_API_KEY: sin declararla ninguna invitación llegaba a enviarse.
  { document: "invitaciones/{token}", region: REGION, secrets: ["RESEND_API_KEY"] },
  async (event) => {
    const data = event.data?.data();
    if (!data) return;

    const { token, email, rol, empresa_nombre: empresaNombre, empresa_id: empresaId } = data as {
      token: string;
      email: string;
      rol: string;
      empresa_nombre: string;
      empresa_id?: string;
    };

    const rolLabel = rol === "admin" ? "Administrador" : rol === "encargado" ? "Encargado" : "Empleado";
    const deepLink = `fluixcrm://invite?token=${token}`;

    let resultado = resultadoDeError("sin enviar");
    try {
      resultado = await enviarInvitacion({
        to: email,
        empresaNombre,
        rolLabel,
        deepLink,
        expiresHours: 72,
        empresaId,
      });

      if (!resultado.exito) throw new Error(resultado.error);

      await admin
        .firestore()
        .collection("invitaciones")
        .doc(token)
        .update({ email_enviado: true, email_enviado_at: admin.firestore.FieldValue.serverTimestamp() });

      console.log(`✅ Invitación enviada a ${email} (token: ${token})`);
    } catch (e) {
      console.error(`❌ Error enviando invitación a ${email}:`, e);

      await admin
        .firestore()
        .collection("invitaciones")
        .doc(token)
        .update({ email_error: String(e) });
    }
    await registrarEnvioEmail({
      funcion: "onInvitacionCreada", tipo: "invitacion", destinatario: email,
      resultado, empresaId: (data.empresa_id as string) || null,
    });
  }
);


// ── ACEPTAR INVITACIÓN (cuenta nueva o ya existente) ─────────────────────────
//
// La app crea la cuenta (o inicia sesión si el correo ya tenía cuenta, p. ej.
// de cliente en Explorar) y llama aquí. El servidor comprueba la invitación y
// une al usuario a la empresa sin borrar lo que ya tenía su perfil.

export const aceptarInvitacion = onCall({ region: REGION }, async (request) => {
  if (!request.auth) throw new HttpsError("unauthenticated", "Inicia sesión primero");
  const uid = request.auth.uid;
  const emailAuth = String(request.auth.token.email ?? "").toLowerCase();
  const { token, nombre } = (request.data ?? {}) as { token?: string; nombre?: string };
  if (!token || typeof token !== "string") throw new HttpsError("invalid-argument", "Falta la invitación");

  const db = admin.firestore();
  const invRef = db.collection("invitaciones").doc(token);
  const userRef = db.collection("usuarios").doc(uid);

  return db.runTransaction(async (tx) => {
    const inv = (await tx.get(invRef)).data();
    if (!inv) throw new HttpsError("not-found", "La invitación no existe");
    if (inv.usado === true || inv.usada === true) {
      throw new HttpsError("failed-precondition", "Esta invitación ya se ha usado");
    }
    const expira = (inv.expira as admin.firestore.Timestamp | undefined)?.toDate();
    if (!expira || expira.getTime() < Date.now()) {
      throw new HttpsError("failed-precondition", "La invitación ha caducado. Pide que te la reenvíen");
    }
    if (String(inv.email ?? "").toLowerCase() !== emailAuth) {
      throw new HttpsError("permission-denied",
        `Esta invitación es para ${inv.email}. Entra con ese correo.`);
    }

    const empresaId = String(inv.empresa_id);
    const rol = (inv.rol === "admin" || inv.rol === "encargado" ? inv.rol : "staff");
    const actual = (await tx.get(userRef)).data() ?? {};
    const empresaActual = String(actual.empresa_id ?? "");
    const nombreLimpio = String(nombre ?? "").trim().slice(0, 100);

    const cambios: Record<string, unknown> = {
      correo: emailAuth,
      activo: true,
      invitado_por: inv.creado_por ?? null,
      empresa_ids: admin.firestore.FieldValue.arrayUnion(empresaId),
      fecha_union_empresa: admin.firestore.FieldValue.serverTimestamp(),
    };
    if (!actual.nombre && nombreLimpio) cambios.nombre = nombreLimpio;
    // Sin empresa (cuenta nueva o de cliente): pasa a ser miembro de esta.
    // Si ya trabaja en otra empresa, se añade a su lista y conserva su rol.
    if (!empresaActual || empresaActual === empresaId) {
      cambios.empresa_id = empresaId;
      if (!["propietario", "admin"].includes(String(actual.rol ?? ""))) cambios.rol = rol;
    }
    if (!actual.fecha_creacion) cambios.fecha_creacion = admin.firestore.FieldValue.serverTimestamp();

    tx.set(userRef, cambios, { merge: true });
    tx.update(invRef, {
      usado: true,
      usada: true,
      usado_por: uid,
      fecha_uso: admin.firestore.FieldValue.serverTimestamp(),
    });
    return { ok: true, empresaId, empresaNombre: inv.empresa_nombre ?? null };
  });
});

/** Datos mínimos de una invitación para la pantalla de aceptar (sin sesión:
 *  el token es el secreto). */
export const verInvitacion = onCall({ region: REGION }, async (request) => {
  const { token } = (request.data ?? {}) as { token?: string };
  if (!token || typeof token !== "string" || token.length > 200) {
    throw new HttpsError("invalid-argument", "Falta la invitación");
  }
  const inv = (await admin.firestore().collection("invitaciones").doc(token).get()).data();
  if (!inv) throw new HttpsError("not-found", "Invitación no válida");
  const expira = (inv.expira as admin.firestore.Timestamp | undefined)?.toDate();
  return {
    email: inv.email ?? null,
    empresaNombre: inv.empresa_nombre ?? null,
    rol: (inv.rol === "admin" || inv.rol === "encargado" ? inv.rol : "staff"),
    usada: inv.usado === true || inv.usada === true,
    caducada: !expira || expira.getTime() < Date.now(),
  };
});
