// Pruebas de reglas de seguridad del plan docs/PLAN_CORRECCIONES.md (fase 0 y 1).
// Uso: cd tests/firestore_rules && npm install && npm run test:seguridad
import { initializeTestEnvironment, assertSucceeds, assertFails } from '@firebase/rules-unit-testing';
import { readFileSync } from 'fs';
import { doc, setDoc, getDoc, updateDoc, deleteDoc, addDoc, collection, query, where, getDocs, serverTimestamp, Timestamp } from 'firebase/firestore';

const env = await initializeTestEnvironment({
  projectId: 'demo-fluix',
  firestore: { rules: readFileSync('../../firestore.rules', 'utf8'), host: '127.0.0.1', port: 8080 },
});

const as = (uid) => env.authenticatedContext(uid, { email: `${uid}@x.com`, email_verified: true }).firestore();
const anonimo = () => env.authenticatedContext('anon1', { firebase: { sign_in_provider: 'anonymous' } }).firestore();
const sinSesion = () => env.unauthenticatedContext().firestore();

async function sembrar() {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (c) => {
    const d = c.firestore();
    await setDoc(doc(d, 'empresas/A'), { nombre: 'A' });
    await setDoc(doc(d, 'empresas/B'), { nombre: 'B' });
    await setDoc(doc(d, 'usuarios/propA'), { empresa_id: 'A', rol: 'propietario', activo: true });
    await setDoc(doc(d, 'usuarios/admA'), { empresa_id: 'A', rol: 'admin', activo: true });
    await setDoc(doc(d, 'usuarios/stfA'), {
      empresa_id: 'A', rol: 'staff', activo: true, nombre: 'Ana', dni: '1X', iban: 'ES00',
      datos_nomina: { salario_bruto_anual: 20000 },
    });
    await setDoc(doc(d, 'usuarios/stfB'), { empresa_id: 'B', rol: 'staff', activo: true });
    await setDoc(doc(d, 'usuarios/admMulti'), { empresa_id: 'A', empresa_ids: ['C'], rol: 'admin', activo: true });
    await setDoc(doc(d, 'usuarios/cli1'), { empresa_id: '', rol: 'clienteFinal', activo: true, monedas: 100 });
    await setDoc(doc(d, 'empresas/A/integraciones/stripe'), { secret_key: 'sk_real' });
    await setDoc(doc(d, 'empresas/A/configuracion/certificado_verifactu'), { p12Base64: 'x', password: 'p' });
    await setDoc(doc(d, 'empresas/A/configuracion/vacaciones'), { minimo_cobertura_porcentaje: 50 });
  });
}

let ok = 0, bad = 0;
const t = async (nombre, p) => {
  try { await p; ok++; console.log('OK  ', nombre); }
  catch (e) { bad++; console.log('FAIL', nombre, '-', String(e.message).slice(0, 600)); }
};

await sembrar();

// ── T01 · integraciones/stripe ──────────────────────────────────────────────
await t('T01 sin sesión NO escribe integraciones/stripe',
  assertFails(setDoc(doc(sinSesion(), 'empresas/A/integraciones/stripe'), { secret_key: 'sk_atacante' })));
await t('T01 admin SÍ escribe integraciones/stripe',
  assertSucceeds(setDoc(doc(as('admA'), 'empresas/A/integraciones/stripe'), { connected: true }, { merge: true })));

// ── T04 · auto-edición de usuarios ──────────────────────────────────────────
for (const [campo, valor] of [
  ['empresa_ids', ['B']], ['nivel_jerarquico', 1], ['datos_nomina', { salario_bruto_anual: 99999 }],
  ['activo', false], ['modulos_permitidos', ['nominas']], ['monedas', 999999],
  ['acceso_bloqueado', false], ['departamento_id', 'x'],
]) {
  await t(`T04 empleado NO cambia su ${campo}`,
    assertFails(updateDoc(doc(as('stfA'), 'usuarios/stfA'), { [campo]: valor })));
}
await t('T04 empleado SÍ cambia su teléfono',
  assertSucceeds(updateDoc(doc(as('stfA'), 'usuarios/stfA'), { telefono: '600000000' })));
await t('T04 admin NO degrada al propietario',
  assertFails(updateDoc(doc(as('admA'), 'usuarios/propA'), { rol: 'admin' })));
await t('T04 admin NO borra al propietario',
  assertFails(deleteDoc(doc(as('admA'), 'usuarios/propA'))));
await t('T04 admin SÍ edita a un empleado',
  assertSucceeds(updateDoc(doc(as('admA'), 'usuarios/stfA'), { puesto: 'Camarera' })));
await t('T04 cliente SÍ gasta monedas (baja el saldo)',
  assertSucceeds(updateDoc(doc(as('cli1'), 'usuarios/cli1'), { monedas: 40 })));
await t('T04 cliente NO sube sus monedas',
  assertFails(updateDoc(doc(as('cli1'), 'usuarios/cli1'), { monedas: 5000 })));
await t('T04 admin multisede SÍ da acceso a su sede C',
  assertSucceeds(updateDoc(doc(as('admMulti'), 'usuarios/stfA'), { empresa_ids: ['C'] })));
