// Tests de storage.rules (requiere emuladores de Firestore y Storage):
//   npx firebase emulators:exec --only firestore,storage --project demo-fluix \
//     "node --test --test-concurrency=1 tests/firestore_rules/"
const { test, before, after } = require("node:test");
const fs = require("node:fs");
const path = require("node:path");
const { initializeTestEnvironment, assertSucceeds, assertFails } = require("@firebase/rules-unit-testing");
const { doc, setDoc } = require("firebase/firestore");
const { ref, uploadBytes, getBytes, listAll } = require("firebase/storage");

let env;
const raiz = path.join(__dirname, "..", "..");
const png = new Uint8Array([137, 80, 78, 71, 13, 10, 26, 10]);
const subir = (st, p, tipo = "image/png") => uploadBytes(ref(st, p), png, { contentType: tipo });

before(async () => {
  env = await initializeTestEnvironment({
    projectId: "demo-fluix",
    firestore: { rules: fs.readFileSync(path.join(raiz, "firestore.rules"), "utf8") },
    storage: { rules: fs.readFileSync(path.join(raiz, "storage.rules"), "utf8") },
  });
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, "usuarios/adminA"), { rol: "admin", empresa_id: "A" });
    await setDoc(doc(db, "usuarios/staffA"), { rol: "staff", empresa_id: "A" });
    await setDoc(doc(db, "usuarios/cliente"), { rol: "clienteFinal", empresa_id: "" });
    await setDoc(doc(db, "negocios_publicos/nA"), { nombre: "A", empresaIdVinculada: "A" });
    const st = ctx.storage();
    await subir(st, "empresas/A/nominas/2026-11.pdf", "application/pdf");
    await subir(st, "manuscritos/novela.pdf", "application/pdf");
    await subir(st, "cache/A/catalogo-data.js", "application/javascript"); // lo haría la Cloud Function
  });
});
after(async () => env && env.cleanup());

const st = (uid) => env.authenticatedContext(uid).storage();

test("nóminas: las lee la empresa, no un cliente B2C ni otra empresa", async () => {
  await assertSucceeds(getBytes(ref(st("staffA"), "empresas/A/nominas/2026-11.pdf")));
  await assertFails(getBytes(ref(st("cliente"), "empresas/A/nominas/2026-11.pdf")));
  await assertFails(listAll(ref(st("cliente"), "empresas/A/nominas")));
});

test("JavaScript de las webs: solo lo escribe la empresa", async () => {
  // La caché de las webs solo la escriben las Cloud Functions (Admin SDK).
  await assertFails(subir(st("adminA"), "cache/A/catalogo-data.js", "application/javascript"));
  await assertFails(subir(st("adminA"), "cache/catalogo-data.js", "application/javascript"));
  await assertFails(subir(st("cliente"), "cache/A/catalogo-data.js", "application/javascript"));
  await assertSucceeds(getBytes(ref(env.unauthenticatedContext().storage(), "cache/A/catalogo-data.js")));
  await assertFails(subir(st("cliente"), "empresas/A/fluix-sdk.js", "application/javascript"));
  await assertSucceeds(subir(st("adminA"), "empresas/A/fluix-sdk.js", "application/javascript"));
});

test("zonas públicas: lectura libre, escritura solo de la empresa", async () => {
  await assertSucceeds(subir(st("staffA"), "empresas/A/catalogo/p1.png"));
  await assertFails(subir(st("cliente"), "empresas/A/catalogo/p2.png"));
  await assertSucceeds(getBytes(ref(env.unauthenticatedContext().storage(), "empresas/A/catalogo/p1.png")));
});

test("negocio público: solo su admin", async () => {
  await assertSucceeds(subir(st("adminA"), "negocios_publicos/nA/foto.png"));
  await assertFails(subir(st("staffA"), "negocios_publicos/nA/foto.png"));
  await assertFails(subir(st("cliente"), "negocios_publicos/nA/foto.png"));
});

test("avatares: cada uno el suyo", async () => {
  await assertSucceeds(subir(st("cliente"), "avatares/cliente.jpg"));
  await assertFails(subir(st("cliente"), "avatares/staffA.jpg"));
});

test("manuscritos: se envían sin login y no se pueden listar", async () => {
  const anon = env.unauthenticatedContext().storage();
  await assertSucceeds(subir(anon, "manuscritos/nuevo.pdf", "application/pdf"));
  await assertFails(listAll(ref(anon, "manuscritos")));
  await assertFails(listAll(ref(st("cliente"), "manuscritos")));
});
