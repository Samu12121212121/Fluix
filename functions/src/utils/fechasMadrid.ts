/**
 * T36 (docs/PLAN_CORRECCIONES.md): las Cloud Functions corren en UTC; los
 * límites de «hoy» deben calcularse en hora de Madrid (CET/CEST).
 */
const ZONA = "Europe/Madrid";

interface Partes { y: number; m: number; d: number; h: number; min: number; s: number }

export function partesMadrid(fecha: Date = new Date()): Partes {
  const f = new Intl.DateTimeFormat("en-CA", {
    timeZone: ZONA, year: "numeric", month: "2-digit", day: "2-digit",
    hour: "2-digit", minute: "2-digit", second: "2-digit", hour12: false,
  }).formatToParts(fecha);
  const v = (t: string) => Number(f.find((p) => p.type === t)?.value ?? 0);
  return { y: v("year"), m: v("month"), d: v("day"), h: v("hour") % 24, min: v("minute"), s: v("second") };
}

/** Desfase de Madrid respecto a UTC (ms) en ese instante. */
function desfaseMadridMs(utcMs: number): number {
  const p = partesMadrid(new Date(utcMs));
  return Date.UTC(p.y, p.m - 1, p.d, p.h, p.min, p.s) - utcMs;
}

/** Instante UTC de una hora local de Madrid (mes 1-12; el día puede desbordar). */
export function horaMadrid(y: number, m: number, d: number, h = 0, min = 0): Date {
  const aprox = Date.UTC(y, m - 1, d, h, min);
  const primero = aprox - desfaseMadridMs(aprox);
  return new Date(aprox - desfaseMadridMs(primero));
}

/** [inicio, fin) del día de Madrid que contiene `fecha`, como instantes UTC. */
export function diaMadrid(fecha: Date = new Date()): { inicio: Date; fin: Date; clave: string } {
  const p = partesMadrid(fecha);
  const inicio = horaMadrid(p.y, p.m, p.d);
  const fin = horaMadrid(p.y, p.m, p.d + 1);
  const clave = `${p.y}-${String(p.m).padStart(2, "0")}-${String(p.d).padStart(2, "0")}`;
  return { inicio, fin, clave };
}
