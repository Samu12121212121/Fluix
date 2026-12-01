// Tests de las reglas de Firestore (seguridad paso 1).
//
// Requiere el emulador de Firestore:
//   npm i -D firebase-tools @firebase/rules-unit-testing firebase
//   npx firebase emulators:exec --only firestore,storage --project demo-fluix \
//     "node --test --test-concurrency=1 tests/firestore_rules/"
const { test, before, after, beforeEach } = require("node:test");
const fs = require("node:fs");
const path = require("node:path");
const {
  initializeTestEnvironment, assertSucceeds, assertFails,
} = require("@firebase/rules-unit-testing");
const {
  doc, setDoc, getDoc, updateDoc, getDocs, collection, query, where, writeBatch,
  Timestamp, serverTimestamp,
} = require("firebase/firestore");

let env;
const DIA = 24 * 3600 * 1000;
const futuro = (ms) => Timestamp.fromMillis(Date.now() + ms);

before(async () => {
  env = await initializeTestEnvironment({
    projectId: "demo-fluix",
    firestore: { rules: fs.readFileSync(path.join(__dirname, "..", "..", "firestore.rules"), "utf8") },
  });
});
after(async () => env && env.cleanup());

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, "empresas/victima"), { nombre: "Víctima", correo: "info@victima.es" });
    await setDoc(doc(db, "usuarios/adminV"), { rol: "admin", empresa_id: "victima", activo: true });
    await setDoc(doc(db, "empresas/otra"), { nombre: "Otra" });
    await setDoc(doc(db, "invitaciones/tok123"), {
      token: "tok123", email: "nuevo@empleado.es", rol: "staff", empresa_id: "victima",
      creado_por: "adminV", expira: futuro(DIA), usado: false,
    });
    await setDoc(doc(db, "invitaciones/tokUsado"), {
      token: "tokUsado", email: "nuevo@empleado.es", rol: "staff", empresa_id: "victima",
      creado_por: "adminV", expira: futuro(DIA), usado: true,
    });
  });
});

const usuario = (uid, email = `${uid}@mail.com`, extra = {}) =>
  env.authenticatedContext(uid, { email, email_verified: false, ...extra }).firestore();

// ── A-1: auto-asignarse a una empresa ─────────────────────────────────────────

test("cliente B2C se registra sin empresa", async () => {
  await assertSucceeds(setDoc(doc(usuario("c1"), "usuarios/c1"),
    { rol: "clienteFinal", empresa_id: "", nombre: "Ana", correo: "c1@mail.com" }));
});

test("NO puede crearse como staff de otra empresa", async () => {
  await assertFails(setDoc(doc(usuario("malo"), "usuarios/malo"),
    { rol: "staff", empresa_id: "victima", modulos_permitidos: ["clientes"] }));
});

test("NO puede crearse como cliente con empresa_ids ajenos", async () => {
  await assertFails(setDoc(doc(usuario("malo"), "usuarios/malo"),
    { rol: "clienteFinal", empresa_id: "", empresa_ids: ["victima"] }));
});

test("NO puede añadirse sedes ni módulos a sí mismo; sí cambiar su nombre", async () => {
  await env.withSecurityRulesDisabled((ctx) =>
    setDoc(doc(ctx.firestore(), "usuarios/c1"), { rol: "clienteFinal", empresa_id: "" }));
  const db = usuario("c1");
  await assertFails(updateDoc(doc(db, "usuarios/c1"), { empresa_ids: ["victima"] }));
  await assertFails(updateDoc(doc(db, "usuarios/c1"), { modulos_permitidos: ["clientes"] }));
  await assertSucceeds(updateDoc(doc(db, "usuarios/c1"), { nombre: "Ana B.", token_dispositivo: "t" }));
});

// ── Invitaciones ──────────────────────────────────────────────────────────────

test("alta por invitación válida (mismo email) funciona", async () => {
  const db = usuario("emp1", "nuevo@empleado.es");
  const b = writeBatch(db);
  b.set(doc(db, "usuarios/emp1"), {
    nombre: "Empleado", correo: "nuevo@empleado.es", empresa_id: "victima", rol: "staff",
    activo: true, invitacion_token: "tok123", invitado_por: "adminV",
  });
  b.update(doc(db, "invitaciones/tok123"), { usado: true, usado_por: "emp1", fecha_uso: serverTimestamp() });
  await assertSucceeds(b.commit());
});

