// Pruebas de las reglas de Firestore (pagos, suscripción y bloqueo por falta de pago).
// Uso: cd tests/firestore_rules && npm install && npm test
import { initializeTestEnvironment, assertSucceeds, assertFails } from '@firebase/rules-unit-testing';
import { readFileSync } from 'fs';
import { doc, setDoc, getDoc, updateDoc, Timestamp } from 'firebase/firestore';

const env = await initializeTestEnvironment({
  projectId: 'demo-fluix',
  firestore: { rules: readFileSync('../../firestore.rules', 'utf8'), host: '127.0.0.1', port: 8080 },
});

const dias = (n) => Timestamp.fromDate(new Date(Date.now() + n * 86400000));
const as = (uid) => env.authenticatedContext(uid, { email: `${uid}@x.com`, email_verified: true }).firestore();

// Empresas: una por situación de pago.
const EMPRESAS = {
  pagada:   { estado: 'ACTIVA',     fecha_fin: dias(30) },
  gracia:   { estado: 'ACTIVA',     fecha_fin: dias(-3) },
  vencida:  { estado: 'ACTIVA',     fecha_fin: dias(-10) },
  pendiente:{ estado: 'PENDIENTE',  fecha_fin: null },
  suspendida:{ estado: 'SUSPENDIDA', fecha_fin: dias(30) },
  demo:     { estado: 'PENDIENTE',  fecha_fin: null, es_demo: true },
  sinsusc:  null,
};

async function sembrar(bloqueo) {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (c) => {
    const d = c.firestore();
    await setDoc(doc(d, 'usuarios/plat'), { es_plataforma_admin: true, empresa_id: '', rol: 'propietario' });
    if (bloqueo !== undefined) await setDoc(doc(d, 'plataforma_config/bloqueo'), { activo: bloqueo });
    for (const [id, susc] of Object.entries(EMPRESAS)) {
      await setDoc(doc(d, `empresas/${id}`), { nombre: id });
      if (susc) await setDoc(doc(d, `empresas/${id}/suscripcion/actual`), susc);
      await setDoc(doc(d, `usuarios/adm_${id}`), { empresa_id: id, rol: 'admin' });
      await setDoc(doc(d, `usuarios/stf_${id}`), { empresa_id: id, rol: 'staff' });
    }
  });
}

let ok = 0, bad = 0;
const t = async (nombre, p) => {
  try { await p; ok++; console.log('OK  ', nombre); }
  catch (e) { bad++; console.log('FAIL', nombre, '-', e.message.split('\n')[0].slice(0, 90)); }
};
const datos = (uid, id) => doc(as(uid), `empresas/${id}/cache/hoy`);

// ── Bloqueo APAGADO (sin documento): todo como antes ─────────────────────────
await sembrar(undefined);
await t('apagado: empresa PENDIENTE escribe datos', assertSucceeds(setDoc(datos('adm_pendiente', 'pendiente'), { n: 1 })));
await t('apagado: empresa sin suscripción escribe datos', assertSucceeds(setDoc(datos('adm_sinsusc', 'sinsusc'), { n: 1 })));

await sembrar(false);
await t('activo:false: empresa vencida escribe datos', assertSucceeds(setDoc(datos('adm_vencida', 'vencida'), { n: 1 })));

// ── Bloqueo ENCENDIDO ────────────────────────────────────────────────────────
await sembrar(true);
await t('pagada: admin escribe', assertSucceeds(setDoc(datos('adm_pagada', 'pagada'), { n: 1 })));
await t('pagada: staff lee', assertSucceeds(getDoc(datos('stf_pagada', 'pagada'))));
await t('gracia (venció hace 3 días): admin escribe', assertSucceeds(setDoc(datos('adm_gracia', 'gracia'), { n: 1 })));
await t('vencida (hace 10 días): admin NO escribe', assertFails(setDoc(datos('adm_vencida', 'vencida'), { n: 1 })));
await t('vencida: staff NO lee', assertFails(getDoc(datos('stf_vencida', 'vencida'))));
await t('PENDIENTE sin pago: admin NO escribe', assertFails(setDoc(datos('adm_pendiente', 'pendiente'), { n: 1 })));
await t('SUSPENDIDA: admin NO escribe', assertFails(setDoc(datos('adm_suspendida', 'suspendida'), { n: 1 })));
await t('sin suscripción: admin NO escribe', assertFails(setDoc(datos('adm_sinsusc', 'sinsusc'), { n: 1 })));
await t('es_demo: admin escribe sin pagar', assertSucceeds(setDoc(datos('adm_demo', 'demo'), { n: 1 })));
await t('plataforma escribe en empresa vencida', assertSucceeds(setDoc(datos('plat', 'vencida'), { n: 2 })));
await t('inline (blog): admin vencida NO escribe', assertFails(setDoc(doc(as('adm_vencida'), 'empresas/vencida/blog/p1'), { t: 1 })));
await t('inline (blog): admin pagada escribe', assertSucceeds(setDoc(doc(as('adm_pagada'), 'empresas/pagada/blog/p1'), { t: 1 })));
await t('otra empresa sigue sin acceso', assertFails(getDoc(datos('adm_pagada', 'vencida'))));

// Lo que una empresa sin pago SÍ debe poder leer (pantalla «suscripción vencida»)
await t('vencida: lee su documento de empresa', assertSucceeds(getDoc(doc(as('adm_vencida'), 'empresas/vencida'))));
await t('vencida: lee su suscripción', assertSucceeds(getDoc(doc(as('stf_vencida'), 'empresas/vencida/suscripcion/actual'))));
await t('PENDIENTE: lee su suscripción', assertSucceeds(getDoc(doc(as('adm_pendiente'), 'empresas/pendiente/suscripcion/actual'))));
await t('vencida: admin lee sus pagos', assertSucceeds(getDoc(doc(as('adm_vencida'), 'empresas/vencida/pagos/p1'))));
await t('vencida: staff NO lee pagos', assertFails(getDoc(doc(as('stf_vencida'), 'empresas/vencida/pagos/p1'))));
await t('vencida: admin NO edita su suscripción', assertFails(updateDoc(doc(as('adm_vencida'), 'empresas/vencida/suscripcion/actual'), { estado: 'ACTIVA' })));
await t('plataforma registra pago y activa', assertSucceeds(setDoc(doc(as('plat'), 'empresas/vencida/pagos/p9'), { importe: 100 })));
await t('plataforma cambia suscripción', assertSucceeds(updateDoc(doc(as('plat'), 'empresas/vencida/suscripcion/actual'), { estado: 'ACTIVA', fecha_fin: dias(30) })));
await t('tras el pago: admin vuelve a escribir', assertSucceeds(setDoc(datos('adm_vencida', 'vencida'), { n: 3 })));

// Interruptor
await t('interruptor: cualquier usuario lo lee (la app)', assertSucceeds(getDoc(doc(as('adm_vencida'), 'plataforma_config/bloqueo'))));
await t('interruptor: otro documento de config NO', assertFails(getDoc(doc(as('adm_vencida'), 'plataforma_config/otro'))));
await t('interruptor: admin de empresa NO lo cambia', assertFails(setDoc(doc(as('adm_pagada'), 'plataforma_config/bloqueo'), { activo: false })));
await t('interruptor: plataforma lo cambia', assertSucceeds(setDoc(doc(as('plat'), 'plataforma_config/bloqueo'), { activo: false })));

console.log(`\n${ok} ok, ${bad} fallos`);
await env.cleanup();
process.exit(bad ? 1 : 0);
