// Tests de reglas: roles (propietario único, admin por empresa, staff) y TPV.
//
//   npx firebase emulators:exec --only firestore --project demo-fluix \
//     "node --test --test-concurrency=1 tests/firestore_rules/roles_tpv.test.js"
const { test, before, after, beforeEach } = require("node:test");
const fs = require("node:fs");
const path = require("node:path");
const { initializeTestEnvironment, assertSucceeds, assertFails } = require("@firebase/rules-unit-testing");
const { doc, getDoc, setDoc, deleteDoc } = require("firebase/firestore");

let env;
const TPV = ["mesas", "comandas", "contadores", "cierres_caja", "aperturas_caja", "tpvs_personalizados"];

before(async () => {
  env = await initializeTestEnvironment({
    projectId: "demo-fluix-roles",
    firestore: { rules: fs.readFileSync(path.join(__dirname, "..", "..", "firestore.rules"), "utf8") },
  });
});
after(async () => env && env.cleanup());

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    const u = (id, d) => setDoc(doc(db, `usuarios/${id}`), { activo: true, empresa_ids: [], ...d });
    await u("adminA", { rol: "admin", empresa_id: "A" });
    await u("staffA", { rol: "staff", empresa_id: "A" });
    // Cuenta de cliente creada antes del cambio: rol 'propietario' sin ser plataforma
    await u("antiguoA", { rol: "propietario", empresa_id: "A" });
    await u("duenyo", { rol: "propietario", empresa_id: "FLUIX", es_plataforma_admin: true });
    for (const c of TPV) await setDoc(doc(db, `empresas/A/${c}/x`), { v: 1 });
    await setDoc(doc(db, "empresas/A/members/m1"), { user_id: "staffA", rol: "staff", activo: true });
  });
});

const como = (uid, claims = {}) => env.authenticatedContext(uid, { email: `${uid}@mail.com`, ...claims }).firestore();

test("el staff NO puede leer ni escribir datos del TPV", async () => {
  const db = como("staffA");
  for (const c of TPV) {
    await assertFails(getDoc(doc(db, `empresas/A/${c}/x`)));
    await assertFails(setDoc(doc(db, `empresas/A/${c}/y`), { v: 2 }));
  }
});

test("el admin de la empresa sí usa el TPV; el de otra empresa no", async () => {
  const db = como("adminA");
  for (const c of ["mesas", "comandas", "contadores", "cierres_caja", "aperturas_caja", "tpvs_personalizados"]) {
    await assertSucceeds(getDoc(doc(db, `empresas/A/${c}/x`)));
  }
  await assertSucceeds(setDoc(doc(db, "empresas/A/mesas/y"), { v: 2 }));
  await assertFails(getDoc(doc(como("adminA"), "empresas/B/mesas/x")));
});

test("una cuenta antigua con rol propietario (no plataforma) funciona como admin", async () => {
  const db = como("antiguoA");
  await assertSucceeds(getDoc(doc(db, "empresas/A/mesas/x")));
  await assertSucceeds(deleteDoc(doc(db, "empresas/A/members/m1")));
  // …pero no tiene poderes de plataforma: no ve otras empresas
  await assertFails(getDoc(doc(db, "empresas/B/mesas/x")));
});

test("el propietario de Fluix entra en el TPV de cualquier empresa", async () => {
  const db = como("duenyo", { plataforma_admin: true });
  await assertSucceeds(getDoc(doc(db, "empresas/A/mesas/x")));
  await assertSucceeds(setDoc(doc(db, "empresas/A/comandas/z"), { v: 3 }));
});

test("el admin borra miembros de su empresa; el staff no", async () => {
  await assertFails(deleteDoc(doc(como("staffA"), "empresas/A/members/m1")));
  await assertSucceeds(deleteDoc(doc(como("adminA"), "empresas/A/members/m1")));
});

test("nadie se pone rol propietario salvo la plataforma", async () => {
  await assertFails(setDoc(doc(como("adminA"), "usuarios/nuevo"), { rol: "propietario", empresa_id: "A" }));
  await assertFails(setDoc(doc(como("adminA"), "usuarios/staffA"), { rol: "propietario", empresa_id: "A", activo: true }, { merge: true }));
  await assertFails(setDoc(doc(como("staffA"), "usuarios/staffA"), { rol: "propietario" }, { merge: true }));
});