test("alta por invitación con OTRO email o ya usada falla", async () => {
  await assertFails(setDoc(doc(usuario("x", "otro@mail.com"), "usuarios/x"), {
    empresa_id: "victima", rol: "staff", invitacion_token: "tok123" }));
  await assertFails(setDoc(doc(usuario("y", "nuevo@empleado.es"), "usuarios/y"), {
    empresa_id: "victima", rol: "staff", invitacion_token: "tokUsado" }));
  await assertFails(setDoc(doc(usuario("z", "nuevo@empleado.es"), "usuarios/z"), {
    empresa_id: "victima", rol: "admin", invitacion_token: "tok123" }));
});

test("invitaciones: nadie ajeno puede listarlas ni alargarlas; el admin sí las lista", async () => {
  await env.withSecurityRulesDisabled((ctx) =>
    setDoc(doc(ctx.firestore(), "usuarios/c1"), { rol: "clienteFinal", empresa_id: "" }));
  const ajeno = usuario("c1");
  await assertFails(getDocs(collection(ajeno, "invitaciones")));
  await assertSucceeds(getDoc(doc(ajeno, "invitaciones/tok123")));
  await assertFails(updateDoc(doc(ajeno, "invitaciones/tok123"), { expira: futuro(365 * DIA) }));
  const admin = usuario("adminV");
  await assertSucceeds(getDocs(query(collection(admin, "invitaciones"), where("empresa_id", "==", "victima"))));
  await assertSucceeds(updateDoc(doc(admin, "invitaciones/tok123"), { expira: Timestamp.now() }));
});

// ── Registro de empresa y suscripción (A-2) ───────────────────────────────────

test("registro de empresa + admin + prueba de 30 días funciona (aunque el correo de empresa sea otro)", async () => {
  const db = usuario("duenyo", "personal@mail.com");
  await assertSucceeds(setDoc(doc(db, "empresas/nueva"), {
    nombre: "Nueva", correo: "info@nueva.es", propietario_id: "duenyo" }));
  await assertSucceeds(setDoc(doc(db, "usuarios/duenyo"), { rol: "admin", empresa_id: "nueva", activo: true }));
  await assertSucceeds(setDoc(doc(db, "empresas/nueva/suscripcion/actual"), {
    estado: "ACTIVA", plan: "basico", fecha_inicio: Timestamp.now(), fecha_fin: futuro(30 * DIA),
    aviso_enviado: false, ultimo_aviso: null }));
  // Onboarding reescribe la prueba
  await assertSucceeds(setDoc(doc(db, "empresas/nueva/suscripcion/actual"), {
    estado: "ACTIVA", plan: "prueba", fecha_inicio: serverTimestamp(), fecha_fin: futuro(30 * DIA),
    aviso_enviado: false }));
  // …pero no puede darse packs ni alargar la prueba
  await assertFails(updateDoc(doc(db, "empresas/nueva/suscripcion/actual"), { packs_activos: ["gestion"] }));
  await assertFails(updateDoc(doc(db, "empresas/nueva/suscripcion/actual"), { fecha_fin: futuro(400 * DIA) }));
});

test("NO puede crear la suscripción con packs ni crear empresas a nombre de otro", async () => {
  const db = usuario("duenyo", "personal@mail.com");
  await assertFails(setDoc(doc(db, "empresas/ajena"), { nombre: "X", propietario_id: "otro" }));
  await setDoc(doc(db, "empresas/nueva"), { nombre: "Nueva", propietario_id: "duenyo" });
  await setDoc(doc(db, "usuarios/duenyo"), { rol: "admin", empresa_id: "nueva" });
  await assertFails(setDoc(doc(db, "empresas/nueva/suscripcion/actual"), {
    estado: "ACTIVA", plan: "enterprise", packs_activos: ["gestion", "fiscal"],
    fecha_inicio: Timestamp.now(), fecha_fin: futuro(3650 * DIA) }));
});

