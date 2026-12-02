// functions/scripts/migrar_reservas.ts
//
// Pasa TODAS las reservas de empresas/*/reservas al formato único:
// estado en minúsculas, fecha_hora Timestamp, canal y datos de contacto.
// No borra campos antiguos. Seguro de ejecutar varias veces.
//
// ⚠️ Ejecutar DESPUÉS de actualizar la app (paso 2): hay pantallas que aún
//    filtran por 'PENDIENTE'/'CONFIRMADA' en mayúsculas.
//
// Uso (simulación, no escribe):
//   cd functions && npx ts-node --project scripts/tsconfig.scripts.json scripts/migrar_reservas.ts
// Aplicar cambios:
//   ... scripts/migrar_reservas.ts --aplicar [--empresa <empresaId>]

import * as admin from "firebase-admin";
import * as path from "path";
import * as fs from "fs";
import { parcheFormatoUnico } from "../src/reservas/modelo";

const sa = [path.resolve(__dirname, "..", "serviceAccountKey.json"),
  path.resolve(__dirname, "..", "..", "credentials.json")].find((p) => fs.existsSync(p));
if (!sa) {
  console.error("❌ Falta serviceAccountKey.json (Firebase Console → Cuentas de servicio)");
  process.exit(1);
}
admin.initializeApp({ credential: admin.credential.cert(require(sa)) });
const db = admin.firestore();

const aplicar = process.argv.includes("--aplicar");
const iEmp = process.argv.indexOf("--empresa");
const soloEmpresa = iEmp > 0 ? process.argv[iEmp + 1] : null;

async function main(): Promise<void> {
  const empresas = soloEmpresa
    ? [db.collection("empresas").doc(soloEmpresa)]
    : (await db.collection("empresas").listDocuments());
  let revisadas = 0, cambiadas = 0;
  const resumen: Record<string, number> = {};

  for (const emp of empresas) {
    const snap = await emp.collection("reservas").get();
    let batch = db.batch(); let ops = 0;
    for (const doc of snap.docs) {
      revisadas++;
      const p = parcheFormatoUnico(doc.data());
      if (!Object.keys(p).length) continue;
      cambiadas++;
      for (const k of Object.keys(p)) resumen[k] = (resumen[k] ?? 0) + 1;
      if (p.fecha_hora instanceof Date) p.fecha_hora = admin.firestore.Timestamp.fromDate(p.fecha_hora);
      if (aplicar) {
        batch.update(doc.ref, p);
        if (++ops === 400) { await batch.commit(); batch = db.batch(); ops = 0; }
      }
    }
    if (aplicar && ops) await batch.commit();
  }
  console.log(`${aplicar ? "✅ Aplicado" : "🔎 Simulación"}: ${cambiadas}/${revisadas} reservas a actualizar`);
  console.log("Campos:", resumen);
  if (!aplicar) console.log("Añade --aplicar para escribir los cambios.");
}

main().catch((e) => { console.error(e); process.exit(1); });
