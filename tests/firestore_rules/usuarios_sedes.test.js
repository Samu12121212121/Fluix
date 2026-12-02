// Tests de reglas: quién puede cambiar empresa_ids (sedes) y a quién.
//
//   npx firebase emulators:exec --only firestore --project demo-fluix \
//     "node --test --test-concurrency=1 tests/firestore_rules/usuarios_sedes.test.js"
const { test, before, after, beforeEach } = require("node:test");
const fs = require("node:fs");
const path = require("node:path");
const { initializeTestEnvironment, assertSucceeds, assertFails } = require("@firebase/rules-unit-testing");
const { doc, setDoc, updateDoc, deleteDoc } = require("firebase/firestore");

let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: "demo-fluix-sedes",
    firestore: { rules: fs.readFileSync(path.join(__dirname, "..", "..", "firestore.rules"), "utf8") },
  });
});
after(async () => env && env.cleanup());

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    const u = (id, d) => setDoc(doc(db, `usuarios/${id}`), { activo: true, ...d });
    // Admin de la sede principal A con acceso también a la sede B
    await u("adminA", { rol: "admin", empresa_id: "A", empresa_ids: ["A", "B"] });
    // Admin de A sin más sedes
    await u("adminSolo", { rol: "admin", empresa_id: "A", empresa_ids: [] });
    await u("staffA", { rol: "staff", empresa_id: "A", empresa_ids: [] });
    // Empleado de A que además tiene acceso a una empresa que adminA no controla
    await u("mixto", { rol: "staff", empresa_id: "A", empresa_ids: ["A", "Z"] });
    await u("duenyoA", { rol: "propietario", empresa_id: "A", empresa_ids: [] });
    await u("platA", { rol: "admin", empresa_id: "A", es_plataforma_admin: true });
    await u("adminOtra", { rol: "admin", empresa_id: "OTRA", empresa_ids: [] });
    await u("plat", { rol: "admin", empresa_id: "", es_plataforma_admin: true });
    await u("cliente", { rol: "clienteFinal", empresa_id: "", empresa_ids: [] });
  });
});

const como = (uid) => env.authenticatedContext(uid, { email: `${uid}@mail.com` }).firestore();
const plataforma = () => env.authenticatedContext("plat", { email: "plat@mail.com", plataforma_admin: true }).firestore();

test("un usuario NO puede darse sedes a sí mismo (ni con el campo antiguo empresas_acceso)", async () => {
  await assertFails(updateDoc(doc(como("cliente"), "usuarios/cliente"), { empresa_ids: ["A"] }));
  await assertFails(updateDoc(doc(como("cliente"), "usuarios/cliente"), { empresas_acceso: ["A"] }));
  await assertFails(updateDoc(doc(como("staffA"), "usuarios/staffA"), { empresa_ids: ["A", "OTRA"] }));
  // Ni siquiera un admin a sí mismo
  await assertFails(updateDoc(doc(como("adminSolo"), "usuarios/adminSolo"), { empresa_ids: ["A", "OTRA"] }));
  await assertSucceeds(updateDoc(doc(como("cliente"), "usuarios/cliente"), { nombre: "Ana" }));
});

test("el admin da acceso a sus sedes; a una empresa a la que no tiene acceso, no", async () => {
  const db = como("adminA");
  await assertSucceeds(updateDoc(doc(db, "usuarios/staffA"), { empresa_ids: ["A", "B"] }));
  await assertFails(updateDoc(doc(db, "usuarios/staffA"), { empresa_ids: ["A", "OTRA"] }));
  // adminSolo solo tiene A: no puede añadir C
  await assertFails(updateDoc(doc(como("adminSolo"), "usuarios/staffA"), { empresa_ids: ["A", "B", "C"] }));
});

test("el admin no puede quitar a un empleado sedes que él no controla; las suyas sí", async () => {
  const db = como("adminA");
  await assertFails(updateDoc(doc(db, "usuarios/mixto"), { empresa_ids: ["A"] }));        // quita Z
  await assertSucceeds(updateDoc(doc(db, "usuarios/mixto"), { empresa_ids: ["Z"] }));      // quita A
  await assertSucceeds(updateDoc(doc(db, "usuarios/mixto"), { nombre: "Mixto" }));         // sin tocar sedes
});

test("el admin no puede tocar al propietario ni a un admin de plataforma", async () => {
  const db = como("adminA");
  await assertFails(updateDoc(doc(db, "usuarios/duenyoA"), { rol: "staff" }));
  await assertFails(updateDoc(doc(db, "usuarios/duenyoA"), { empresa_ids: ["A", "B"] }));
  await assertFails(deleteDoc(doc(db, "usuarios/duenyoA")));
  await assertFails(updateDoc(doc(db, "usuarios/platA"), { empresa_ids: ["A"] }));
  await assertFails(deleteDoc(doc(db, "usuarios/platA")));
});

test("el admin de otra empresa y el staff no cambian sedes de nadie", async () => {
  await assertFails(updateDoc(doc(como("adminOtra"), "usuarios/staffA"), { empresa_ids: ["OTRA"] }));
  await assertFails(updateDoc(doc(como("staffA"), "usuarios/mixto"), { empresa_ids: ["A"] }));
});

test("alta de empleado: el admin solo con sus sedes y sin empresas_acceso", async () => {
  const db = como("adminA");
  await assertSucceeds(setDoc(doc(db, "usuarios/nuevo1"), { rol: "staff", empresa_id: "A", empresa_ids: ["A", "B"] }));
  await assertFails(setDoc(doc(db, "usuarios/nuevo2"), { rol: "staff", empresa_id: "A", empresa_ids: ["OTRA"] }));
  await assertFails(setDoc(doc(db, "usuarios/nuevo3"), { rol: "staff", empresa_id: "A", empresas_acceso: ["OTRA"] }));
  await assertFails(setDoc(doc(db, "usuarios/nuevo4"), { rol: "propietario", empresa_id: "A" }));
});

test("la plataforma puede asignar cualquier sede", async () => {
  await assertSucceeds(updateDoc(doc(plataforma(), "usuarios/staffA"), { empresa_ids: ["A", "OTRA", "Z"] }));
  await assertSucceeds(updateDoc(doc(plataforma(), "usuarios/duenyoA"), { empresa_ids: ["A", "B"] }));
});