test("NO puede hacerse admin de una empresa existente con un email sin verificar", async () => {
  await assertFails(setDoc(doc(usuario("malo", "info@victima.es"), "usuarios/malo"),
    { rol: "admin", empresa_id: "victima" }));
  await assertSucceeds(setDoc(doc(usuario("real", "info@victima.es", { email_verified: true }), "usuarios/real"),
    { rol: "admin", empresa_id: "victima" }));
});

test("un admin no puede dar acceso a sedes que no son suyas", async () => {
  await env.withSecurityRulesDisabled((ctx) =>
    setDoc(doc(ctx.firestore(), "usuarios/empV"), { rol: "staff", empresa_id: "victima" }));
  const admin = usuario("adminV");
  await assertFails(updateDoc(doc(admin, "usuarios/empV"), { empresa_ids: ["otra"] }));
  await assertSucceeds(updateDoc(doc(admin, "usuarios/empV"), { modulos_permitidos: ["reservas"] }));
});

// ── Reservas (R-3) ────────────────────────────────────────────────────────────

test("Explorar: reserva propia pendiente sí; a nombre de otro o confirmada saltándose la config, no", async () => {
  const db = usuario("cli", "cli@mail.com");
  const base = { cliente_uid: "cli", nombre_cliente: "Cli", fecha_hora: futuro(DIA), origen: "fluix_b2c" };
  await assertSucceeds(setDoc(doc(db, "empresas/victima/reservas/r1"), { ...base, estado: "pendiente" }));
  await assertFails(setDoc(doc(db, "empresas/victima/reservas/r2"), { ...base, cliente_uid: "otro", estado: "pendiente" }));
  // Sin config → confirmación automática permitida
  await assertSucceeds(setDoc(doc(db, "empresas/victima/reservas/r3"), { ...base, estado: "confirmada" }));
  await env.withSecurityRulesDisabled((ctx) => setDoc(
    doc(ctx.firestore(), "empresas/victima/config_reservas/config"), { requiere_confirmacion: true }));
  await assertFails(setDoc(doc(db, "empresas/victima/reservas/r4"), { ...base, estado: "CONFIRMADA" }));
});

test("formulario web sin login sigue pudiendo crear reservas pendientes", async () => {
  const anon = env.unauthenticatedContext().firestore();
  await assertSucceeds(setDoc(doc(anon, "empresas/victima/reservas/w1"), {
    nombre_cliente: "Web", telefono_cliente: "600111222", estado: "PENDIENTE", origen: "web",
    fecha_hora: futuro(DIA) }));
  await assertFails(setDoc(doc(anon, "empresas/victima/reservas/w2"), {
    nombre_cliente: "Web", telefono_cliente: "600111222", estado: "CONFIRMADA", origen: "web" }));
});

// ── Datos personales del equipo ───────────────────────────────────────────────

test("un cliente B2C NO lee usuarios del equipo (nóminas); sí el perfil público", async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, "usuarios/staffV"), { rol: "staff", empresa_id: "victima", activo: true,
      datos_nomina: { iban: "ES00 0000", salario_bruto_mensual: 1800 } });
    await setDoc(doc(db, "usuarios/c1"), { rol: "clienteFinal", empresa_id: "" });
    await setDoc(doc(db, "empresas/victima/empleados/e1"), { nombre: "Pepa", dni: "123X" });
    await setDoc(doc(db, "empresas/victima/profesionales_publicos/staffV"),
      { nombre: "Sara", origen: "usuarios", activo: true });
  });
  const cli = usuario("c1");
  await assertFails(getDoc(doc(cli, "usuarios/staffV")));
  await assertFails(getDocs(query(collection(cli, "usuarios"), where("activo", "==", true))));
  await assertFails(getDoc(doc(cli, "empresas/victima/empleados/e1")));
  await assertSucceeds(getDocs(query(collection(cli, "empresas/victima/profesionales_publicos"),
    where("origen", "==", "usuarios"), where("activo", "==", true))));
  await assertFails(setDoc(doc(cli, "empresas/victima/profesionales_publicos/x"), { nombre: "x" }));
  // Un compañero de la empresa sí puede leerlo
  await assertSucceeds(getDoc(doc(usuario("adminV"), "usuarios/staffV")));
});

// ── Configuración sensible y Stripe ───────────────────────────────────────────

