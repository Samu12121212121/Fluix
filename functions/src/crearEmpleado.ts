/**
 * crearEmpleado.ts
 * Cloud Function que crea un empleado directamente:
 *   1. Crea usuario en Firebase Auth con contraseña temporal
 *   2. Crea documento en /usuarios con empresa, rol y módulos
 *   3. Envía email de bienvenida con las credenciales
 *
 * Llamada desde Flutter:
 *   FirebaseFunctions.instanceFor(region:'europe-west1')
 *     .httpsCallable('crearEmpleadoConCredenciales')
 *     .call({email, nombre, rol, empresaId, empresaNombre})
 */

import * as admin from "firebase-admin";
import { onCall, HttpsError } from "firebase-functions/v2/https";
import { randomInt } from "crypto";
import { verificarAdminEmpresa } from "./utils/authGuard";
import { enviarBienvenidaEmpleado } from "./resend_service";

const REGION = "europe-west1";

function generarPasswordTemporal(): string {
  const chars = "ABCDEFGHJKMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz23456789";
  let pass = "";
  for (let i = 0; i < 10; i++) {
    pass += chars.charAt(randomInt(chars.length));
  }
  return pass;
}

export const crearEmpleadoConCredenciales = onCall(
  { region: REGION, secrets: ["RESEND_API_KEY"] },
  async (request) => {
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "Debes estar autenticado.");
    }

    const { email, nombre, rol, empresaId, empresaNombre: empresaNombreParam } = request.data as {
      email?: string;
      nombre?: string;
      rol?: string;
      empresaId?: string;
      empresaNombre?: string;
    };

    if (!email || !nombre || !empresaId) {
      throw new HttpsError("invalid-argument", "Faltan datos obligatorios (email, nombre, empresaId).");
    }

    // T02: solo admin/propietario de esa empresa; crear otro admin requiere ser
    // propietario o admin de plataforma.
    const quien = await verificarAdminEmpresa(request, empresaId);
    if (rol === "admin" && quien.rol !== "propietario" && !quien.esPlataforma) {
      throw new HttpsError("permission-denied", "Solo el propietario puede crear administradores.");
    }

    // Obtener nombre de empresa en servidor para evitar roundtrips del cliente
    let empresaNombre = empresaNombreParam || "";
    if (!empresaNombre) {
      try {
        const empDoc = await admin.firestore().collection("empresas").doc(empresaId).get();
        empresaNombre = (empDoc.data()?.nombre as string) || "Tu empresa";
      } catch (_) {
        empresaNombre = "Tu empresa";
      }
    }

    const emailNorm  = email.trim().toLowerCase();
    const rolFinal   = rol === "admin" ? "admin" : "staff";
    const tempPass   = generarPasswordTemporal();

    // 1. Crear usuario en Firebase Auth
    let uid: string;
    try {
      const rec = await admin.auth().createUser({
        email:       emailNorm,
        password:    tempPass,
        displayName: nombre.trim(),
      });
      uid = rec.uid;
    } catch (e: any) {
      if (e.code === "auth/email-already-exists") {
        throw new HttpsError("already-exists", "Ya existe un usuario con ese email.");
      }
      console.error("❌ Error creando Auth user:", e);
      throw new HttpsError("internal", "No se pudo crear el usuario.");
    }

    // 2. Crear documento en Firestore /usuarios
    await admin.firestore().collection("usuarios").doc(uid).set({
      nombre:                   nombre.trim(),
      correo:                   emailNorm,
      empresa_id:               empresaId,
      rol:                      rolFinal,
      activo:                   true,
      fecha_creacion:           admin.firestore.FieldValue.serverTimestamp(),
      invitado_por:             request.auth.uid,
      requiere_cambio_password: true,
    });

    // 3. Enviar email de bienvenida con credenciales
    let emailEnviado = false;
    try {
      await enviarBienvenidaEmpleado({
        to:           emailNorm,
        nombre:       nombre.trim(),
        empresaNombre,
        tempPassword: tempPass,
      });
      emailEnviado = true;
    } catch (emailErr) {
      console.warn("⚠️ Usuario creado pero fallo al enviar email:", emailErr);
      // No lanzamos error — el usuario ya existe y el admin tiene la contraseña
    }

    console.log(`✅ Empleado creado: ${emailNorm} (uid=${uid}, rol=${rolFinal})`);
    // La contraseña solo se devuelve si no se pudo enviar por correo.
    return { exito: true, uid, emailEnviado, ...(emailEnviado ? {} : { tempPassword: tempPass }) };
  }
);
