/**
 * reservas/modelo.ts — Formato único de reserva.
 *
 * Hoy las reservas llegan con formatos distintos según el canal (estado en
 * MAYÚSCULAS o minúsculas, fecha Timestamp o String ISO, nombre_cliente o
 * cliente_nombre…). Todo el backend lee las reservas a través de
 * `leerReserva`, que entiende todos esos formatos y devuelve uno solo.
 *
 * Funciones puras (sin Firestore) para poder probarlas.
 */

export type EstadoReserva =
  | "pendiente"
  | "confirmada"
  | "en_curso"
  | "completada"
  | "cancelada"
  | "no_asistio";

/** Por dónde entró la reserva. */
export type CanalReserva = "web" | "explorar" | "whatsapp" | "telefono" | "manual" | "tpv";

export const ETIQUETA_CANAL: Record<CanalReserva, string> = {
  web: "Web",
  explorar: "App Explorar",
  whatsapp: "WhatsApp",
  telefono: "Teléfono",
  manual: "Manual",
  tpv: "TPV",
};

export interface ReservaNormalizada {
  estado: EstadoReserva;
  canal: CanalReserva;
  fechaHora: Date | null;
  nombre: string;
  email: string | null;
  telefono: string | null;
  servicio: string | null;
  personas: string | null;
  zona: string | null;
  alergenos: string | null;
  notas: string | null;
  mensajeNegocio: string | null;
  motivoCancelacion: string | null;
  /** «cliente» si la canceló el propio cliente desde Explorar. */
  canceladaPor: string | null;
  /** Cuenta de cliente de Explorar (usuarios/{uid}). */
  clienteUid: string | null;
  /** Ficha del CRM (empresas/{id}/clientes/{id}). */
  clienteId: string | null;
  negocioNombre: string | null;
  camposExtra: Record<string, unknown>;
}

type Datos = Record<string, any>;

function texto(...valores: unknown[]): string | null {
  for (const v of valores) {
    if (typeof v === "string" && v.trim()) return v.trim();
    if (typeof v === "number" && Number.isFinite(v)) return String(v);
  }
  return null;
}

export function normalizarEstado(raw: unknown): EstadoReserva {
  const e = String(raw ?? "").trim().toLowerCase().replace(/[\s-]/g, "_");
  switch (e) {
    case "confirmada":
    case "aceptada":
    case "accepted":
      return "confirmada";
    case "cancelada":
    case "rechazada":
    case "rejected":
    case "cancelled":
    case "expired":
    case "expirada":
      return "cancelada";
    case "completada":
    case "completed":
    case "finalizada":
      return "completada";
    case "en_curso":
    case "encurso":
    case "en_progreso":
      return "en_curso";
    case "no_asistio":
    case "noasistio":
    case "no_show":
    case "nopresento":
    case "no_presento":
      return "no_asistio";
    default:
      return "pendiente";
  }
}

export function canalDesdeOrigen(origen: unknown, canal?: unknown): CanalReserva {
  const c = String(canal ?? "").toLowerCase();
  if (["web", "explorar", "whatsapp", "telefono", "manual", "tpv"].includes(c)) {
    return c as CanalReserva;
  }
  const o = String(origen ?? "").toLowerCase();
  if (o.startsWith("web")) return "web"; // web, web_widget, web_publica
  if (["app_cliente", "fluix_b2c", "explorar", "app"].includes(o)) return "explorar";
  if (o.startsWith("tpv")) return "tpv"; // tpv_cita, tpv_peluqueria
  if (o.includes("whatsapp")) return "whatsapp";
  if (o === "telefono" || o === "teléfono") return "telefono";
  return "manual"; // manual, owner_manual, demo, vacío
}

/** Acepta Timestamp de Firestore, Date, String ISO o {_seconds}. */
export function aFecha(raw: unknown): Date | null {
  if (!raw) return null;
  if (raw instanceof Date) return isNaN(raw.getTime()) ? null : raw;
  const r = raw as any;
  if (typeof r.toDate === "function") return r.toDate();
  if (typeof r._seconds === "number") return new Date(r._seconds * 1000);
  if (typeof r.seconds === "number") return new Date(r.seconds * 1000);
  if (typeof raw === "string") {
    const d = new Date(raw);
    return isNaN(d.getTime()) ? null : d;
  }
  return null;
}

/** Fecha y hora de la reserva, venga en el campo que venga. */
function fechaHoraDe(d: Datos): Date | null {
  const directa = aFecha(d.fecha_hora);
  if (directa) return directa;
  // Formato «fecha» (YYYY-MM-DD o Timestamp) + «hora»/«hora_inicio» (HH:mm)
  const hora = texto(d.hora, d.hora_inicio, d.time);
  const fecha = d.fecha ?? d.date;
  if (typeof fecha === "string" && /^\d{4}-\d{2}-\d{2}$/.test(fecha)) {
    // Hora local de Madrid aproximada: se interpreta como hora local del servidor
    // solo como último recurso (las reservas nuevas siempre traen fecha_hora).
    return aFecha(`${fecha}T${hora && /^\d{1,2}:\d{2}$/.test(hora) ? hora.padStart(5, "0") : "00:00"}:00`);
  }
  return aFecha(fecha);
}

