// Tests de la licencia de pantallas del TPV (lógica pura).
// Ejecutar: cd functions && npm run test:tpv
import { test } from "node:test";
import * as assert from "node:assert/strict";
import {
  CADUCIDAD_MS, SIN_LIMITE, decidirApertura, estaActiva, limitePantallas,
  pantallaIdValido, pantallasParaLimpiar, Pantalla,
} from "../src/tpv/pantallasLogica";

const ahora = new Date("2026-12-03T20:00:00Z");
const hace = (ms: number) => new Date(ahora.getTime() - ms);
const p = (id: string, latidoMs: number | null, cerrada = false): Pantalla =>
  ({ id, ultimo_latido: latidoMs === null ? null : hace(latidoMs), cerrada });

test("limitePantallas: número fijado por la plataforma", () => {
  assert.equal(limitePantallas({ estado: "ACTIVA", tpv_pantallas: 3 }), 3);
  assert.equal(limitePantallas({ estado: "PRUEBA", tpv_pantallas: 1 }), 1);
  assert.equal(limitePantallas({ estado: "ACTIVA", tpv_pantallas: 0 }), 0);
  assert.equal(limitePantallas({ estado: "ACTIVA", tpv_pantallas: 2.7 }), 2);
  assert.equal(limitePantallas({ estado: "ACTIVA", tpv_pantallas: -4 }), 0);
});

test("limitePantallas: suscripción no activa → 0; demo → sin límite", () => {
  assert.equal(limitePantallas(undefined), 0);
  assert.equal(limitePantallas({ estado: "VENCIDA", tpv_pantallas: 3 }), 0);
  assert.equal(limitePantallas({ estado: "SUSPENDIDA", es_demo: true }), SIN_LIMITE);
});

test("limitePantallas: transición desde el Pack Gestión u override → 1", () => {
  assert.equal(limitePantallas({ estado: "ACTIVA", packs_activos: ["gestion"] }), 1);
  assert.equal(limitePantallas({ estado: "ACTIVA", modulos_override: ["tpv"] }), 1);
  assert.equal(limitePantallas({ estado: "ACTIVA", packs_activos: ["fiscal"] }), 0);
  // Si la plataforma fija un número, manda sobre el pack
  assert.equal(limitePantallas({ estado: "ACTIVA", packs_activos: ["gestion"], tpv_pantallas: 4 }), 4);
});

test("estaActiva: caduca sin latido y nunca cuenta si está cerrada", () => {
  assert.equal(estaActiva(p("a", 1000), ahora), true);
  assert.equal(estaActiva(p("a", CADUCIDAD_MS + 1), ahora), false);
  assert.equal(estaActiva(p("a", 1000, true), ahora), false);
  assert.equal(estaActiva(p("a", null), ahora), false);
});

test("decidirApertura: entra si hay hueco, no si está lleno", () => {
  const dos = [p("a", 1000), p("b", 1000)];
  assert.deepEqual(decidirApertura(dos, "c", 3, ahora), { ok: true, reutiliza: false });
  const r = decidirApertura(dos, "c", 2, ahora);
  assert.equal(r.ok, false);
  if (!r.ok) {
    assert.equal(r.motivo, "limite");
    assert.deepEqual(r.abiertas.map((x) => x.id), ["a", "b"]);
  }
});

test("decidirApertura: la pantalla que ya tenía plaza la conserva aunque baje el límite", () => {
  const tres = [p("a", 1000), p("b", 1000), p("c", 1000)];
  assert.deepEqual(decidirApertura(tres, "b", 2, ahora), { ok: true, reutiliza: true });
});

test("decidirApertura: las caducadas y cerradas no ocupan plaza", () => {
  const varias = [p("a", CADUCIDAD_MS + 5000), p("b", 1000, true), p("c", 1000)];
  assert.deepEqual(decidirApertura(varias, "d", 2, ahora), { ok: true, reutiliza: false });
});

test("decidirApertura: sin licencia de TPV no se abre ninguna", () => {
  const r = decidirApertura([], "a", 0, ahora);
  assert.equal(r.ok, false);
  if (!r.ok) assert.equal(r.motivo, "sin_licencia");
});

test("pantallasParaLimpiar: solo las de hace más de un día", () => {
  const ids = pantallasParaLimpiar([p("a", 1000), p("b", 25 * 3600 * 1000), p("c", null)], ahora);
  assert.deepEqual(ids, ["b", "c"]);
});

test("pantallaIdValido", () => {
  assert.equal(pantallaIdValido("abcDEF12_-"), true);
  assert.equal(pantallaIdValido("corto"), false);
  assert.equal(pantallaIdValido("../../usuarios/x"), false);
  assert.equal(pantallaIdValido(42), false);
});
