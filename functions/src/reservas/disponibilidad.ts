/**
 * disponibilidad.ts — Cuándo se puede reservar.
 *
 * Fuente única: empresas/{id}/configuracion/reservas (la pantalla
 * «Configuración de reservas» de la app). La leen:
 *   · crearReservaInterna → rechaza reservas externas fuera de horario,
 *     en días cerrados, sin antelación o sin plazas;
 *   · disponibilidadReservas (callable + HTTP) → huecos libres para la web
 *     y Explorar.
 *
 * Si el negocio nunca ha guardado la configuración no se valida el horario
 * (compatibilidad): solo se ofrecen huecos por defecto de 10:00 a 20:00.
 */
import * as admin from "firebase-admin";
import { aFecha, partesMadrid } from "./modelo";

export interface Franja { ini: number; fin: number } // minutos desde 00:00

export interface ConfigDisponibilidad {
  configurado: boolean;
  diasActivos: number[];                 // 1 = lunes … 7 = domingo
  franjas: Record<number, Franja[]>;     // por día de la semana
  cerradosFechas: Set<string>;           // YYYY-MM-DD
  recurrentes: number[];                 // días de la semana siempre cerrados
  intervalos: { ini: string; fin: string }[];
  slotMin: number;
  slotsManuales: Record<number, string[]>;
  aforo: number | null;                  // reservas a la vez
  antelacionMinHoras: number;
  antelacionMaxDias: number | null;
  webActiva: boolean;
  requiereConfirmacion: boolean;
}

const aMin = (h: string): number | null => {
  const m = /^(\d{1,2}):(\d{2})$/.exec(String(h ?? "").trim());
  if (!m) return null;
  const v = Number(m[1]) * 60 + Number(m[2]);
  return v >= 0 && v <= 24 * 60 ? v : null;
};
export const aHora = (min: number) =>
  `${String(Math.floor(min / 60)).padStart(2, "0")}:${String(min % 60).padStart(2, "0")}`;

/** Día de la semana ISO (1 = lunes) de una fecha «YYYY-MM-DD». */
export function diaSemana(fecha: string): number {
  const [y, m, d] = fecha.split("-").map(Number);
  const w = new Date(Date.UTC(y, m - 1, d)).getUTCDay();
  return w === 0 ? 7 : w;
}

const num = (v: unknown): number | null => {
  const n = Number(v);
  return Number.isFinite(n) ? n : null;
};

/** Convierte los documentos guardados en una configuración normalizada. */
export function normalizarConfig(
  c: FirebaseFirestore.DocumentData | undefined,
  legado: FirebaseFirestore.DocumentData | undefined = {}
): ConfigDisponibilidad {
  const d = c ?? {};
  const l = legado ?? {};
  const franjas: Record<number, Franja[]> = {};
  const horario = (d.horario ?? {}) as Record<string, any>;
  for (const [k, v] of Object.entries(horario)) {
    const dia = Number(k);
    const lista: Franja[] = [];
    const tramos = Array.isArray(v?.franjas) && v.franjas.length
      ? v.franjas
      : [{ inicio: v?.apertura, fin: v?.cierre }];
    for (const t of tramos) {
      const ini = aMin(t?.inicio ?? t?.apertura);
      const fin = aMin(t?.fin ?? t?.cierre);
      if (ini !== null && fin !== null && fin > ini) lista.push({ ini, fin });
    }
    if (lista.length) franjas[dia] = lista.sort((a, b) => a.ini - b.ini);
  }
  const slotsManuales: Record<number, string[]> = {};
  for (const [k, v] of Object.entries((d.horarios_reserva ?? {}) as Record<string, unknown>)) {
    if (Array.isArray(v) && v.length) slotsManuales[Number(k)] = v.map(String).filter((h) => aMin(h) !== null);
  }
  const aforo = num(l.capacidad_maxima ?? d.aforo_maximo_por_franja);
  const antMin = num(d.antelacion_min_horas ?? l.antelacion_min_horas);
  const antMax = num(d.antelacion_max_dias ?? l.antelacion_max_dias);
  const slot = num(d.duracion_slot_minutos);
  return {
    configurado: !!c,
    diasActivos: Array.isArray(d.dias_activos) ? d.dias_activos.map(Number) : [1, 2, 3, 4, 5, 6, 7],
    franjas,
    cerradosFechas: new Set((Array.isArray(d.dias_cerrados) ? d.dias_cerrados : []).map(String)),
    recurrentes: Array.isArray(d.dias_recurrentes_cerrados) ? d.dias_recurrentes_cerrados.map(Number) : [],
    intervalos: (Array.isArray(d.intervalos_cerrados) ? d.intervalos_cerrados : [])
      .map((i: any) => ({ ini: String(i?.inicio ?? ""), fin: String(i?.fin ?? "") }))
      .filter((i: { ini: string; fin: string }) => /^\d{4}-\d{2}-\d{2}$/.test(i.ini) && /^\d{4}-\d{2}-\d{2}$/.test(i.fin)),
    slotMin: slot && slot >= 5 && slot <= 240 ? slot : 30,
    slotsManuales,
    aforo: aforo && aforo > 0 ? aforo : null,
    antelacionMinHoras: antMin && antMin > 0 ? antMin : 0,
    antelacionMaxDias: antMax && antMax > 0 ? antMax : null,
    webActiva: d.activo !== false,
    requiereConfirmacion: (l.requiere_confirmacion ?? d.requiere_confirmacion) === true,
  };
}

