/**
 * huecos.ts — Huecos libres para reservar (sin sesión).
 *
 *   · disponibilidadReservas (callable): app Explorar.
 *   · huecosReservaWeb (HTTP GET): webs de los negocios.
 *
 * Parámetros: empresaId, y «fecha» (YYYY-MM-DD → horas libres de ese día)
 * o «mes» (YYYY-MM → días en que abre). Opcional servicioId (duración).
 */
import * as admin from "firebase-admin";
import { onCall, onRequest, HttpsError } from "firebase-functions/v2/https";
import {
  leerConfigDisponibilidad, motivoCierre, huecosLibres, ocupacionDelDia, ConfigDisponibilidad,
} from "./disponibilidad";
import { partesMadrid } from "./modelo";

const REGION = "europe-west1";
const RE_FECHA = /^\d{4}-\d{2}-\d{2}$/;
const RE_MES = /^\d{4}-\d{2}$/;

async function duracionServicio(empresaId: string, servicioId: unknown, cfg: ConfigDisponibilidad) {
  if (typeof servicioId !== "string" || !servicioId || servicioId.length > 120) return cfg.slotMin;
  const s = (await admin.firestore().collection("empresas").doc(empresaId)
    .collection("servicios").doc(servicioId).get()).data();
  const d = Number(s?.duracion_minutos ?? s?.duracion);
  return Number.isFinite(d) && d > 0 && d <= 600 ? d : cfg.slotMin;
}

export async function calcularDisponibilidad(p: {
  empresaId?: unknown; fecha?: unknown; mes?: unknown; servicioId?: unknown;
}) {
  const empresaId = typeof p.empresaId === "string" ? p.empresaId : "";
  if (!empresaId || empresaId.length > 128) throw new HttpsError("invalid-argument", "Falta el negocio");
  const empresa = await admin.firestore().collection("empresas").doc(empresaId).get();
  if (!empresa.exists) throw new HttpsError("not-found", "Negocio no encontrado");
  const cfg = await leerConfigDisponibilidad(empresaId);

  const base = {
    slotMinutos: cfg.slotMin,
    antelacionMinHoras: cfg.antelacionMinHoras,
    antelacionMaxDias: cfg.antelacionMaxDias,
    requiereConfirmacion: cfg.requiereConfirmacion,
  };

  if (typeof p.mes === "string" && RE_MES.test(p.mes)) {
    const [y, m] = p.mes.split("-").map(Number);
    const ultimo = new Date(Date.UTC(y, m, 0)).getUTCDate();
    const hoy = partesMadrid(new Date()).fecha;
    const dias: string[] = [];
    for (let d = 1; d <= ultimo; d++) {
      const f = `${p.mes}-${String(d).padStart(2, "0")}`;
      if (f < hoy) continue;
      const dif = Math.round((Date.parse(f) - Date.parse(hoy)) / 86_400_000);
      if (cfg.antelacionMaxDias !== null && dif > cfg.antelacionMaxDias) continue;
      if (!motivoCierre(cfg, f)) dias.push(f);
    }
    return { ...base, diasAbiertos: dias };
  }

  if (typeof p.fecha === "string" && RE_FECHA.test(p.fecha)) {
    const cierre = motivoCierre(cfg, p.fecha);
    if (cierre) return { ...base, abierto: false, motivo: cierre, huecos: [] };
    const duracion = await duracionServicio(empresaId, p.servicioId, cfg);
    const ocupadas = cfg.aforo ? await ocupacionDelDia(empresaId, p.fecha, cfg.slotMin) : [];
    return { ...base, abierto: true, huecos: huecosLibres(cfg, p.fecha, ocupadas, duracion) };
  }
  throw new HttpsError("invalid-argument", "Indica «fecha» (AAAA-MM-DD) o «mes» (AAAA-MM)");
}

export const disponibilidadReservas = onCall({ region: REGION }, (request) =>
  calcularDisponibilidad((request.data ?? {}) as Record<string, unknown>));

export const huecosReservaWeb = onRequest({ region: REGION, cors: true }, async (req, res) => {
  if (req.method !== "GET") {
    res.status(405).json({ error: "Usa GET" });
    return;
  }
  try {
    const q = req.query as Record<string, unknown>;
    const datos = await calcularDisponibilidad({
      empresaId: q.empresa ?? q.empresaId, fecha: q.fecha, mes: q.mes, servicioId: q.servicio,
    });
    res.set("Cache-Control", "public, max-age=30");
    res.json(datos);
  } catch (e) {
    const err = e as HttpsError;
    const status = err.code === "not-found" ? 404 : err.code === "invalid-argument" ? 400 : 500;
    res.status(status).json({ error: err.message ?? "Error" });
  }
});
