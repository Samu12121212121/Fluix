/**
 * reservas/crearReserva.ts — PUERTA ÚNICA de entrada de reservas.
 *
 * Todos los canales acaban en `crearReservaInterna`, que valida, decide el
 * estado inicial y guarda la reserva SIEMPRE en el formato único
 * (estado en minúsculas, fecha_hora Timestamp, canal, datos de contacto).
 * Los avisos los envía después `notificarReserva` (canal único).
 *
 *   crearReserva     (callable) → app Explorar (cliente con cuenta) y app del negocio
 *   crearReservaWeb  (HTTP POST)→ webs de los negocios (sin cuenta)
 *   (futuro) bot de WhatsApp    → crearReservaInterna(..., { canal: "whatsapp" })
 *
 * Confirmación: empresas/{id}/config_reservas/config.requiere_confirmacion
 *   true  → la reserva entra «pendiente» y el negocio la acepta o rechaza.
 *   false → entra «confirmada» (confirmación automática). Es el valor por
 *           defecto si el negocio no lo ha configurado.
 */

import { onCall, onRequest, HttpsError } from "firebase-functions/v2/https";
import * as admin from "firebase-admin";
import * as crypto from "crypto";
import { CanalReserva, EstadoReserva, partesMadrid } from "./modelo";

const REGION = "europe-west1";

export interface EntradaReserva {
  nombre: string;
  email?: string | null;
  telefono?: string | null;
  /** ISO 8601 con zona («2026-12-06T21:30:00+01:00») o milisegundos. */
  fechaHora: string | number;
  servicio?: string | null;
  servicioId?: string | null;
  profesionalId?: string | null;
  profesionalNombre?: string | null;
  personas?: number | null;
  /** Solo reservas apuntadas por el negocio (manual/teléfono/TPV). */
  precio?: number | null;
  zona?: string | null;
  notas?: string | null;
  alergenos?: string | null;
  camposExtra?: Record<string, unknown> | null;
}

export interface ContextoReserva {
  canal: CanalReserva;
  clienteUid?: string | null;
  /** Solo para el negocio (manual/teléfono): estado inicial elegido. */
  estadoInicial?: EstadoReserva;
  creadoPor?: string | null;
}

/** Campo `origen` antiguo, para que las pantallas actuales sigan funcionando. */
const ORIGEN_LEGADO: Record<CanalReserva, string> = {
  web: "web",
  explorar: "app_cliente",
  whatsapp: "whatsapp",
  telefono: "telefono",
  manual: "manual",
  tpv: "tpv_cita",
};

const RE_EMAIL = /^[^\s@<>]{1,64}@[^\s@<>]{1,190}\.[a-z]{2,}$/i;

function limpiar(v: unknown, max: number): string | null {
  if (v === null || v === undefined) return null;
  const s = String(v).replace(/[\u0000-\u001f]/g, " ").trim();
  return s ? s.slice(0, max) : null;
}

/** Valida la entrada. Devuelve el mensaje de error o null. */
export function validarEntrada(e: EntradaReserva, canal: CanalReserva, ahora = Date.now()): string | null {
  const nombre = limpiar(e?.nombre, 100);
  if (!nombre) return "El nombre es obligatorio";
  const email = limpiar(e.email, 200);
  if (email && !RE_EMAIL.test(email)) return "Email no válido";
  const tel = limpiar(e.telefono, 30);
  if (tel && tel.replace(/\D/g, "").length < 6) return "Teléfono no válido";
  if (canal !== "manual" && canal !== "tpv" && !email && !tel) {
    return "Indica un email o un teléfono de contacto";
  }
  const f = new Date(e.fechaHora as any);
  if (isNaN(f.getTime())) return "Fecha no válida";
  if (canal !== "manual" && canal !== "tpv" && f.getTime() < ahora - 5 * 60_000) {
    return "La fecha ya ha pasado";
  }
  if (f.getTime() > ahora + 366 * 24 * 3600_000) return "Fecha demasiado lejana";
  if (e.personas !== undefined && e.personas !== null) {
    const p = Number(e.personas);
    if (!Number.isInteger(p) || p < 1 || p > 500) return "Número de personas no válido";
  }
  if (e.camposExtra && (typeof e.camposExtra !== "object" || Object.keys(e.camposExtra).length > 20)) {
    return "Campos extra no válidos";
  }
  return null;
}