await t('T04 admin SÍ asigna nivel jerárquico a un empleado',
  assertSucceeds(updateDoc(doc(as('admA'), 'usuarios/stfA'), { nivel_jerarquico: 2 })));
await t('T04 admin NO añade empresas ajenas a empresa_ids',
  assertFails(updateDoc(doc(as('admA'), 'usuarios/stfA'), { empresa_ids: ['B'] })));

// ── T05 · configuracion sensible ────────────────────────────────────────────
await t('T05 staff NO lee certificado_verifactu',
  assertFails(getDoc(doc(as('stfA'), 'empresas/A/configuracion/certificado_verifactu'))));
await t('T05 admin SÍ lee certificado_verifactu',
  assertSucceeds(getDoc(doc(as('admA'), 'empresas/A/configuracion/certificado_verifactu'))));
await t('T05 staff SÍ lee configuracion/vacaciones',
  assertSucceeds(getDoc(doc(as('stfA'), 'empresas/A/configuracion/vacaciones'))));

// ── T09 · fichajes con hora del servidor ────────────────────────────────────
const jornada = (extra = {}) => ({
  empleado_id: 'stfA', empleado_nombre: 'Ana', fecha: '2026-12-01',
  entrada: serverTimestamp(), salida: null, pausas: [], es_correccion: false, ...extra,
});
const hace = (min) => Timestamp.fromMillis(Date.now() - min * 60000);
await t('T09 empleado SÍ ficha entrada con hora del servidor',
  assertSucceeds(setDoc(doc(as('stfA'), 'empresas/A/fichajes/f1'), jornada())));
await t('T09 empleado NO ficha entrada con hora inventada',
  assertFails(setDoc(doc(as('stfA'), 'empresas/A/fichajes/f2'), jornada({ entrada: hace(180) }))));
await t('T09 empleado SÍ inicia pausa ahora',
  assertSucceeds(updateDoc(doc(as('stfA'), 'empresas/A/fichajes/f1'), { pausas: [{ inicio: Timestamp.now(), fin: null }] })));
await t('T09 empleado NO mete una pausa de hace 3 h',
  assertFails(updateDoc(doc(as('stfA'), 'empresas/A/fichajes/f1'), { pausas: [{ inicio: hace(180), fin: null }, { inicio: Timestamp.now(), fin: null }] })));
{
  let f;
  await env.withSecurityRulesDisabled(async (c) => { f = (await getDoc(doc(c.firestore(), 'empresas/A/fichajes/f1'))).data(); });
  await t('T09 empleado SÍ cierra la pausa ahora',
    assertSucceeds(updateDoc(doc(as('stfA'), 'empresas/A/fichajes/f1'), { pausas: [{ inicio: f.pausas[0].inicio, fin: Timestamp.now() }] })));
}
await t('T09 empleado NO ficha salida con hora inventada',
  assertFails(updateDoc(doc(as('stfA'), 'empresas/A/fichajes/f1'), { salida: hace(-120) })));
await t('T09 empleado SÍ ficha salida con hora del servidor',
  assertSucceeds(updateDoc(doc(as('stfA'), 'empresas/A/fichajes/f1'), { salida: serverTimestamp() })));
await t('T09 empleado NO reabre la jornada cerrada',
  assertFails(updateDoc(doc(as('stfA'), 'empresas/A/fichajes/f1'), { salida: null })));
await t('T09 admin NO reescribe la entrada de un original',
  assertFails(updateDoc(doc(as('admA'), 'empresas/A/fichajes/f1'), { entrada: hace(60) })));
await t('T09 admin SÍ crea una corrección con otras horas',
  assertSucceeds(setDoc(doc(as('admA'), 'empresas/A/fichajes/c1'), jornada({ entrada: hace(600), salida: hace(120), es_correccion: true, correccion_de: 'f1' }))));
await t('T09 admin SÍ deja constancia en audit_log',
  assertSucceeds(addDoc(collection(as('admA'), 'empresas/A/fichajes/f1/audit_log'), { tipo: 'correccion', corregido_por_uid: 'admA', timestamp: serverTimestamp() })));
await t('T09 staff NO escribe audit_log',
  assertFails(addDoc(collection(as('stfA'), 'empresas/A/fichajes/f1/audit_log'), { corregido_por_uid: 'stfA', timestamp: serverTimestamp() })));

// ── T11 · solicitudes de vacaciones ─────────────────────────────────────────
const sol = (estado) => ({ empleado_id: 'stfA', estado, tipo: 'vacaciones' });
await t('T11 empleado SÍ crea solicitud pendiente',
  assertSucceeds(setDoc(doc(as('stfA'), 'vacaciones/A/solicitudes/s1'), sol('solicitado'))));
await t('T11 empleado NO crea solicitud ya aprobada',
  assertFails(setDoc(doc(as('stfA'), 'vacaciones/A/solicitudes/s2'), sol('aprobado'))));
await t('T11 empleado SÍ retira su solicitud pendiente',
  assertSucceeds(deleteDoc(doc(as('stfA'), 'vacaciones/A/solicitudes/s1'))));

console.log(`\n${ok} OK · ${bad} FAIL`);
await env.cleanup();
process.exit(bad ? 1 : 0);
