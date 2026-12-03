// Tests de reglas: rol encargado, licencia de pantallas del TPV y PIN de cobro.
//
//   npx firebase emulators:exec --only firestore --project demo-fluix \
//     "node --test --test-concurrency=1 tests/firestore_rules/encargado_tpv.test.js"
const { test, before, after, beforeEach } = require("node:test");
const fs = require("node:fs");
const path = require("node:path");
const { initializeTestEnvironment, assertSucceeds, assertFails } = require("@firebase/rules-unit-testing");
const {
  doc, getDoc, setDoc, updateDoc, collection, query, where, getDocs,
} = require("firebase/firestore");

let env;
const TPV = ["mesas", "comandas", "contadores", "cierres_caja", "aperturas_caja", "tpvs_personalizados"];
const HASH = "a".repeat(64);

before(async () => {
  env = await initializeTestEnvironment({
    projectId: "demo-fluix-encargado",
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
    await u("encA", { rol: "encargado", empresa_id: "A" });
    await u("staffA", { rol: "staff", empresa_id: "A" });
    await u("staff2A", { rol: "staff", empresa_id: "A" });
    await u("encB", { rol: "encargado", empresa_id: "B" });
    await u("staffB", { rol: "staff", empresa_id: "B" });
    for (const c of TPV) await setDoc(doc(db, `empresas/A/${c}/x`), { v: 1 });
    await setDoc(doc(db, "empresas/A/suscripcion/actual"), {
      estado: "ACTIVA", packs_activos: ["gestion"], addons_activos: ["nominas"], tpv_pantallas: 2,
    });
    await setDoc(doc(db, "empresas/B/suscripcion/actual"), { estado: "ACTIVA", packs_activos: [] });
    await setDoc(doc(db, "empresas/A/clientes/c1"), { nombre: "Ana" });
    await setDoc(doc(db, "empresas/A/fichajes/f1"), { empleado_id: "staffA", fecha: "2026-12-01" });
    await setDoc(doc(db, "empresas/A/nominas/n1"), { empleado_id: "staffA", neto: 1200 });
    await setDoc(doc(db, "empresas/A/gastos/g1"), { importe: 10 });
    await setDoc(doc(db, "empresas/A/tpv_pantallas/p1"), { uid: "encA", ultimo_latido: new Date() });
    await setDoc(doc(db, "empresas/A/pines_tpv/staffA"), { hash: HASH, nombre: "Staff" });
    await setDoc(doc(db, "vacaciones/A/solicitudes/s1"), { empleado_id: "staffA", estado: "pendiente" });
  });
});

const como = (uid, claims = {}) =>
  env.authenticatedContext(uid, { email: `${uid}@mail.com`, ...claims }).firestore();

test("el encargado usa el TPV y la caja de su empresa", async () => {
  const db = como("encA");
  for (const c of TPV) {
    await assertSucceeds(getDoc(doc(db, `empresas/A/${c}/x`)));
  }
  await assertSucceeds(setDoc(doc(db, "empresas/A/comandas/nueva"), { v: 2 }));
  await assertSucceeds(setDoc(doc(db, "empresas/A/aperturas_caja/hoy"), { fondo_inicial: 100 }));
});

test("el encargado de otra empresa no entra en el TPV ajeno", async () => {
  const db = como("encB");
  await assertFails(getDoc(doc(db, "empresas/A/mesas/x")));
  await assertFails(getDoc(doc(db, "empresas/A/clientes/c1")));
  await assertFails(getDoc(doc(db, "empresas/A/tpv_pantallas/p1")));
});

test("el encargado gestiona clientes, fichajes, vacaciones y horarios del equipo", async () => {
  const db = como("encA");
  await assertSucceeds(getDoc(doc(db, "empresas/A/clientes/c1")));
  await assertSucceeds(setDoc(doc(db, "empresas/A/clientes/c2"), { nombre: "Luis" }));
  await assertSucceeds(getDoc(doc(db, "empresas/A/fichajes/f1")));
  await assertSucceeds(updateDoc(doc(db, "empresas/A/fichajes/f1"), { salida: "18:00" }));
  await assertSucceeds(updateDoc(doc(db, "vacaciones/A/solicitudes/s1"), { estado: "aprobada" }));
  await assertSucceeds(setDoc(doc(db, "empresas/A/horarios_empleados/staffA"), { lunes: "9-17" }));
});

test("el encargado NO toca suscripción, nóminas ajenas, gastos ni configuración de cobro", async () => {
  const db = como("encA");
  await assertFails(setDoc(doc(db, "empresas/A/suscripcion/actual"), { tpv_pantallas: 9 }, { merge: true }));
  await assertFails(getDoc(doc(db, "empresas/A/nominas/n1")));
  await assertFails(getDoc(doc(db, "empresas/A/gastos/g1")));
  await assertFails(setDoc(doc(db, "empresas/A/configuracion/tpv_cobro"), { iva: 0 }));
  await assertFails(setDoc(doc(db, "empresas/A/configuracion/facturacionTpv"), { modo: "manual" }));
  // …pero sí las preferencias del TPV
  await assertSucceeds(setDoc(doc(db, "empresas/A/configuracion/tpv_zonas"), { zonas: ["Terraza"] }));
});