test("certificado y WhatsApp: el staff no los lee; nadie guarda secretos en claro", async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, "usuarios/staffV"), { rol: "staff", empresa_id: "victima" });
    await setDoc(doc(db, "empresas/victima/configuracion/certificado_verifactu"), { nombre_archivo: "a.p12" });
    await setDoc(doc(db, "empresas/victima/configuracion/whatsapp_bot"), { phone_number_id: "1" });
    await setDoc(doc(db, "empresas/victima/configuracion/general"), { x: 1 });
  });
  const staff = usuario("staffV");
  await assertFails(getDoc(doc(staff, "empresas/victima/configuracion/certificado_verifactu")));
  await assertFails(getDoc(doc(staff, "empresas/victima/configuracion/whatsapp_bot")));
  await assertSucceeds(getDoc(doc(staff, "empresas/victima/configuracion/general")));
  const admin = usuario("adminV");
  await assertSucceeds(getDoc(doc(admin, "empresas/victima/configuracion/certificado_verifactu")));
  await assertFails(setDoc(doc(admin, "empresas/victima/configuracion/certificado_verifactu"),
    { p12Base64: "AAA", password: "x" }));
  await assertFails(updateDoc(doc(admin, "empresas/victima/configuracion/whatsapp_bot"), { access_token: "EAAB" }));
  await assertSucceeds(updateDoc(doc(admin, "empresas/victima/configuracion/whatsapp_bot"), { instrucciones_bot: "hola" }));
});

test("nadie sin sesión puede cambiar la cuenta de Stripe de un negocio", async () => {
  const anon = env.unauthenticatedContext().firestore();
  await assertFails(setDoc(doc(anon, "empresas/victima/integraciones/stripe"), { stripe_account_id: "acct_atacante" }));
});

// ── Explorar: el cliente cancela su reserva ──────────────────────────────────

test("el cliente cancela su reserva activa; no la de otro ni una ya cancelada", async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, "empresas/victima/reservas/mia"), { cliente_uid: "cli", estado: "confirmada" });
    await setDoc(doc(db, "empresas/victima/reservas/ajena"), { cliente_uid: "otro", estado: "confirmada" });
    await setDoc(doc(db, "empresas/victima/reservas/vieja"), { cliente_uid: "cli", estado: "CANCELADA" });
  });
  const cli = usuario("cli", "cli@mail.com");
  const cancelar = { estado: "cancelada", cancelada_por: "cliente", motivo_cancelacion: "No puedo ir",
    fecha_cancelacion: serverTimestamp() };
  await assertSucceeds(updateDoc(doc(cli, "empresas/victima/reservas/mia"), cancelar));
  await assertFails(updateDoc(doc(cli, "empresas/victima/reservas/ajena"), cancelar));
  await assertFails(updateDoc(doc(cli, "empresas/victima/reservas/vieja"), cancelar));
  // No puede «confirmarse» ni tocar otros campos
  await env.withSecurityRulesDisabled((ctx) =>
    setDoc(doc(ctx.firestore(), "empresas/victima/reservas/mia2"), { cliente_uid: "cli", estado: "pendiente" }));
  await assertFails(updateDoc(doc(cli, "empresas/victima/reservas/mia2"), { estado: "confirmada" }));
  await assertFails(updateDoc(doc(cli, "empresas/victima/reservas/mia2"), { ...cancelar, fecha_hora: Timestamp.now() }));
});

// ── Clientes: datos personales solo para admin/propietario ────────────────────

test("staff NO lee clientes aunque tenga el módulo; el admin sí", async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, "usuarios/staff1"), {
      rol: "staff", empresa_id: "victima", activo: true, modulos_permitidos: ["clientes", "reservas"] });
    await setDoc(doc(db, "empresas/victima/clientes/c1"), { nombre: "Cliente", telefono: "600000000", dni: "1X" });
  });
  const staff = usuario("staff1");
  await assertFails(getDoc(doc(staff, "empresas/victima/clientes/c1")));
  await assertFails(getDocs(collection(staff, "empresas/victima/clientes")));
  await assertSucceeds(getDoc(doc(usuario("adminV"), "empresas/victima/clientes/c1")));
});
