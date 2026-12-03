// Ejecutar: cd functions && npm run test:reservas
import { test } from "node:test";
import * as assert from "node:assert/strict";
import {
  normalizarConfig, motivoCierre, horasDelDia, dentroDeHorario, huecosLibres, diaSemana,
} from "../src/reservas/disponibilidad";

// 2026-12-07 es lunes; 2026-12-08 martes; 2026-12-13 domingo
const base = {
  dias_activos: [1, 2, 3, 4, 5],
  horario: {
    "1": { apertura: "09:00", cierre: "14:00", franjas: [{ inicio: "09:00", fin: "14:00" }, { inicio: "17:00", fin: "20:00" }] },
    "2": { apertura: "10:00", cierre: "12:00" },
    "3": { apertura: "09:00", cierre: "20:00" }, "4": { apertura: "09:00", cierre: "20:00" },
    "5": { apertura: "09:00", cierre: "20:00" },
  },
  dias_cerrados: ["2026-12-09"],
  intervalos_cerrados: [{ inicio: "2026-12-24", fin: "2026-12-26" }],
  duracion_slot_minutos: 60,
  aforo_maximo_por_franja: 2,
};
const cfg = normalizarConfig(base, {});
const lunes8 = new Date("2026-12-01T08:00:00Z"); // 1 dic, 09:00 en Madrid

test("día de la semana ISO", () => {
  assert.equal(diaSemana("2026-12-07"), 1);
  assert.equal(diaSemana("2026-12-13"), 7);
});

test("cierres: días no activos, fechas sueltas e intervalos", () => {
  assert.equal(motivoCierre(cfg, "2026-12-07"), null);
  assert.ok(motivoCierre(cfg, "2026-12-13"));          // domingo
  assert.ok(motivoCierre(cfg, "2026-12-09"));          // fecha cerrada
  assert.ok(motivoCierre(cfg, "2026-12-25"));          // dentro del intervalo
  assert.equal(motivoCierre(cfg, "2026-12-28"), null);   // lunes tras el intervalo
});

test("turno partido: horas de inicio y horario", () => {
  assert.deepEqual(horasDelDia(cfg, "2026-12-07").map((m) => m / 60), [9, 10, 11, 12, 13, 17, 18, 19]);
  assert.equal(dentroDeHorario(cfg, "2026-12-07", 15 * 60), false);
  assert.equal(dentroDeHorario(cfg, "2026-12-07", 17 * 60 + 30), true);
  assert.deepEqual(horasDelDia(cfg, "2026-12-08").map((m) => m / 60), [10, 11]);
});

test("huecos: aforo con solapes por duración y antelación", () => {
  const ocup = [{ ini: 600, fin: 660 }, { ini: 630, fin: 690 }]; // 10:00-11:00 y 10:30-11:30
  const h = huecosLibres(cfg, "2026-12-07", ocup, 60, lunes8).map((x) => x.hora);
  assert.ok(!h.includes("10:00"));   // 2 reservas solapadas = aforo lleno
  assert.ok(h.includes("09:00") && h.includes("12:00"));
  const conAntelacion = normalizarConfig({ ...base, antelacion_min_horas: 24 * 7 }, {});
  assert.deepEqual(huecosLibres(conAntelacion, "2026-12-07", [], 60, lunes8), []);
});

test("sin configuración guardada no se cierra nada (compatibilidad)", () => {
  const vacio = normalizarConfig(undefined, {});
  assert.equal(motivoCierre(vacio, "2026-12-13"), null);
  assert.equal(horasDelDia(vacio, "2026-12-13").length, 20); // 10:00–20:00 cada 30
});
