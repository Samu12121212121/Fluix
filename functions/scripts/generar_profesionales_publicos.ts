// functions/scripts/generar_profesionales_publicos.ts
//
// Rellena empresas/*/profesionales_publicos con los campos públicos de
// usuarios (equipo) y empresas/*/empleados. Ejecutar UNA vez justo
// después de desplegar (los cambios posteriores los sincronizan las
// Cloud Functions sincronizarProfesional*).
//
// Uso: cd functions && npm run migrate:profesionales -- [--aplicar]

import * as admin from "firebase-admin";
import * as path from "path";
import * as fs from "fs";

const sa = [path.resolve(__dirname, "..", "serviceAccountKey.json"),
  path.resolve(__dirname, "..", "..", "credentials.json")].find((p) => fs.existsSync(p));
if (!sa) {
  console.error("❌ Falta serviceAccountKey.json (Firebase Console → Cuentas de servicio)");
  process.exit(1);
}
admin.initializeApp({ credential: admin.credential.cert(require(sa)) });
// eslint-disable-next-line @typescript-eslint/no-var-requires
const { perfilPublico } = require("../src/profesionalesPublicos");

const aplicar = process.argv.includes("--aplicar");

async function main(): Promise<void> {
  const db = admin.firestore();
  let n = 0;
  let batch = db.batch(); let ops = 0;
  const escribir = async (empresaId: string, id: string, datos: unknown) => {
    n++;
    if (!aplicar) return;
    batch.set(db.collection("empresas").doc(empresaId).collection("profesionales_publicos").doc(id), datos as any);
    if (++ops === 400) { await batch.commit(); batch = db.batch(); ops = 0; }
  };

  const usuarios = await db.collection("usuarios")
    .where("rol", "in", ["propietario", "admin", "staff", "empleado"]).get();
  for (const u of usuarios.docs) {
    const empresaId = u.data().empresa_id;
    if (typeof empresaId === "string" && empresaId) await escribir(empresaId, u.id, perfilPublico(u.data(), "usuarios"));
  }
  const empleados = await db.collectionGroup("empleados").get();
  for (const e of empleados.docs) {
    const empresaRef = e.ref.parent.parent;
    if (empresaRef && empresaRef.parent.id === "empresas") {
      await escribir(empresaRef.id, e.id, perfilPublico(e.data(), "empleados"));
    }
  }
  if (aplicar && ops) await batch.commit();
  console.log(`${aplicar ? "✅ Escritos" : "🔎 Simulación"}: ${n} perfiles públicos`);
}

main().catch((e) => { console.error(e); process.exit(1); });
