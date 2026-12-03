/**
 * cobroMedida.ts
 * ──────────────────────────────────────────────────────────────
 * Fase 2 de la hoja de ruta (docs/ARQUITECTURA_FLUIX.md, sección 19).
 *
 * Asociación de clientes ya registrados a una empresa, solo para la
 * plataforma. El resto del cobro a medida (presupuesto, pagos, suspender,
 * módulos) lo escribe la app directamente con las reglas de Firestore
 * (`suscripcion` y `pagos` solo escribe la plataforma).
 */

import * as admin from "firebase-admin";
import { onCall, HttpsError } from "firebase-functions/v2/https";

if (!admin.apps.length) admin.initializeApp();
const db = admin.firestore();
const REGION = "europe-west1";

const ROLES_ASOCIABLES = ["admin", "encargado", "staff"];

async function exigirPlataforma(uid: string | undefined): Promise<string> {
  if (!uid) throw new HttpsError("unauthenticated", "Debes estar autenticado.");
  const doc = await db.collection("usuarios").doc(uid).get();
  if (!doc.exists || doc.data()?.es_plataforma_admin !== true) {
    throw new HttpsError(
      "permission-denied",
      "Solo el propietario de la plataforma puede realizar esta acción."
    );
  }
  return uid;
}

function normalizarCorreo(valor: unknown): string {
  const correo = typeof valor === "string" ? valor.trim().toLowerCase() : "";
  if (!correo || !correo.includes("@")) {
    throw new HttpsError("invalid-argument", "Indica un correo válido.");
  }
  return correo;
}

/** Busca el perfil `usuarios/{uid}` de un correo (campo `correo` o `email`). */
async function buscarPerfil(correo: string) {
  for (const campo of ["correo", "email"]) {
    const snap = await db.collection("usuarios").where(campo, "==", correo).limit(1).get();
    if (!snap.empty) return snap.docs[0];
  }
  try {
    const auth = await admin.auth().getUserByEmail(correo);
    const doc = await db.collection("usuarios").doc(auth.uid).get();
    return doc.exists ? doc : null;
  } catch {
    return null;
  }
}

/**
 * Callable (plataforma). Busca un perfil registrado por correo.
 * data: { correo }  →  { encontrado, uid?, nombre?, correo?, rol?, empresaActual? }
 */
export const buscarClientePorCorreo = onCall({ region: REGION }, async (request) => {
  await exigirPlataforma(request.auth?.uid);
  const correo = normalizarCorreo(request.data?.correo);
  const doc = await buscarPerfil(correo);
  if (!doc) return { encontrado: false };
  const d = doc.data() ?? {};
  return {
    encontrado: true,
    uid: doc.id,
    nombre: d.nombre ?? "",
    correo,
    rol: d.rol ?? "",
    empresaActual: d.empresa_id ?? "",
    esPlataforma: d.es_plataforma_admin === true,
  };
});

/**
 * Callable (plataforma). Asocia un cliente registrado a una empresa.
 * data: { uid, empresaId, rol: "admin" | "encargado" | "staff" }
 *
 * Solo asocia perfiles `clienteFinal` sin empresa (los que se registran en la
 * app). Pone `empresa_id` y `rol`, y añade la empresa a `empresa_ids`.
 */
export const asociarClienteAEmpresa = onCall({ region: REGION }, async (request) => {
  const callerUid = await exigirPlataforma(request.auth?.uid);
  const { uid, empresaId, rol } = (request.data ?? {}) as {
    uid?: string;
    empresaId?: string;
    rol?: string;
  };

  if (!uid || !empresaId || !rol) {
    throw new HttpsError("invalid-argument", "uid, empresaId y rol son obligatorios.");
  }
  if (!ROLES_ASOCIABLES.includes(rol)) {
    throw new HttpsError("invalid-argument", `Rol no permitido. Usa: ${ROLES_ASOCIABLES.join(", ")}.`);
  }

  const empresaRef = db.collection("empresas").doc(empresaId);
  const usuarioRef = db.collection("usuarios").doc(uid);

  await db.runTransaction(async (tx) => {
    const [empresa, usuario] = await Promise.all([tx.get(empresaRef), tx.get(usuarioRef)]);
    if (!empresa.exists) throw new HttpsError("not-found", "La empresa no existe.");
    if (!usuario.exists) throw new HttpsError("not-found", "El usuario no tiene perfil.");

    const u = usuario.data() ?? {};
    if (u.es_plataforma_admin === true) {
      throw new HttpsError("failed-precondition", "No se puede asociar a un administrador de la plataforma.");
    }
    const empresaActual = (u.empresa_id as string | undefined) ?? "";
    if (empresaActual === empresaId) {
      throw new HttpsError("already-exists", "El usuario ya pertenece a esta empresa.");
    }
    if (u.rol !== "clienteFinal" || empresaActual !== "") {
      throw new HttpsError(
        "failed-precondition",
        "Solo se pueden asociar clientes registrados que aún no pertenecen a una empresa."
      );
    }

    tx.update(usuarioRef, {
      empresa_id: empresaId,
      rol,
      empresa_ids: admin.firestore.FieldValue.arrayUnion(empresaId),
      asociado_por: callerUid,
      fecha_vinculacion: admin.firestore.FieldValue.serverTimestamp(),
    });
  });

  console.log(`✅ Cliente ${uid} asociado a empresa ${empresaId} como ${rol} (por ${callerUid})`);
  return { ok: true, uid, empresaId, rol };
});
