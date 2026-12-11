// Busca la empresa DemoFlix y muestra qué datos tiene (recuentos y ejemplos).
const { iniciar } = require('./conexion');
const admin = iniciar();
const db = admin.firestore();

const recorta = (v) => {
  const s = JSON.stringify(v, (k, x) => (x && x._seconds !== undefined ? `TS(${new Date(x._seconds * 1000).toISOString()})` : x));
  return s.length > 1500 ? s.slice(0, 1500) + '…' : s;
};

async function muestraColeccion(ref, n = 2) {
  const total = (await ref.count().get()).data().count;
  const snap = await ref.limit(n).get();
  console.log(`  · ${ref.id}: ${total}`);
  for (const d of snap.docs) console.log(`      [${d.id}] ${recorta(d.data())}`);
  return snap;
}

(async () => {
  const empresas = await db.collection('empresas').select('nombre', 'sector', 'tipo_negocio', 'es_demo').get();
  const candidatas = empresas.docs.filter((d) => /flix|demo/i.test(`${d.id} ${d.data().nombre || ''}`));
  console.log('Empresas candidatas:');
  for (const d of candidatas) console.log(`  ${d.id} → ${recorta(d.data())}`);
  const objetivo = candidatas.filter((d) => /flix/i.test(`${d.id} ${d.data().nombre || ''}`));
  for (const e of objetivo) {
    console.log(`\n===== ${e.id} =====`);
    console.log(recorta((await e.ref.get()).data()));
    for (const c of await e.ref.listCollections()) {
      const snap = await muestraColeccion(c);
      if (['configuracion', 'suscripcion', 'tpv', 'fichajes', 'turnos'].includes(c.id) || snap.size === 0) continue;
    }
    for (const c of ['configuracion', 'suscripcion']) {
      const s = await e.ref.collection(c).get();
      for (const d of s.docs) console.log(`  ${c}/${d.id}: ${recorta(d.data())}`);
    }
    const us = await db.collection('usuarios').where('empresa_id', '==', e.id).get();
    console.log(`  usuarios con empresa_id: ${us.size}`);
    for (const d of us.docs) console.log(`      [${d.id}] ${recorta(d.data())}`);
  }
  // Ejemplos de otras empresas para colecciones habituales (forma de los datos)
  console.log('\n===== Ejemplos globales =====');
  for (const g of ['fichajes', 'turnos', 'proveedores', 'facturas_recibidas', 'catalogo', 'mesas', 'tickets', 'ventas_tpv', 'comandas', 'jornadas', 'ausencias', 'vacaciones', 'gastos', 'cajas', 'cierres_caja', 'citas']) {
    const s = await db.collectionGroup(g).limit(2).get();
    console.log(`  ${g}: ${s.size ? '' : '(vacío)'}`);
    for (const d of s.docs) console.log(`      ${d.ref.path} ${recorta(d.data())}`);
  }
})().catch((e) => { console.error(e); process.exit(1); });
