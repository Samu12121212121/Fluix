/**
 * backfill_profesionales_publicos.js
 * ─────────────────────────────────────────────────────────────────
 * T06 (docs/PLAN_CORRECCIONES.md). Rellena por primera vez
 * empresas/{empresaId}/profesionales_publicos/{uid} con los datos públicos de
 * los profesionales que ya existen. Después lo mantiene la Cloud Function
 * sincronizarPerfilPublico.
 *
 * Ejecutar UNA vez, después de desplegar la CF y ANTES (o justo después) de
 * desplegar las reglas nuevas de usuarios.
 *
 * USO:
 *   node scripts/backfill_profesionales_publicos.js            (simulación)
 *   node scripts/backfill_profesionales_publicos.js --escribir (escribe)
 *
 * Requisitos: credentials.json (Service Account) en la raíz del proyecto.
 * ─────────────────────────────────────────────────────────────────
 */
const admin = require("../functions/node_modules/firebase-admin");
const path = require("path");

const ESCRIBIR = process.argv.includes("--escribir");
const ROLES = ["staff", "admin", "propietario"];

let serviceAccount;
try {
  serviceAccount = require(path.join(__dirname, "..", "credentials.json"));
} catch {
  console.error("❌ No se encontró credentials.json en la raíz del proyecto.");
  process.exit(1);
}
admin.initializeApp({ credential: admin.credential.cert(serviceAccount) });
const db = admin.firestore();

(async () => {
  const snap = await db.collection("usuarios").where("activo", "==", true).get();
  let batch = db.batch();
  let enLote = 0;
  let total = 0;
  for (const d of snap.docs) {
    const u = d.data();
    if (!u.empresa_id || !ROLES.includes(u.rol) || u.es_solo_ficha === true) continue;
    total++;
    const ref = db.doc(`empresas/${u.empresa_id}/profesionales_publicos/${d.id}`);
    const datos = {
      nombre: u.nombre ?? "",
      foto_url: u.foto_url ?? u.avatar_url ?? null,
      cargo: u.cargo ?? u.puesto ?? "",
      rol: u.rol,
      activo: true,
      actualizado_at: admin.firestore.FieldValue.serverTimestamp(),
    };
    console.log(`${ESCRIBIR ? "✍️ " : "👀"} ${u.empresa_id} / ${d.id} — ${datos.nombre}`);
    if (!ESCRIBIR) continue;
    batch.set(ref, datos);
    if (++enLote === 450) { await batch.commit(); batch = db.batch(); enLote = 0; }
  }
  if (ESCRIBIR && enLote > 0) await batch.commit();
  console.log(`\n${total} profesionales ${ESCRIBIR ? "escritos" : "encontrados (simulación; usa --escribir)"}`);
  process.exit(0);
})().catch((e) => { console.error(e); process.exit(1); });