export async function leerConfigDisponibilidad(empresaId: string): Promise<ConfigDisponibilidad> {
  const emp = admin.firestore().collection("empresas").doc(empresaId);
  const [c, l] = await Promise.all([
    emp.collection("configuracion").doc("reservas").get(),
    emp.collection("config_reservas").doc("config").get(),
  ]);
  return normalizarConfig(c.exists ? c.data() : undefined, l.data());
}

/** Motivo por el que el negocio está cerrado ese día, o null si abre. */
export function motivoCierre(cfg: ConfigDisponibilidad, fecha: string): string | null {
  if (!cfg.configurado) return null;
  const dia = diaSemana(fecha);
  if (!cfg.diasActivos.includes(dia) || cfg.recurrentes.includes(dia)) return "Ese día el negocio no abre";
  if (cfg.cerradosFechas.has(fecha)) return "El negocio está cerrado ese día";
  if (cfg.intervalos.some((i) => fecha >= i.ini && fecha <= i.fin)) return "El negocio está cerrado esos días";
  if (!(cfg.franjas[dia]?.length)) return "Ese día el negocio no abre";
  return null;
}

/** Horas de inicio posibles del día (sin mirar ocupación). */
export function horasDelDia(cfg: ConfigDisponibilidad, fecha: string): number[] {
  if (motivoCierre(cfg, fecha)) return [];
  const dia = diaSemana(fecha);
  if (!cfg.configurado) {
    const r: number[] = [];
    for (let m = 10 * 60; m < 20 * 60; m += 30) r.push(m);
    return r;
  }
  const manuales = cfg.slotsManuales[dia];
  if (manuales?.length) return manuales.map((h) => aMin(h)!).sort((a, b) => a - b);
  const r: number[] = [];
  for (const f of cfg.franjas[dia] ?? []) {
    for (let m = f.ini; m < f.fin; m += cfg.slotMin) r.push(m);
  }
  return r;
}

/** ¿La hora cae dentro del horario de ese día? */
export function dentroDeHorario(cfg: ConfigDisponibilidad, fecha: string, minuto: number): boolean {
  if (!cfg.configurado) return true;
  const dia = diaSemana(fecha);
  return (cfg.franjas[dia] ?? []).some((f) => minuto >= f.ini && minuto < f.fin);
}

export interface Ocupacion { ini: number; fin: number }

/** Reservas que se solapan con [ini, fin). */
export function solapadas(ocupadas: Ocupacion[], ini: number, fin: number): number {
  return ocupadas.filter((o) => o.ini < fin && ini < o.fin).length;
}

/**
 * Huecos libres de un día: horas en las que se puede empezar una reserva de
 * [duracion] minutos sin superar el aforo ni romper la antelación.
 */
export function huecosLibres(
  cfg: ConfigDisponibilidad, fecha: string, ocupadas: Ocupacion[],
  duracion: number, ahora: Date = new Date()
): { hora: string; libres: number | null }[] {
  const hoy = partesMadrid(ahora);
  const ahoraMin = Number(hoy.hora.slice(0, 2)) * 60 + Number(hoy.hora.slice(3));
  const limiteMin = ahoraMin + cfg.antelacionMinHoras * 60;
  const dias = Math.round((Date.parse(fecha) - Date.parse(hoy.fecha)) / 86_400_000);
  if (dias < 0) return [];
  if (cfg.antelacionMaxDias !== null && dias > cfg.antelacionMaxDias) return [];
  return horasDelDia(cfg, fecha)
    .filter((m) => dias * 24 * 60 + m >= limiteMin)
    .map((m) => {
      const libres = cfg.aforo === null ? null : cfg.aforo - solapadas(ocupadas, m, m + duracion);
      return { hora: aHora(m), libres };
    })
    .filter((h) => h.libres === null || h.libres > 0);
}

/** Reservas activas de un día (hora de España) como intervalos ocupados. */
export async function ocupacionDelDia(
  empresaId: string, fecha: string, slotMin: number
): Promise<Ocupacion[]> {
  const [y, m, d] = fecha.split("-").map(Number);
  const desde = new Date(Date.UTC(y, m - 1, d) - 26 * 3600_000);
  const hasta = new Date(Date.UTC(y, m - 1, d) + 50 * 3600_000);
  const snap = await admin.firestore().collection("empresas").doc(empresaId).collection("reservas")
    .where("fecha_hora", ">=", admin.firestore.Timestamp.fromDate(desde))
    .where("fecha_hora", "<", admin.firestore.Timestamp.fromDate(hasta))
    .get();
  const res: Ocupacion[] = [];
  for (const doc of snap.docs) {
    const r = doc.data();
    if (["cancelada", "rechazada", "no_asistio"].includes(String(r.estado ?? "").toLowerCase())) continue;
    const fh = aFecha(r.fecha_hora);
    if (!fh) continue;
    const p = partesMadrid(fh);
    if (p.fecha !== fecha) continue;
    const ini = aMin(p.hora)!;
    const dur = num(r.duracion_minutos) ?? slotMin;
    res.push({ ini, fin: ini + (dur > 0 ? dur : slotMin) });
  }
  return res;
}
