// Remitente único de los emails (resend_service.ts). Ejecutar: npm run test:email
import { test } from "node:test";
import * as assert from "node:assert/strict";
import { cabeceraFrom, nombreRemitente, emailValido } from "../src/resend_service";

test("el remitente es siempre noreply@fluixtech.com con el nombre de la empresa", () => {
  assert.equal(cabeceraFrom("Bar Pepe"), "Bar Pepe <noreply@fluixtech.com>");
  // Aunque llegue otra dirección (dominio no verificado), se ignora
  assert.equal(cabeceraFrom("Bar Pepe <info@barpepe.es>"), "Bar Pepe <noreply@fluixtech.com>");
  assert.equal(cabeceraFrom("Fluix CRM <facturas@fluixtech.com>"), "Fluix CRM <noreply@fluixtech.com>");
  assert.equal(cabeceraFrom(undefined), "Fluix CRM <noreply@fluixtech.com>");
});

test("el nombre no puede inyectar cabeceras ni otra dirección", () => {
  assert.equal(nombreRemitente('Mala\r\nBcc: x@y.com'), "Mala Bcc: x@y.com");
  assert.equal(nombreRemitente('"Bar" <a@b.c'), "Bar a@b.c");
  assert.equal(nombreRemitente("   "), "Fluix CRM");
  assert.ok(nombreRemitente("x".repeat(200)).length <= 70);
});

test("reply_to solo con correos válidos", () => {
  assert.equal(emailValido(" info@bar.es "), "info@bar.es");
  assert.equal(emailValido("no-es-email"), undefined);
  assert.equal(emailValido("a@b.c\r\nBcc: x@y.z"), undefined);
  assert.equal(emailValido(null), undefined);
});

test("reply_to llega a la API de Resend (contrato del SDK, sin red)", async () => {
  const { Resend } = await import("resend");
  const { payloadResend } = await import("../src/resend_service");
  let cuerpo: Record<string, unknown> = {};
  const fetchOriginal = globalThis.fetch;
  globalThis.fetch = (async (_url: unknown, init?: { body?: string }) => {
    cuerpo = JSON.parse(String(init?.body ?? "{}"));
    return new Response(JSON.stringify({ id: "x" }), { status: 200, headers: { "content-type": "application/json" } });
  }) as typeof fetch;
  try {
    const p = payloadResend({ to: "c@d.es", subject: "Hola\r\nBcc: x@y.z", html: "<p>x</p>" }, "Bar Pepe", "info@bar.es");
    await new Resend("re_test_123").emails.send(p);
  } finally {
    globalThis.fetch = fetchOriginal;
  }
  assert.equal(cuerpo.from, "Bar Pepe <noreply@fluixtech.com>");
  assert.equal(cuerpo.reply_to, "info@bar.es");
  assert.equal(cuerpo.subject, "Hola Bcc: x@y.z");
});

test("sin correo válido de la empresa no se envía reply_to", () => {
  const { payloadResend } = require("../src/resend_service");
  assert.equal(payloadResend({ to: "c@d.es", subject: "s", html: "h" }, "Bar", "no-es-email").replyTo, undefined);
});

test("bcc: solo correos válidos y llega a la API como bcc", () => {
  const { payloadResend } = require("../src/resend_service");
  const p = payloadResend({ to: "c@d.es", bcc: ["info@editorialnazari.com", "mal"], subject: "s", html: "h" }, "Nazarí", null);
  assert.deepEqual(p.bcc, ["info@editorialnazari.com"]);
  assert.equal(payloadResend({ to: "c@d.es", subject: "s", html: "h" }, "Bar", null).bcc, undefined);
});