async function configConfirmacion(empresaId: string): Promise<{
  requiereConfirmacion: boolean; capacidad: number | null; antelacionMinHoras: number; webActiva: boolean;
}> {
  const db = admin.firestore();
  const [cfg, web] = await Promise.all([
    db.collection("empresas").doc(empresaId).collection("config_reservas").doc("config").get(),
    db.collection("empresas").doc(empresaId).collection("configuracion").doc("reservas").get(),
  ]);
  const c = cfg.data() ?? {};
  const w = web.data() ?? {};
  const capacidad = Number(c.capacidad_maxima ?? w.aforo_maximo_por_franja);
  return {
    requiereConfirmacion: c.requiere_confirmacion === true,
    capacidad: Number.isFinite(capacidad) && capacidad > 0 ? capacidad : null,
    antelacionMinHoras: Number.isFinite(Number(c.antelacion_min_horas)) ? Number(c.antelacion_min_horas) : 0,
    webActiva: w.activo !== false,
  };
}

export async function crearReservaInterna(
  empresaId: string,
  entrada: EntradaReserva,
  ctx: ContextoReserva
): Promise<{ reservaId: string; estado: EstadoReserva }> {
  const error = validarEntrada(entrada, ctx.canal);
  if (error) throw new HttpsError("invalid-argument", error);

  const db = admin.firestore();
  const empresa = await db.collection("empresas").doc(empresaId).get();
  if (!empresa.exists) throw new HttpsError("not-found", "Negocio no encontrado");

  const cfg = await configConfirmacion(empresaId);
  const externa = ctx.canal !== "manual" && ctx.canal !== "tpv";
  if (ctx.canal === "web" && !cfg.webActiva) {
    throw new HttpsError("failed-precondition", "Este negocio no acepta reservas online ahora mismo");
  }

  const fecha = new Date(entrada.fechaHora as any);
  if (externa && fecha.getTime() < Date.now() + cfg.antelacionMinHoras * 3600_000) {
    throw new HttpsError("failed-precondition",
      `Reserva con al menos ${cfg.antelacionMinHoras} h de antelación`);
  }

  const fechaTs = admin.firestore.Timestamp.fromDate(fecha);
  const col = db.collection("empresas").doc(empresaId).collection("reservas");

  // Aforo por franja (reservas no canceladas a la misma hora)
  if (externa && cfg.capacidad) {
    const mismas = await col.where("fecha_hora", "==", fechaTs).get();
    const ocupadas = mismas.docs.filter((d) =>
      !["cancelada", "rechazada", "no_asistio"].includes(String(d.data().estado ?? "").toLowerCase())).length;
    if (ocupadas >= cfg.capacidad) {
      throw new HttpsError("resource-exhausted", "No quedan plazas para esa hora");
    }
  }

  const estado: EstadoReserva = externa
    ? (cfg.requiereConfirmacion ? "pendiente" : "confirmada")
    : (ctx.estadoInicial === "pendiente" ? "pendiente" : "confirmada");

  const email = limpiar(entrada.email, 200)?.toLowerCase() ?? null;
  const camposExtra: Record<string, string> = {};
  for (const [k, v] of Object.entries(entrada.camposExtra ?? {}).slice(0, 20)) {
    const val = limpiar(v, 300);
    if (val) camposExtra[String(k).slice(0, 60)] = val;
  }

  // Nombre del negocio (para «Mis reservas» del cliente)
  const negocioSnap = await db.collection("negocios_publicos")
    .where("empresaIdVinculada", "==", empresaId).limit(1).get();
  const negocio = negocioSnap.empty ? null : negocioSnap.docs[0];
  const negocioNombre = (negocio?.data().nombre as string) ||
    (empresa.data()?.nombre as string) || null;

  // Campos que usa la agenda del TPV (peluquería/estética): día y hora en
  // texto, profesional y duración (del servicio si se conoce).
  const enMadrid = partesMadrid(fecha);
  const profesionalId = limpiar(entrada.profesionalId, 120);
  const servicioId = limpiar(entrada.servicioId, 120);
  let duracion = 30;
  if (servicioId) {
    const serv = (await db.collection("empresas").doc(empresaId)
      .collection("servicios").doc(servicioId).get()).data();
    const d = Number(serv?.duracion_minutos ?? serv?.duracion);
    if (Number.isFinite(d) && d > 0 && d <= 600) duracion = d;
  }

  const ref = col.doc();
  await ref.set({
    estado,
    canal: ctx.canal,
    origen: ORIGEN_LEGADO[ctx.canal],
    fecha_hora: fechaTs,
    nombre_cliente: limpiar(entrada.nombre, 100),
    email_cliente: email,
    telefono_cliente: limpiar(entrada.telefono, 30),
    ...(ctx.clienteUid ? { cliente_uid: ctx.clienteUid, usuario_uid: ctx.clienteUid } : {}),
    servicio: limpiar(entrada.servicio, 120),
    servicio_id: servicioId,
    profesional_id: profesionalId,
    // Compatibilidad con la agenda del TPV
    fecha: enMadrid.fecha,
    hora_inicio: enMadrid.hora,
    prof_id: profesionalId,
    duracion_minutos: duracion,
    cliente_nombre: limpiar(entrada.nombre, 100),
    cliente_telefono: limpiar(entrada.telefono, 30),
    servicio_nombre: limpiar(entrada.servicio, 120),
    nombre_profesional: limpiar(entrada.profesionalNombre, 120),
    negocio_id: negocio?.id ?? null,
    negocio_nombre: negocioNombre,
    numero_personas: entrada.personas ? Number(entrada.personas) : null,
    ...(!externa && entrada.precio != null && Number.isFinite(Number(entrada.precio)) && Number(entrada.precio) >= 0
      ? { precio: Number(entrada.precio) } : {}),
    zona: limpiar(entrada.zona, 60),
    notas: limpiar(entrada.notas, 1000),
    alergenos: limpiar(entrada.alergenos, 300),
    campos_extra: camposExtra,
    recordatorio_enviado: false,
    recordatorio_cliente_enviado: false,
    creado_por: ctx.creadoPor ?? null,
    // Marca de que entró por la puerta única (las que no la tienen vienen de
    // scripts antiguos que escriben directamente en Firestore).
    entrada_via: "puerta_unica",
    fecha_creacion: admin.firestore.FieldValue.serverTimestamp(),
  });
  return { reservaId: ref.id, estado };
}

