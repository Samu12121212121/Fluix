/**
 * utils/notificaciones.ts
 * Helper compartido para enviar notificaciones push a todos los dispositivos
 * (propietario + admins) de una empresa.
 * Usado por index.ts, automaciones_clientes.ts y otros módulos.
 */

import * as admin from "firebase-admin";
import { esActividad } from "./actividad";

const db      = admin.firestore();
const messaging = admin.messaging();

// ─────────────────────────────────────────────────────────────────────────────
// Recopila todos los tokens FCM activos de una empresa:
//   1. Colección empresas/{id}/dispositivos (fuente principal)
//   2. Fallback: campo token_dispositivo en usuarios con esa empresa_id
// ─────────────────────────────────────────────────────────────────────────────
export async function obtenerTokensEmpresa(empresaId: string): Promise<string[]> {
  const col = db.collection("empresas").doc(empresaId).collection("dispositivos");

  let snapshot = await col.where("activo", "==", true).get();
  if (snapshot.empty) snapshot = await col.get();

  const tokens: string[] = [];
  snapshot.forEach((doc) => {
    const token = doc.data().token as string | undefined;
    if (token && token.length > 10) tokens.push(token);
  });

  // Fallback: buscar en usuarios (propietarios + admins)
  if (tokens.length === 0) {
    console.log(`⚠️ Sin tokens en dispositivos para ${empresaId}, buscando en usuarios...`);
    const usuariosSnap = await db
      .collection("usuarios")
      .where("empresa_id", "==", empresaId)
      .where("activo", "!=", false)
      .get();

    for (const userDoc of usuariosSnap.docs) {
      const tokenUsuario = userDoc.data().token_dispositivo as string | undefined;
      if (tokenUsuario && tokenUsuario.length > 10 && !tokens.includes(tokenUsuario)) {
        tokens.push(tokenUsuario);
        try {
          await col.doc(userDoc.id).set({
            token:                  tokenUsuario,
            uid_usuario:            userDoc.id,
            activo:                 true,
            sincronizado_desde:     "fallback_usuarios",
            ultima_actualizacion:   admin.firestore.FieldValue.serverTimestamp(),
          }, { merge: true });
          console.log(`🔄 Token sincronizado de usuarios/${userDoc.id} → dispositivos`);
        } catch (_) { /* no bloquear el envío */ }
      }
    }
  }

  return tokens;
}

