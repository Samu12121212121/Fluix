/**
 * Lógica pura de la licencia de pantallas del TPV (sin Firestore, testeable).
 *
 * El TPV se vende por pantallas abiertas a la vez. La plataforma fija el
 * número en empresas/{id}/suscripcion/actual.tpv_pantallas (presupuesto a
 * medida). Cada dispositivo con el TPV abierto ocupa una plaza mientras manda
 * un latido; si deja de mandarlo, la plaza se libera sola.
 */

/** Sin latido durante este tiempo, la pantalla deja de ocupar plaza. */
export const CADUCIDAD_MS = 3 * 60 * 1000;

/** Límite para cuentas demo y la plataforma (sin licencia que contar). */
export const SIN_LIMITE = 99;

export interface Suscripcion {
  estado?: unknown;
  es_demo?: unknown;
  tpv_pantallas?: unknown;
  packs_activos?: unknown;
  modulos_override?: unknown;
}

export interface Pantalla {
  id: string;
  uid?: string;
  nombre_usuario?: string;
  dispositivo?: string;
  ultimo_latido?: Date | null;
  cerrada?: boolean;
}

const lista = (v: unknown): string[] => (Array.isArray(v) ? v.map(String) : []);

/**
 * Cuántas pantallas puede tener abiertas la empresa.
 *  - Suscripción no activa → 0.
 *  - Demo → sin límite.
 *  - `tpv_pantallas` numérico → ese número (lo pone la plataforma).
 *  - Transición: empresas con el TPV por el Pack Gestión antiguo o por
 *    `modulos_override` y sin número fijado → 1 pantalla.
 */
export function limitePantallas(s: Suscripcion | undefined): number {
  if (!s) return 0;
  if (s.es_demo === true) return SIN_LIMITE;
  const estado = String(s.estado ?? "").toUpperCase();
  if (estado !== "ACTIVA" && estado !== "PRUEBA") return 0;
  if (typeof s.tpv_pantallas === "number" && Number.isFinite(s.tpv_pantallas)) {
    return Math.max(0, Math.floor(s.tpv_pantallas));
  }
  if (lista(s.packs_activos).includes("gestion") || lista(s.modulos_override).includes("tpv")) {
    return 1;
  }
  return 0;
}

export function estaActiva(p: Pantalla, ahora: Date): boolean {
  if (p.cerrada === true || !p.ultimo_latido) return false;
  return ahora.getTime() - p.ultimo_latido.getTime() < CADUCIDAD_MS;
}

export type ResultadoApertura =
  | { ok: true; reutiliza: boolean }
  | { ok: false; motivo: "sin_licencia" | "limite"; limite: number; abiertas: Pantalla[] };

/**
 * ¿Puede abrirse (u ocupar de nuevo su plaza) la pantalla `pantallaId`?
 * Una pantalla que ya tenía plaza activa la conserva aunque se haya bajado
 * el límite después; las demás solo entran si hay hueco.
 */
export function decidirApertura(
  pantallas: Pantalla[],
  pantallaId: string,
  limite: number,
  ahora: Date
): ResultadoApertura {
  const activas = pantallas.filter((p) => estaActiva(p, ahora));
  if (activas.some((p) => p.id === pantallaId)) return { ok: true, reutiliza: true };
  if (limite <= 0) return { ok: false, motivo: "sin_licencia", limite, abiertas: [] };
  if (activas.length >= limite) return { ok: false, motivo: "limite", limite, abiertas: activas };
  return { ok: true, reutiliza: false };
}

/** Pantallas caducadas o cerradas hace rato: se pueden borrar. */
export function pantallasParaLimpiar(pantallas: Pantalla[], ahora: Date): string[] {
  const umbral = 24 * 60 * 60 * 1000;
  return pantallas
    .filter((p) => !p.ultimo_latido || ahora.getTime() - p.ultimo_latido.getTime() > umbral)
    .map((p) => p.id);
}

/** Id de pantalla: lo genera la app (uno por instalación). */
export function pantallaIdValido(id: unknown): id is string {
  return typeof id === "string" && /^[A-Za-z0-9_-]{8,64}$/.test(id);
}
