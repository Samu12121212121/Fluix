// Contrato común de los webhooks de Stripe (stripe/webhookComun.ts).
// Necesita el emulador de Firestore:
//   cd functions && npx firebase emulators:exec --only firestore --project demo-fluix "npm run test:stripe"
import { test, before } from "node:test";
import * as assert from "node:assert/strict";
import * as admin from "firebase-admin";
import Stripe from "stripe";
import { listaSecretos, verificarEvento, procesarUnaVez } from "../src/stripe/webhookComun";

const HAY_EMULADOR = !!process.env.FIRESTORE_EMULATOR_HOST;

before(() => {
  if (HAY_EMULADOR && admin.apps.length === 0) admin.initializeApp({ projectId: "demo-fluix" });
});

const evento = (id: string) => ({ id, type: "checkout.session.completed", livemode: false } as Stripe.Event);

test("listaSecretos admite varios whsec separados por coma", () => {
  assert.deepEqual(listaSecretos(" whsec_a , whsec_b,,"), ["whsec_a", "whsec_b"]);
  assert.deepEqual(listaSecretos(undefined), []);
});

test("verificarEvento: acepta la firma de cualquiera de los secretos; rechaza el resto", () => {
  const payload = JSON.stringify({ id: "evt_1", object: "event", type: "checkout.session.completed", data: { object: {} } });
  const stripe = new Stripe("sk_test_x", { apiVersion: "2024-06-20" });
  const header = stripe.webhooks.generateTestHeaderString({ payload, secret: "whsec_test" });
  const req = (sig: string | undefined) => ({ headers: { "stripe-signature": sig }, rawBody: Buffer.from(payload) }) as any;

  assert.equal(verificarEvento(req(header), ["whsec_live", "whsec_test"])?.id, "evt_1");
  assert.equal(verificarEvento(req(header), ["whsec_otro"]), null);
  assert.equal(verificarEvento(req(undefined), ["whsec_test"]), null);
  assert.equal(verificarEvento(req(header), []), null);
});

test("procesarUnaVez: procesa una vez; el reenvío es duplicado", { skip: !HAY_EMULADOR }, async () => {
  let n = 0;
  const ev = evento(`evt_ok_${Date.now()}`);
  assert.equal(await procesarUnaVez("t", ev.id, ev, async () => { n++; }), "ok");
  assert.equal(await procesarUnaVez("t", ev.id, ev, async () => { n++; }), "duplicado");
  assert.equal(n, 1);
});

test("procesarUnaVez: si falla queda en error, relanza, y el reintento vuelve a procesar", { skip: !HAY_EMULADOR }, async () => {
  const ev = evento(`evt_err_${Date.now()}`);
  await assert.rejects(procesarUnaVez("t", ev.id, ev, async () => { throw new Error("boom"); }), /boom/);
  const doc = await admin.firestore().collection("stripe_processed_events").doc(ev.id).get();
  assert.equal(doc.get("estado"), "error");
  assert.equal(doc.get("ultimo_error"), "boom");

  let n = 0;
  assert.equal(await procesarUnaVez("t", ev.id, ev, async () => { n++; }), "ok");
  assert.equal(n, 1);
  const fin = await admin.firestore().collection("stripe_processed_events").doc(ev.id).get();
  assert.equal(fin.get("estado"), "ok");
  assert.equal(fin.get("intentos"), 2);
});

test("procesarUnaVez: mientras otra instancia lo procesa responde en_curso", { skip: !HAY_EMULADOR }, async () => {
  const ev = evento(`evt_conc_${Date.now()}`);
  let soltar!: () => void;
  const bloqueo = new Promise<void>((r) => { soltar = r; });
  const primera = procesarUnaVez("t", ev.id, ev, () => bloqueo);
  await new Promise((r) => setTimeout(r, 300));
  assert.equal(await procesarUnaVez("t", ev.id, ev, async () => undefined), "en_curso");
  soltar();
  assert.equal(await primera, "ok");
});

test("procesarUnaVez: documentos antiguos sin estado cuentan como procesados", { skip: !HAY_EMULADOR }, async () => {
  const ev = evento(`evt_legado_${Date.now()}`);
  await admin.firestore().collection("stripe_processed_events").doc(ev.id).set({ event_id: ev.id });
  let n = 0;
  assert.equal(await procesarUnaVez("t", ev.id, ev, async () => { n++; }), "duplicado");
  assert.equal(n, 0);
});
