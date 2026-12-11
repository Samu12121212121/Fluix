// Conexión a Firestore/Storage de producción usando el FIREBASE_TOKEN del CI
// (refresh token de firebase-tools). Solo se usa desde el workflow demoflix.
const admin = require('firebase-admin');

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
  admin.initializeApp({
    credential: admin.credential.refreshToken({
      type: 'authorized_user', client_id: id, client_secret: secret, refresh_token: token,
    }),
    projectId: 'planeaapp-4bea4',
    storageBucket: process.env.BUCKET || 'planeaapp-4bea4.firebasestorage.app',
  });
  return admin;
}

module.exports = { iniciar };
