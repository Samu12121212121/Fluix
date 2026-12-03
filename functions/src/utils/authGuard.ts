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
  // empresa_ids = sedes (multisede). El campo antiguo `empresas_acceso` NO
  // cuenta: las reglas no lo protegían y cualquiera podía escribírselo.
  const empresasAcceso: string[] = Array.isArray(userData.empresa_ids) ? userData.empresa_ids : [];
  const tieneAcceso =
    esPlatAdmin ||
    userData.empresa_id === empresaId ||
    empresasAcceso.includes(empresaId);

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


/**
 * Verifica que el usuario es propietario o admin de la empresa
 * (o admin de plataforma).
 * @returns uid del usuario
 */
export async function verificarAdminEmpresa(
  request: CallableRequest,
  empresaId: string
): Promise<string> {
  const uid = await verificarAuthYEmpresa(request, empresaId);
  const u = (await db.collection("usuarios").doc(uid).get()).data() ?? {};
  if (u.es_plataforma_admin === true || u.rol === "propietario" || u.rol === "admin") {
    return uid;
  }
  throw new HttpsError("permission-denied", "Solo el propietario o un administrador puede hacer esto.");
}

/** Roles que llevan el día a día de la empresa (TPV, caja, equipo). */
export const ROLES_ENCARGADO_O_SUPERIOR = ["propietario", "admin", "encargado"];

/**
 * Verifica que el usuario es titular, admin o encargado de la empresa
 * (o admin de plataforma). Lo usan el TPV y el cierre de caja.
 * @returns uid del usuario
 */
export async function verificarEncargadoEmpresa(
  request: CallableRequest,
  empresaId: string
): Promise<string> {
  const uid = await verificarAuthYEmpresa(request, empresaId);
  const u = (await db.collection("usuarios").doc(uid).get()).data() ?? {};
  if (u.es_plataforma_admin === true || ROLES_ENCARGADO_O_SUPERIOR.includes(String(u.rol ?? ""))) {
    return uid;
  }
  throw new HttpsError("permission-denied", "Solo el titular o un encargado puede hacer esto.");
}
