// Tests del formato único de reservas.
// Ejecutar: cd functions && npm run test:reservas
import { test } from "node:test";
import * as assert from "node:assert/strict";
import {
  canalDesdeOrigen, detectarEvento, leerReserva, normalizarEstado, parcheFormatoUnico,
} from "../src/reservas/modelo";
import { partesMadrid } from "../src/reservas/modelo";
import { validarEntrada } from "../src/reservas/crearReserva";

const ts = (d: Date) => ({ toDate: () => d });

test("normalizarEstado entiende mayúsculas, minúsculas y sinónimos", () => {
  assert.equal(normalizarEstado("CONFIRMADA"), "confirmada");
  assert.equal(normalizarEstado("confirmada"), "confirmada");
  assert.equal(normalizarEstado("ACEPTADA"), "confirmada");
  assert.equal(normalizarEstado("rechazada"), "cancelada");
  assert.equal(normalizarEstado("CANCELADA"), "cancelada");
  assert.equal(normalizarEstado("COMPLETADA"), "completada");
  assert.equal(normalizarEstado("enCurso"), "en_curso");
  assert.equal(normalizarEstado("NO_ASISTIO"), "no_asistio");
  assert.equal(normalizarEstado(undefined), "pendiente");
  assert.equal(normalizarEstado("PENDIENTE"), "pendiente");
});

test("canalDesdeOrigen agrupa los orígenes antiguos", () => {
  assert.equal(canalDesdeOrigen("web"), "web");
  assert.equal(canalDesdeOrigen("web_widget"), "web");
  assert.equal(canalDesdeOrigen("app_cliente"), "explorar");
  assert.equal(canalDesdeOrigen("fluix_b2c"), "explorar");
  assert.equal(canalDesdeOrigen("tpv_cita"), "tpv");
  assert.equal(canalDesdeOrigen("manual"), "manual");
  assert.equal(canalDesdeOrigen(undefined), "manual");
  assert.equal(canalDesdeOrigen("web", "whatsapp"), "whatsapp");
});

test("leerReserva lee los distintos nombres de campo y formatos de fecha", () => {
  const d = new Date("2026-12-06T20:30:00Z");
  const b2c = leerReserva({
    estado: "pendiente", origen: "fluix_b2c", fecha_hora: ts(d),
    cliente_nombre: "Ana", cliente_email: "ANA@MAIL.COM", cliente_telefono: "600 111 222",
    cliente_uid: "uid1", num_personas: 2,
  });
  assert.equal(b2c.nombre, "Ana");
  assert.equal(b2c.email, "ana@mail.com");
  assert.equal(b2c.telefono, "600 111 222");
  assert.equal(b2c.clienteUid, "uid1");
  assert.equal(b2c.personas, "2");
  assert.equal(b2c.canal, "explorar");
  assert.equal(b2c.fechaHora?.getTime(), d.getTime());

  const web = leerReserva({ estado: "PENDIENTE", origen: "web", fecha_hora: "2026-12-06T20:30:00.000Z",
    nombre_cliente: "Luis", telefono_cliente: "611", comentarios: "Terraza" });
  assert.equal(web.fechaHora?.toISOString(), "2026-12-06T20:30:00.000Z");
  assert.equal(web.notas, "Terraza");
  assert.equal(web.email, null);

  const negocio = leerReserva({ estado: "CONFIRMADA", cliente: "Pepe", telefono: "622" });
  assert.equal(negocio.nombre, "Pepe");
  assert.equal(negocio.estado, "confirmada");
  assert.equal(negocio.canal, "manual");
});

test("detectarEvento: creación, cambios de estado y cambios que no notifican", () => {
  assert.equal(detectarEvento(undefined, { estado: "PENDIENTE" }), "nueva");
  assert.equal(detectarEvento({ estado: "x" }, undefined), null);
  assert.equal(detectarEvento({ estado: "PENDIENTE" }, { estado: "CONFIRMADA" }), "confirmada");
  assert.equal(detectarEvento({ estado: "pendiente" }, { estado: "confirmada" }), "confirmada");
  // Solo cambia mayúsculas → mismo estado, sin aviso (migración segura)
  assert.equal(detectarEvento({ estado: "CONFIRMADA" }, { estado: "confirmada" }), null);
  assert.equal(detectarEvento({ estado: "confirmada" }, { estado: "rechazada" }), "cancelada");
  assert.equal(detectarEvento({ estado: "confirmada" }, { estado: "COMPLETADA" }), "completada");
  assert.equal(detectarEvento({ estado: "confirmada" }, { estado: "pendiente" }), null);
  // Cambios que no tocan el estado (p. ej. marcas internas) no generan avisos
  assert.equal(detectarEvento({ estado: "pendiente" }, { estado: "pendiente", notif_evento_id: "1" }), null);
});

test("validarEntrada", () => {
  const ahora = Date.parse("2026-12-01T10:00:00Z");
  const ok = { nombre: "Ana", telefono: "600111222", fechaHora: "2026-12-06T20:30:00Z" };
  assert.equal(validarEntrada(ok, "web", ahora), null);
  assert.match(validarEntrada({ ...ok, nombre: " " }, "web", ahora)!, /nombre/);
  assert.match(validarEntrada({ ...ok, telefono: null }, "web", ahora)!, /email o un teléfono/);
  assert.equal(validarEntrada({ ...ok, telefono: null }, "manual", ahora), null);
  assert.match(validarEntrada({ ...ok, email: "no-es-email" }, "web", ahora)!, /Email/);
  assert.match(validarEntrada({ ...ok, fechaHora: "2026-11-01T10:00:00Z" }, "web", ahora)!, /pasado/);
  assert.match(validarEntrada({ ...ok, fechaHora: "nope" }, "web", ahora)!, /Fecha/);
  assert.match(validarEntrada({ ...ok, personas: 0 }, "web", ahora)!, /personas/);
});

test("parcheFormatoUnico solo devuelve lo que cambia", () => {
  const p = parcheFormatoUnico({ estado: "CONFIRMADA", origen: "web",
    fecha_hora: "2026-12-06T20:30:00.000Z", cliente_nombre: "Ana" });
  assert.equal(p.estado, "confirmada");
  assert.equal(p.canal, "web");
  assert.ok(p.fecha_hora instanceof Date);
  assert.equal(p.nombre_cliente, "Ana");
  assert.equal(p.recordatorio_enviado, false);

  const yaBien = parcheFormatoUnico({ estado: "pendiente", canal: "web", fecha_hora: ts(new Date()),
    nombre_cliente: "Ana", recordatorio_enviado: false, recordatorio_cliente_enviado: false });
  assert.deepEqual(yaBien, {});
});

test("partesMadrid da día y hora de España (invierno y verano)", () => {
  // 6 dic 20:30 UTC → 21:30 en Madrid (UTC+1)
  assert.deepEqual(partesMadrid(new Date("2026-12-06T20:30:00Z")), { fecha: "2026-12-06", hora: "21:30" });
  // 15 jul 22:30 UTC → 00:30 del día siguiente en Madrid (UTC+2)
  assert.deepEqual(partesMadrid(new Date("2026-07-15T22:30:00Z")), { fecha: "2026-07-16", hora: "00:30" });
});

test("el estado «noPresento» del TPV cuenta como no asistió", () => {
  assert.equal(normalizarEstado("noPresento"), "no_asistio");
  assert.equal(normalizarEstado("enCurso"), "en_curso");
});