// ─────────────────────────────────────────────────────────────────────────────
// Envía push a TODOS los dispositivos activos de la empresa (propietario + admins).
// Limpia automáticamente los tokens inválidos.
// ─────────────────────────────────────────────────────────────────────────────
export async function enviarNotificacionEmpresa(
  empresaId: string,
  titulo: string,
  cuerpo: string,
  data: Record<string, string> = {}
): Promise<void> {
  // Avisos informativos: van a «Actividad reciente», sin push.
  if (esActividad(data.tipo)) return;
  const tokens = await obtenerTokensEmpresa(empresaId);

  if (tokens.length === 0) {
    console.log(`❌ No hay tokens para empresa ${empresaId} — NO se envía push`);
    return;
  }

  console.log(`📤 Enviando push a ${tokens.length} dispositivo(s) para empresa ${empresaId}: "${titulo}"`);

  const mensaje: admin.messaging.MulticastMessage = {
    tokens,
    notification: { title: titulo, body: cuerpo },
    data:         { empresa_id: empresaId, ...data },
    android: {
      priority: "high",
      notification: {
        channelId: "fluixcrm_canal_principal",
        sound:     "default",
        priority:  "high",
      },
    },
    apns: {
      payload: { aps: { sound: "default", badge: 1 } },
    },
  };

  try {
    const respuesta = await messaging.sendEachForMulticast(mensaje);
    console.log(`✅ Push enviado: ${respuesta.successCount}/${tokens.length}`);

    // Desactivar tokens inválidos
    if (respuesta.failureCount > 0) {
      const tokensAEliminar: string[] = [];
      respuesta.responses.forEach((resp, idx) => {
        if (!resp.success) {
          const code = resp.error?.code ?? "";
          if (
            code === "messaging/registration-token-not-registered" ||
            code === "messaging/invalid-registration-token"
          ) {
            tokensAEliminar.push(tokens[idx]);
          }
        }
      });

      if (tokensAEliminar.length > 0) {
        const dispositivosRef = db
          .collection("empresas").doc(empresaId).collection("dispositivos");
        const invalidSnap = await dispositivosRef
          .where("token", "in", tokensAEliminar).get();
        const batch = db.batch();
        invalidSnap.forEach((doc) => batch.update(doc.ref, { activo: false }));
        await batch.commit();
      }
    }
  } catch (error) {
    console.error("❌ Error enviando notificaciones:", error);
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Avisos internos de la plataforma (cobros, pagos web, soporte, sugerencias,
// informe de salud): SOLO al propietario de Fluix, nunca a empresas cliente.
//
// Antes se enviaban a la empresa (empresa_id) de cada usuario con
// es_plataforma_admin: bandeja y push a TODOS los dispositivos de esa empresa.
// Si ese usuario estaba vinculado a una empresa cliente, sus empleados veían
// datos de otros clientes.
//
// Ahora: bandeja de la empresa propietaria y push solo a los dispositivos de
// los admins de plataforma que pertenecen a ella.
// ─────────────────────────────────────────────────────────────────────────────

/** Empresa de Fluix (la misma que ConstantesApp.empresaPropietariaId en la app). */
export const EMPRESA_PROPIETARIA_ID = "37KyODVYpXYD04VwG3Vf";

export async function notificarPropietarioPlataforma(opts: {
  titulo: string;
  cuerpo: string;
  /** Campos de la notificación en la bandeja (tipo, modulo_destino, entidad_id…). */
  bandeja?: Record<string, unknown>;
  /** Datos del push. */
  data?: Record<string, string>;
}): Promise<void> {
  const { titulo, cuerpo } = opts;
  const admins = await db.collection("usuarios").where("es_plataforma_admin", "==", true).get();
  const propietarios = admins.docs.filter((a) => a.data().empresa_id === EMPRESA_PROPIETARIA_ID);
  if (propietarios.length === 0) {
    console.error("[plataforma] Ningún admin de plataforma en la empresa propietaria: aviso no entregado en la app");
    return;
  }

  try {
    await db.collection("notificaciones").doc(EMPRESA_PROPIETARIA_ID).collection("items").add({
      modulo_destino: "",
      ...(opts.bandeja ?? {}),
      titulo,
      cuerpo,
      timestamp: admin.firestore.FieldValue.serverTimestamp(),
      leida: false,
    });
  } catch (e) {
    console.error("[plataforma] No se pudo escribir en la bandeja:", e);
  }

  const tokens = new Set<string>();
  for (const p of propietarios) {
    const t = p.data().token_dispositivo as string | undefined;
    if (t && t.length > 10) tokens.add(t);
    try {
      const disp = await db.collection("empresas").doc(EMPRESA_PROPIETARIA_ID)
        .collection("dispositivos").doc(p.id).get();
      const td = disp.data()?.token as string | undefined;
      if (td && td.length > 10 && disp.data()?.activo !== false) tokens.add(td);
    } catch (e) {
      console.error(`[plataforma] No se pudo leer el dispositivo de ${p.id}:`, e);
    }
  }
  if (tokens.size === 0) {
    console.warn("[plataforma] El propietario no tiene dispositivos registrados: solo bandeja");
    return;
  }
  try {
    const r = await messaging.sendEachForMulticast({
      tokens: [...tokens],
      notification: { title: titulo, body: cuerpo.split("\n")[0] },
      data: opts.data ?? {},
      apns: { payload: { aps: { sound: "default" } } },
      android: { notification: { sound: "default", channelId: "fluix_general" } },
    });
    if (r.failureCount > 0) console.warn(`[plataforma] Push: ${r.failureCount} de ${tokens.size} fallidos`);
  } catch (e) {
    console.error("[plataforma] Error enviando el push:", e);
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Push SOLO a quien tiene acceso al módulo (propietario/admin siempre; staff
// si el módulo está en sus modulos_permitidos). Evita que un empleado sin
// acceso a reservas reciba avisos de reservas, clientes, etc.
// ─────────────────────────────────────────────────────────────────────────────

/** Módulos por defecto del staff sin `modulos_permitidos` (PermisosService). */
const MODULOS_STAFF_POR_DEFECTO = ["reservas", "citas", "valoraciones"]; // sin «clientes»: datos personales
// Igual que MODULOS_ENCARGADO() en firestore.rules.
const MODULOS_ENCARGADO = [
  "reservas", "citas", "clientes", "valoraciones", "estadisticas", "servicios", "pedidos",
  "tpv", "tareas", "empleados", "vacaciones", "fichaje", "catalogo",
];

/** Alias: tener «citas» da acceso a las reservas y viceversa. */
const ALIAS_MODULO: Record<string, string[]> = {
  reservas: ["reservas", "citas"],
  citas: ["reservas", "citas"],
};

export function usuarioPuedeVerModulo(
  usuario: FirebaseFirestore.DocumentData | undefined,
  modulo: string
): boolean {
  if (!usuario) return false;
  if (usuario.activo === false) return false;
  const rol = String(usuario.rol ?? "");
  if (usuario.es_plataforma_admin === true) return true;
  if (rol === "propietario" || rol === "admin") return true;
  if (rol === "encargado") return (ALIAS_MODULO[modulo] ?? [modulo]).some((m) => MODULOS_ENCARGADO.includes(m));
  if (rol !== "staff" && rol !== "empleado") return false;
  const permitidos: string[] = Array.isArray(usuario.modulos_permitidos)
    ? usuario.modulos_permitidos
    : MODULOS_STAFF_POR_DEFECTO;
  return (ALIAS_MODULO[modulo] ?? [modulo]).some((m) => permitidos.includes(m));
}

export async function enviarNotificacionEquipoModulo(
  empresaId: string,
  modulo: string,
  titulo: string,
  cuerpo: string,
  data: Record<string, string> = {}
): Promise<void> {
  if (esActividad(data.tipo)) return;
  const disp = await db.collection("empresas").doc(empresaId)
    .collection("dispositivos").where("activo", "==", true).get();
  if (disp.empty) return;

  const uids = [...new Set(disp.docs
    .map((d) => d.data().uid_usuario as string | undefined)
    .filter((u): u is string => !!u))];
  const refs = uids.map((u) => db.collection("usuarios").doc(u));
  const usuarios = refs.length ? await db.getAll(...refs) : [];
  const permitido = new Map(usuarios.map((u) => [u.id, usuarioPuedeVerModulo(u.data(), modulo)]));

  const tokens = [...new Set(disp.docs
    .filter((d) => {
      const uid = d.data().uid_usuario as string | undefined;
      return uid ? permitido.get(uid) === true : false;
    })
    .map((d) => d.data().token as string | undefined)
    .filter((t): t is string => !!t && t.length > 10))];
  if (tokens.length === 0) return;

  const respuesta = await messaging.sendEachForMulticast({
    tokens,
    notification: { title: titulo, body: cuerpo },
    data: { empresa_id: empresaId, modulo, ...data },
    android: {
      priority: "high",
      notification: { channelId: "fluixcrm_canal_principal", sound: "default", priority: "high" },
    },
    apns: { payload: { aps: { sound: "default", badge: 1 } } },
  });

  // Desactivar tokens caducados
  const invalidos = respuesta.responses
    .map((r, i) => (!r.success &&
      ["messaging/registration-token-not-registered", "messaging/invalid-registration-token"]
        .includes(r.error?.code ?? "")) ? tokens[i] : null)
    .filter((t): t is string => !!t);
  if (invalidos.length) {
    const batch = db.batch();
    disp.docs.filter((d) => invalidos.includes(d.data().token)).forEach((d) =>
      batch.update(d.ref, { activo: false }));
    await batch.commit();
  }
}
