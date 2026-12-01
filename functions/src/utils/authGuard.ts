/**
 * authGuard.ts — Helper de autenticación para Cloud Functions v2
 *
 * Centraliza las verificaciones de auth, empresa y rol para
 * todas las Cloud Functions callable de Fluix CRM.
 */

import { CallableRequest, HttpsError } from "firebase-functions/v2/https";
import { getFirestore } from "firebase-admin/firestore";

const db = getFirestore();

/**
 * Verifica que la request tiene un usuario autenticado.
 * @returns uid del usuario
 * @throws HttpsError "unauthenticated" si no hay auth
 */
export function verificarAuth(request: CallableRequest): string {
  if (!request.auth) {
    throw new HttpsError(
      "unauthenticated",
      "Debes iniciar sesión para usar esta función."
    );
  }
  return request.auth.uid;
}

/** Como verificarAuth, pero rechaza sesiones anónimas (las usa el SDK web). */
export function verificarAuthReal(request: CallableRequest): string {
  const uid = verificarAuth(request);
  const proveedor = (request.auth?.token as { firebase?: { sign_in_provider?: string } })
    ?.firebase?.sign_in_provider;
  if (proveedor === "anonymous") {
    throw new HttpsError("permission-denied", "Se requiere una cuenta registrada.");
  }
  return uid;
}

/** true si el documento de usuario da acceso a empresaId (mismo criterio que las reglas). */
function accedeAEmpresa(userData: FirebaseFirestore.DocumentData, empresaId: string): boolean {
  const ids: string[] = [
    ...((userData.empresa_ids as string[] | undefined) ?? []),
    ...((userData.empresas_acceso as string[] | undefined) ?? []),
  ];
  return userData.empresa_id === empresaId || ids.includes(empresaId);
}

/**
 * Verifica que quien llama es admin o propietario de la empresa (o admin de
 * plataforma) y que no está dado de baja.
 * @returns uid y rol del usuario
 */
export async function verificarAdminEmpresa(
  request: CallableRequest,
  empresaId: string
): Promise<{ uid: string; rol: string; esPlataforma: boolean }> {
  const uid = verificarAuthReal(request);
  if (!empresaId || typeof empresaId !== "string") {
    throw new HttpsError("invalid-argument", "empresaId es requerido");
  }
  const userDoc = await db.collection("usuarios").doc(uid).get();
  if (!userDoc.exists) {
    throw new HttpsError("permission-denied", "Usuario no registrado en el sistema.");
  }
  const u = userDoc.data()!;
  const esPlataforma = u.es_plataforma_admin === true;
  if (esPlataforma) return { uid, rol: String(u.rol ?? ""), esPlataforma };
  if (u.activo === false || u.acceso_bloqueado === true) {
    throw new HttpsError("permission-denied", "Usuario desactivado.");
  }
  const rol = String(u.rol ?? "");
  if (!accedeAEmpresa(u, empresaId) || (rol !== "admin" && rol !== "propietario")) {
    throw new HttpsError("permission-denied", "Se requiere ser administrador de la empresa.");
  }
  return { uid, rol, esPlataforma };
}

/**
 * Verifica auth + que el usuario pertenece a la empresa indicada.
 * @returns uid del usuario
 * @throws HttpsError "unauthenticated" | "permission-denied"
 */
export async function verificarAuthYEmpresa(
  request: CallableRequest,
  empresaId: string
): Promise<string> {
  const uid = verificarAuth(request);

  if (!empresaId) {
    throw new HttpsError("invalid-argument", "empresaId es requerido");
  }

  const userDoc = await db.collection("usuarios").doc(uid).get();
  if (!userDoc.exists) {
    throw new HttpsError(
      "permission-denied",
      "Usuario no registrado en el sistema."
    );
  }

  const userData = userDoc.data()!;

  // Los admins de plataforma tienen acceso a cualquier empresa
  const esPlatAdmin = userData.es_plataforma_admin === true;
  if (!esPlatAdmin && (userData.activo === false || userData.acceso_bloqueado === true)) {
    throw new HttpsError("permission-denied", "Usuario desactivado.");
  }
  const tieneAcceso = esPlatAdmin || accedeAEmpresa(userData, empresaId);

  if (!tieneAcceso) {
    throw new HttpsError(
      "permission-denied",
      "No tienes acceso a esta empresa."
    );
  }

  return uid;
}

/**
 * Verifica que el usuario es admin de la plataforma Fluix.
 * @returns uid del usuario
 * @throws HttpsError "unauthenticated" | "permission-denied"
 */
export async function verificarPropietarioPlataforma(
  request: CallableRequest
): Promise<string> {
  const uid = verificarAuth(request);

  const userDoc = await db.collection("usuarios").doc(uid).get();
  if (!userDoc.exists) {
    throw new HttpsError(
      "permission-denied",
      "Usuario no registrado en el sistema."
    );
  }

  const userData = userDoc.data()!;
  if (userData.es_plataforma_admin !== true) {
    throw new HttpsError(
      "permission-denied",
      "Se requieren permisos de administrador de plataforma."
    );
  }

  return uid;
}