// ── Callable: app Explorar y app del negocio ─────────────────────────────────

export const crearReserva = onCall({ region: REGION }, async (request) => {
  if (!request.auth) throw new HttpsError("unauthenticated", "Inicia sesión para reservar");
  const uid = request.auth.uid;
  const data = (request.data ?? {}) as EntradaReserva & {
    empresaId?: string; canal?: string; estadoInicial?: EstadoReserva;
  };
  if (!data.empresaId || typeof data.empresaId !== "string") {
    throw new HttpsError("invalid-argument", "empresaId es obligatorio");
  }

  const usuario = (await admin.firestore().collection("usuarios").doc(uid).get()).data() ?? {};
  const esDelNegocio =
    usuario.empresa_id === data.empresaId ||
    (Array.isArray(usuario.empresa_ids) && usuario.empresa_ids.includes(data.empresaId));

  if (esDelNegocio) {
    // El negocio apunta una reserva (teléfono, mostrador…)
    const canal: CanalReserva = data.canal === "telefono" ? "telefono" : data.canal === "tpv" ? "tpv" : "manual";
    return crearReservaInterna(data.empresaId, data, {
      canal, estadoInicial: data.estadoInicial, creadoPor: uid,
    });
  }

  // Cliente de Explorar: la reserva queda ligada a SU cuenta
  return crearReservaInterna(data.empresaId, {
    ...data,
    nombre: data.nombre || (usuario.nombre as string) || request.auth.token.name || "",
    email: data.email || (request.auth.token.email as string | undefined) || (usuario.correo as string) || null,
    telefono: data.telefono || (usuario.telefono as string) || null,
  }, { canal: "explorar", clienteUid: uid, creadoPor: uid });
});

