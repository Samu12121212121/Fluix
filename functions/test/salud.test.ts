// Control de fallos de emails, cobros y webhooks (semana 1) e informe diario.
// Reproduce los fallos reales de diciembre de 2026 (Nazarí sin confirmaciones,
// emails rechazados por Resend, webhook con la firma equivocada).
// Necesita el emulador de Firestore:
//   firebase emulators:exec --only firestore --project demo-fluix "cd functions && npm run test:salud"
import { test, before, beforeEach } from "node:test";
import * as assert from "node:assert/strict";
import * as admin from "firebase-admin";

const HAY_EMULADOR = !!process.env.FIRESTORE_EMULATOR_HOST;
const NAZARI = "0PoomHYDUJf5w8tDFRLhFi9iURF3";

if (HAY_EMULADOR && !admin.apps.length) admin.initializeApp({ projectId: "demo-fluix" });

// Se importan después de initializeApp: los módulos leen admin.firestore() al cargar.
let salud: typeof import("../src/utils/saludEnvios");
let informe: typeof import("../src/informeSaludDiario");
let reservas: typeof import("../src/reservas/notificarReserva");

before(async () => {
  if (!HAY_EMULADOR) return;
  salud = await import("../src/utils/saludEnvios");
  informe = await import("../src/informeSaludDiario");
  reservas = await import("../src/reservas/notificarReserva");
});

async function vaciar(): Promise<void> {
  await fetch(
    `http://${process.env.FIRESTORE_EMULATOR_HOST}/emulator/v1/projects/demo-fluix/databases/(default)/documents`,
    { method: "DELETE" },
  );
}

beforeEach(async () => { if (HAY_EMULADOR) await vaciar(); });

const opts = { skip: !HAY_EMULADOR };

test("registrarEnvioEmail: un envío correcto deja el estado en el documento", opts, async () => {
  const ref = admin.firestore().doc(`empresas/${NAZARI}/pedidos_web_nazari/p1`);
  await ref.set({ estado_pago: "pagado" });
  const ok = await salud.registrarEnvioEmail({
    funcion: "test", tipo: "confirmacion_pedido", destinatario: "a@b.es",
    resultado: { exito: true, id: "re_1" }, empresaId: NAZARI, ref, campo: "emailConfirmacion",
  });
  assert.equal(ok, true);
  const d = (await ref.get()).data()!;
  assert.equal(d.emailConfirmacionEnviado, true);
  assert.equal(d.emailConfirmacionId, "re_1");
  assert.equal(d.emailConfirmacionError, undefined);
});

test("registrarEnvioEmail: un rechazo de Resend NO cuenta como enviado", opts, async () => {
  const ref = admin.firestore().doc("empresas/e1/pedidos/p1");
  await ref.set({ estado: "enviado" });
  const ok = await salud.registrarEnvioEmail({
    funcion: "test", tipo: "pedido_enviado", destinatario: "a@b.es",
    resultado: { exito: false, error: "The editorialnazari.com domain is not verified" },
    empresaId: "e1", ref, campo: "emailEnvio",
  });
  assert.equal(ok, false);
  const d = (await ref.get()).data()!;
  assert.equal(d.emailEnvioEnviado, false);
  assert.match(String(d.emailEnvioError), /not verified/);
  const reg = await admin.firestore().collection(salud.COL_REGISTRO_EMAILS).get();
  assert.equal(reg.size, 1);
  assert.equal(reg.docs[0].get("exito"), false);
});

test("registrarIncidencia: varias en la misma hora se agrupan con contador", opts, async () => {
  for (let i = 0; i < 3; i++) {
    await salud.registrarIncidencia({ origen: "stripeWebhookNazari", tipo: "firma_invalida", detalle: "x" });
  }
  const inc = await admin.firestore().collection(salud.COL_INCIDENCIAS).get();
  assert.equal(inc.size, 1);
  assert.equal(inc.docs[0].get("contador"), 3);
});

test("informe: sin problemas dice «Todo en orden»", opts, async () => {
  const r = await informe.generarInformeSalud();
  assert.equal(r.problemas, 0);
  assert.match(r.resumen, /Todo en orden/);
});

test("informe: detecta el caso de Nazarí (pagado sin confirmación) y el webhook mal firmado", opts, async () => {
  const ahora = admin.firestore.FieldValue.serverTimestamp();
  await admin.firestore().doc(`empresas/${NAZARI}`).set({ nombre: "Editorial Nazarí" });
  await admin.firestore().doc(`empresas/${NAZARI}/pedidos_web_nazari/8I7FJ6UNxx`).set({
    estado_pago: "pagado", metodo_pago: "stripe", email: "cliente@gmail.com",
    items: [{ titulo: "Libro", es_ebook: false }], fecha_pago: ahora, fecha_creacion: ahora,
    emailNotificado: true,
  });
  await salud.registrarIncidencia({
    origen: "stripeWebhookNazari", tipo: "firma_invalida", detalle: "Firma ausente o inválida",
  });

  const r = await informe.generarInformeSalud();
  assert.ok(r.problemas >= 2, `problemas = ${r.problemas}`);
  assert.match(r.resumen, /problema/);
});

test("informe: un pedido pagado CON confirmación no se marca", opts, async () => {
  const ahora = admin.firestore.FieldValue.serverTimestamp();
  await admin.firestore().doc(`empresas/${NAZARI}`).set({ nombre: "Editorial Nazarí" });
  await admin.firestore().doc(`empresas/${NAZARI}/pedidos_web_nazari/ok1`).set({
    estado_pago: "pagado", metodo_pago: "stripe", email: "cliente@gmail.com",
    items: [{ titulo: "Libro", es_ebook: false }], fecha_pago: ahora, fecha_creacion: ahora,
    emailConfirmacionEnviado: true, emailNotificado: true,
  });
  const r = await informe.generarInformeSalud();
  assert.equal(r.problemas, 0, r.resumen);
});

test("reservas: el campo de estado del email coincide con el que revisa el informe", opts, () => {
  assert.equal(reservas.campoEmailCliente("reserva_confirmada"), "emailConfirmacion");
  assert.equal(reservas.campoEmailCliente("reserva_cancelada"), "emailCancelacion");
});

test("informe: reserva confirmada de cliente de la app (aviso por push) no es «sin email»", opts, async () => {
  const ahora = admin.firestore.FieldValue.serverTimestamp();
  await admin.firestore().doc("empresas/jt").set({ nombre: "Juanita Taberna" });
  await admin.firestore().doc("empresas/jt/reservas/r1").set({
    estado: "confirmada", email_cliente: "c@d.es", cliente_uid: "u1",
    clienteNotificadoPush: true, fecha_creacion: ahora, fecha_modificacion: ahora,
  });
  await admin.firestore().doc("empresas/jt/reservas/r2").set({
    estado: "confirmada", email_cliente: "x@y.es", fecha_creacion: ahora, fecha_modificacion: ahora,
  });
  const r = await informe.generarInformeSalud();
  // Solo r2 (sin email ni push) debe aparecer.
  assert.equal(r.problemas, 1, r.resumen);
});
