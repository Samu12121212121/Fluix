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