// ── HTTP: webs de los negocios (sin cuenta) ──────────────────────────────────

const MAX_POR_IP_HORA = 10;

async function dentroDeLimite(ip: string): Promise<boolean> {
  const db = admin.firestore();
  const id = crypto.createHash("sha256").update(ip).digest("hex").slice(0, 32);
  const ref = db.collection("limites_reservas_web").doc(id);
  return db.runTransaction(async (tx) => {
    const s = await tx.get(ref);
    const ahora = Date.now();
    const d = s.data();
    const ventanaInicio = d && ahora - d.desde < 3600_000 ? d.desde : ahora;
    const n = d && ventanaInicio === d.desde ? d.n + 1 : 1;
    if (n > MAX_POR_IP_HORA) return false;
    tx.set(ref, { desde: ventanaInicio, n, expira: admin.firestore.Timestamp.fromMillis(ahora + 3600_000) });
    return true;
  });
}

export const crearReservaWeb = onRequest({ region: REGION, cors: true }, async (req, res) => {
  if (req.method !== "POST") { res.status(405).json({ ok: false, error: "Usa POST" }); return; }
  const body = (typeof req.body === "string" ? JSON.parse(req.body || "{}") : req.body) ?? {};

  // Honeypot: los bots rellenan el campo oculto «website»
  if (body.website) { res.json({ ok: true }); return; }

  const empresaId = typeof body.empresaId === "string" ? body.empresaId : "";
  if (!empresaId || empresaId.length > 128) {
    res.status(400).json({ ok: false, error: "empresaId es obligatorio" });
    return;
  }

  const ip = String(req.headers["x-forwarded-for"] ?? req.ip ?? "").split(",")[0].trim() || "desconocida";
  if (!(await dentroDeLimite(ip))) {
    res.status(429).json({ ok: false, error: "Demasiadas reservas. Inténtalo más tarde." });
    return;
  }

  try {
    const r = await crearReservaInterna(empresaId, body as EntradaReserva, { canal: "web" });
    res.json({ ok: true, ...r });
  } catch (e) {
    if (e instanceof HttpsError) {
      const status = e.code === "not-found" ? 404 : e.code === "resource-exhausted" ? 409 : 400;
      res.status(status).json({ ok: false, error: e.message });
      return;
    }
    console.error("[crearReservaWeb]", e);
    res.status(500).json({ ok: false, error: "No se pudo crear la reserva" });
  }
});

// ── Vincular reservas web hechas sin cuenta ──────────────────────────────────
// Si el cliente reservó en la web de un negocio sin iniciar sesión y luego
// usa Explorar con el MISMO email (verificado), esas reservas pasan a su
// cuenta y las ve en «Mis reservas». Exigimos email verificado para que nadie
// pueda adueñarse de reservas ajenas registrándose con el correo de otro.

export const vincularMisReservas = onCall({ region: REGION }, async (request) => {
  if (!request.auth) throw new HttpsError("unauthenticated", "Inicia sesión");
  const email = String(request.auth.token.email ?? "").toLowerCase();
  if (!email || request.auth.token.email_verified !== true) return { vinculadas: 0 };

  const db = admin.firestore();
  const snap = await db.collectionGroup("reservas")
    .where("email_cliente", "==", email).limit(100).get();
  const batch = db.batch();
  let n = 0;
  for (const d of snap.docs) {
    const empresaRef = d.ref.parent.parent;
    if (!empresaRef || empresaRef.parent.id !== "empresas") continue;
    if (d.data().cliente_uid) continue;
    batch.update(d.ref, { cliente_uid: request.auth.uid, usuario_uid: request.auth.uid });
    n++;
  }
  if (n) await batch.commit();
  return { vinculadas: n };
});