export function leerReserva(d: Datos): ReservaNormalizada {
  const alergenosRaw = d.alergenos;
  const alergenos =
    alergenosRaw === true || alergenosRaw === "si"
      ? texto(d.alergenos_detalle, d.detalle_alergenos) ?? "Sí"
      : null;
  const camposExtra =
    d.campos_extra && typeof d.campos_extra === "object" && !Array.isArray(d.campos_extra)
      ? (d.campos_extra as Record<string, unknown>)
      : {};
  return {
    estado: normalizarEstado(d.estado ?? d.status),
    canal: canalDesdeOrigen(d.origen, d.canal),
    fechaHora: fechaHoraDe(d),
    nombre: texto(d.nombre_cliente, d.cliente_nombre, d.cliente, d.usuario_nombre,
      d.nombre, d.customerName) ?? "",
    email: (texto(d.email_cliente, d.cliente_email, d.correo_cliente, d.usuario_email,
      d.email, d.correo, d.customerEmail) ?? "").toLowerCase() || null,
    telefono: texto(d.telefono_cliente, d.cliente_telefono, d.telefono, d.phone),
    servicio: texto(d.servicio_nombre, d.servicio),
    personas: texto(d.numero_personas, d.num_personas, d.personas, d.comensales, d.guests),
    zona: texto(d.zona, d.sala, d.ubicacion, d.zona_mesa),
    alergenos,
    notas: texto(d.notas, d.comentarios, d.nota, d.mensaje, d.notes),
    mensajeNegocio: texto(d.mensaje_negocio),
    motivoCancelacion: texto(d.motivo_cancelacion),
    canceladaPor: texto(d.cancelada_por),
    clienteUid: texto(d.cliente_uid, d.usuario_uid, d.usuarioUid),
    clienteId: texto(d.cliente_id),
    negocioNombre: texto(d.negocio_nombre, d.empresa_nombre),
    camposExtra,
  };
}

/** «sábado, 6 de diciembre, 21:30» en hora de Madrid. */
export function formatearFechaHora(fecha: Date | null): string {
  if (!fecha) return "Fecha pendiente";
  return fecha.toLocaleString("es-ES", {
    weekday: "long", day: "numeric", month: "long",
    hour: "2-digit", minute: "2-digit",
    timeZone: "Europe/Madrid",
  });
}

/** Últimos 9 dígitos del teléfono (para casar +34 / espacios). */
export function normalizarTelefono(t: string | null | undefined): string {
  return String(t ?? "").replace(/\D/g, "").slice(-9);
}

/** Evento de notificación que provoca un cambio en la reserva. */
export type EventoReserva = "nueva" | "confirmada" | "cancelada" | "completada" | "no_asistio";

/**
 * Decide qué evento notificar comparando antes/después.
 * - creación → «nueva» (aunque ya venga confirmada).
 * - cambio de estado → el estado nuevo, si es notificable.
 */
export function detectarEvento(antes: Datos | undefined, despues: Datos | undefined): EventoReserva | null {
  if (!despues) return null; // borrado
  if (!antes) return "nueva";
  const a = normalizarEstado(antes.estado ?? antes.status);
  const b = normalizarEstado(despues.estado ?? despues.status);
  if (a === b) return null;
  if (b === "confirmada" || b === "cancelada" || b === "completada" || b === "no_asistio") return b;
  return null;
}

/**
 * Cambios para pasar una reserva antigua al formato único (migración).
 * Devuelve solo los campos que cambian; `fecha_hora` se devuelve como Date
 * para que quien escriba la convierta a Timestamp.
 */
export function parcheFormatoUnico(d: Datos): Record<string, unknown> {
  const r = leerReserva(d);
  const p: Record<string, unknown> = {};
  if (d.estado !== r.estado) p.estado = r.estado;
  if (d.canal !== r.canal) p.canal = r.canal;
  const esTimestamp = d.fecha_hora && typeof d.fecha_hora.toDate === "function";
  if (!esTimestamp && r.fechaHora) p.fecha_hora = r.fechaHora;
  if (!d.nombre_cliente && r.nombre) p.nombre_cliente = r.nombre;
  if (!d.email_cliente && r.email) p.email_cliente = r.email;
  if (!d.telefono_cliente && r.telefono) p.telefono_cliente = r.telefono;
  if (!d.cliente_uid && r.clienteUid) p.cliente_uid = r.clienteUid;
  if (d.recordatorio_enviado === undefined) p.recordatorio_enviado = false;
  if (d.recordatorio_cliente_enviado === undefined) p.recordatorio_cliente_enviado = false;
  return p;
}

/**
 * Día («YYYY-MM-DD») y hora («HH:mm») en hora de España. Los usa la agenda
 * del TPV de peluquería, que busca las citas del día por estos campos.
 */
export function partesMadrid(fecha: Date): { fecha: string; hora: string } {
  const p = Object.fromEntries(new Intl.DateTimeFormat("en-GB", {
    timeZone: "Europe/Madrid", year: "numeric", month: "2-digit", day: "2-digit",
    hour: "2-digit", minute: "2-digit", hourCycle: "h23",
  }).formatToParts(fecha).map((x) => [x.type, x.value]));
  return { fecha: `${p.year}-${p.month}-${p.day}`, hora: `${p.hour}:${p.minute}` };
}
