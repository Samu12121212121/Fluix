// Pruebas de storage.rules (T07). Uso: npm run test:storage
import { initializeTestEnvironment, assertSucceeds, assertFails } from '@firebase/rules-unit-testing';
import { readFileSync } from 'fs';
import { doc, setDoc } from 'firebase/firestore';
import { ref, uploadBytes, getBytes } from 'firebase/storage';

const env = await initializeTestEnvironment({
  projectId: 'demo-fluix',
  firestore: { rules: readFileSync('../../firestore.rules', 'utf8'), host: '127.0.0.1', port: 8080 },
  storage: { rules: readFileSync('../../storage.rules', 'utf8'), host: '127.0.0.1', port: 9199 },
});
await env.clearFirestore();
await env.clearStorage();
await env.withSecurityRulesDisabled(async (c) => {
  const d = c.firestore();
  await setDoc(doc(d, 'usuarios/admA'), { empresa_id: 'A', rol: 'admin', activo: true });
  await setDoc(doc(d, 'usuarios/stfA'), { empresa_id: 'A', rol: 'staff', activo: true });
  await setDoc(doc(d, 'usuarios/stfA2'), { empresa_id: 'A', rol: 'staff', activo: true });
  await setDoc(doc(d, 'usuarios/admB'), { empresa_id: 'B', rol: 'admin', activo: true });
  await uploadBytes(ref(c.storage(), 'empleados/A/stfA/docs/contrato.pdf'), new Uint8Array([1]), { contentType: 'application/pdf' });
  await uploadBytes(ref(c.storage(), 'empleados/A/stfA/foto.jpg'), new Uint8Array([1]), { contentType: 'image/jpeg' });
});

const _c = {};
const st = (uid) => (_c[uid] ??= env.authenticatedContext(uid, { email: `${uid}@x.com` }).storage());
const anon = () => (_c.__a ??= env.authenticatedContext('anon', { firebase: { sign_in_provider: 'anonymous' } }).storage());
const pdf = new Uint8Array([1, 2]);
const imagen = { contentType: 'image/jpeg' };

let ok = 0, bad = 0;
const t = async (n, p) => { try { await p; ok++; console.log('OK  ', n); } catch (e) { bad++; console.log('FAIL', n, '-', String(e.message).slice(0, 200)); } };

await t('T07 admin de A lee el contrato', assertSucceeds(getBytes(ref(st('admA'), 'empleados/A/stfA/docs/contrato.pdf'))));
await t('T07 el propio empleado lee su contrato', assertSucceeds(getBytes(ref(st('stfA'), 'empleados/A/stfA/docs/contrato.pdf'))));
await t('T07 otro empleado NO lee el contrato', assertFails(getBytes(ref(st('stfA2'), 'empleados/A/stfA/docs/contrato.pdf'))));
await t('T07 admin de otra empresa NO lee el contrato', assertFails(getBytes(ref(st('admB'), 'empleados/A/stfA/docs/contrato.pdf'))));
await t('T07 anónimo NO lee el contrato', assertFails(getBytes(ref(anon(), 'empleados/A/stfA/docs/contrato.pdf'))));
await t('T07 admin de otra empresa NO sobrescribe el contrato',
  assertFails(uploadBytes(ref(st('admB'), 'empleados/A/stfA/docs/contrato.pdf'), pdf, { contentType: 'application/pdf' })));
await t('T07 el empleado SÍ sube su firma',
  assertSucceeds(uploadBytes(ref(st('stfA'), 'empleados/A/stfA/firmas_docs/d1.png'), pdf, { contentType: 'image/png' })));
await t('T07 foto de perfil legible con sesión', assertSucceeds(getBytes(ref(st('admB'), 'empleados/A/stfA/foto.jpg'))));
await t('T07 kiosco (admin A) SÍ sube foto de fichaje',
  assertSucceeds(uploadBytes(ref(st('admA'), 'fichajes/A/2026-12-01/stfA/foto_0.jpg'), pdf, imagen)));
await t('T07 admin de B NO sube fotos de fichaje de A',
  assertFails(uploadBytes(ref(st('admB'), 'fichajes/A/2026-12-01/stfA/foto_0.jpg'), pdf, imagen)));

console.log(`\n${ok} OK · ${bad} FAIL`);
await env.cleanup();
process.exit(bad ? 1 : 0);
