// Conexión a Firestore de producción usando el FIREBASE_TOKEN del CI
// (refresh token de firebase-tools). Solo se usa desde el workflow demoflix.
// Firestore no admite la credencial refreshToken de firebase-admin, así que se
// escribe un fichero «authorized_user» temporal y se usa como credencial por defecto.
const fs = require('fs');
const os = require('os');
const path = require('path');
const admin = require('firebase-admin');

const PROYECTO = 'planeaapp-4bea4';

function credencialesCli() {
  const api = require('firebase-tools/lib/api');
  const id = typeof api.clientId === 'function' ? api.clientId() : api.clientId;
  const secret = typeof api.clientSecret === 'function' ? api.clientSecret() : api.clientSecret;
  return { id, secret };
}

function iniciar() {
  const token = process.env.FIREBASE_TOKEN;
  if (!token) throw new Error('Falta FIREBASE_TOKEN');
  const { id, secret } = credencialesCli();
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'adc-'));
  const fichero = path.join(dir, 'adc.json');
  fs.writeFileSync(fichero, JSON.stringify({
    type: 'authorized_user', client_id: id, client_secret: secret, refresh_token: token,
  }), { mode: 0o600 });
  process.env.GOOGLE_APPLICATION_CREDENTIALS = fichero;
  process.env.GOOGLE_CLOUD_PROJECT = PROYECTO;
  process.on('exit', () => { try { fs.rmSync(dir, { recursive: true, force: true }); } catch {} });
  admin.initializeApp({ credential: admin.credential.applicationDefault(), projectId: PROYECTO });
  return admin;
}

module.exports = { iniciar };