test("el encargado no se sube de rol ni da de alta usuarios", async () => {
  const db = como("encA");
  await assertFails(setDoc(doc(db, "usuarios/encA"), { rol: "admin" }, { merge: true }));
  await assertFails(setDoc(doc(db, "usuarios/nuevo"), { rol: "staff", empresa_id: "A", activo: true }));
  await assertFails(setDoc(doc(db, "usuarios/staffA"), { rol: "encargado" }, { merge: true }));
});

test("el admin puede nombrar encargado a un empleado", async () => {
  await assertSucceeds(setDoc(doc(como("adminA"), "usuarios/staffA"), { rol: "encargado" }, { merge: true }));
});

test("el encargado lista el equipo de su empresa, no el de otras", async () => {
  const db = como("encA");
  await assertSucceeds(getDocs(query(collection(db, "usuarios"), where("empresa_id", "==", "A"))));
  await assertFails(getDocs(query(collection(db, "usuarios"), where("empresa_id", "==", "B"))));
  await assertFails(getDocs(collection(db, "usuarios")));
});

test("el staff sigue sin TPV ni clientes", async () => {
  const db = como("staffA");
  await assertFails(getDoc(doc(db, "empresas/A/mesas/x")));
  await assertFails(getDoc(doc(db, "empresas/A/clientes/c1")));
  await assertFails(getDoc(doc(db, "empresas/A/tpv_pantallas/p1")));
});

test("un nivel_jerarquico en el token ya no da acceso a nóminas ni fichajes ajenos", async () => {
  const db = como("staff2A", { nivel_jerarquico: 1 });
  await assertFails(getDoc(doc(db, "empresas/A/nominas/n1")));
  await assertFails(getDoc(doc(db, "empresas/A/fichajes/f1")));
});

test("las pantallas del TPV solo las escribe el servidor", async () => {
  await assertSucceeds(getDoc(doc(como("encA"), "empresas/A/tpv_pantallas/p1")));
  await assertSucceeds(getDoc(doc(como("adminA"), "empresas/A/tpv_pantallas/p1")));
  await assertFails(setDoc(doc(como("adminA"), "empresas/A/tpv_pantallas/p2"), { uid: "adminA" }));
  await assertFails(setDoc(doc(como("encA"), "empresas/A/tpv_pantallas/p1"), { ultimo_latido: new Date() }));
});

test("PIN de cobro: el empleado fija el suyo pero no lo lee; el encargado lo lee", async () => {
  await assertSucceeds(setDoc(doc(como("staff2A"), "empresas/A/pines_tpv/staff2A"), { hash: HASH, nombre: "S2" }));
  await assertFails(getDoc(doc(como("staff2A"), "empresas/A/pines_tpv/staff2A")));
  await assertFails(setDoc(doc(como("staff2A"), "empresas/A/pines_tpv/staffA"), { hash: HASH, nombre: "X" }));
  await assertFails(setDoc(doc(como("staff2A"), "empresas/A/pines_tpv/staff2A"), { hash: "1234" }));
  await assertFails(setDoc(doc(como("staff2A"), "empresas/A/pines_tpv/staff2A"), { hash: HASH, pin: "1234" }));
  await assertSucceeds(getDoc(doc(como("encA"), "empresas/A/pines_tpv/staffA")));
  await assertFails(getDoc(doc(como("encB"), "empresas/A/pines_tpv/staffA")));
  await assertFails(setDoc(doc(como("staffB"), "empresas/A/pines_tpv/staffB"), { hash: HASH }));
});

test("el encargado emite facturas de venta del TPV, no otras", async () => {
  const db = como("encA");
  await assertSucceeds(setDoc(doc(db, "empresas/A/facturas/t1"), { tipo: "venta_directa", total: 10 }));
  await assertSucceeds(updateDoc(doc(db, "empresas/A/facturas/t1"), { hash_verifactu: "x" }));
  await assertFails(setDoc(doc(db, "empresas/A/facturas/f2"), { tipo: "servicio", total: 10 }));
  await assertSucceeds(setDoc(doc(db, "empresas/A/registros_verifactu/r1"), { tipo: "alta" }));
});

test("sin TPV contratado, el encargado no factura", async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), "empresas/A/suscripcion/actual"), { estado: "ACTIVA", packs_activos: [] });
  });
  await assertFails(setDoc(doc(como("encA"), "empresas/A/facturas/t9"), { tipo: "venta_directa", total: 1 }));
});
