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
import { verificarAdminEmpresa } from "./utils/authGuard";
import { enviarBienvenidaEmpleado } from "./resend_service";
import { registrarEnvioEmail, resultadoDeError } from "./utils/saludEnvios";

const REGION = "europe-west1";

function generarPasswordTemporal(): string {
  const chars = "ABCDEFGHJKMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz23456789";
  let pass = "";
  for (let i = 0; i < 10; i++) {
    pass += chars.charAt(Math.floor(Math.random() * chars.length));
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
    // Antes bastaba con tener sesión: cualquiera creaba un admin en cualquier empresa.
    await verificarAdminEmpresa(request, empresaId);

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
    const rolFinal   = rol === "admin" || rol === "encargado" ? rol : "staff";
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
    // No se lanza error si falla: el usuario ya existe y el admin tiene la
    // contraseña. Pero se devuelve si el email salió y queda registrado.
    const envio = await enviarBienvenidaEmpleado({
      to:           emailNorm,
      nombre:       nombre.trim(),
      empresaNombre,
      tempPassword: tempPass,
      empresaId: empresaId || undefined,
    }).catch(resultadoDeError);
    const emailEnviado = await registrarEnvioEmail({
      funcion: "crearEmpleadoConCredenciales", tipo: "bienvenida_empleado",
      destinatario: emailNorm, resultado: envio, empresaId,
      ref: admin.firestore().collection("usuarios").doc(uid), campo: "emailBienvenida",
    });

    console.log(`✅ Empleado creado: ${emailNorm} (uid=${uid}, rol=${rolFinal})`);
    return { exito: true, uid, tempPassword: tempPass, emailEnviado };
  }
);
