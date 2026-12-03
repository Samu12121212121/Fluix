// functions/scripts/migrar_tpv_pantallas.ts
//
// Paso al TPV por pantallas y al rol encargado.
//
// 1. Empresas que hoy tienen el TPV por el Pack Gestión (packs_activos) o por
//    modulos_override y aún no tienen `tpv_pantallas`: se les pone 1 pantalla
//    (lo mismo que ya aplica el servidor en transición), para que el número
//    se vea y se edite en Gestión de cuentas → Presupuesto.
// 2. Lista (no cambia) a los empleados con nivel_jerarquico ≤ 2: antes veían
//    fichajes y nóminas del equipo por ese nivel; ahora hace falta el rol
//    encargado. Decide a quién nombrar encargado desde el módulo Empleados.
//
// Uso (simulación):  cd functions && npm run migrate:tpv
// Aplicar:           cd functions && npm run migrate:tpv -- --aplicar

import * as admin from "firebase-admin";
import * as path from "path";
import * as fs from "fs";
import { limitePantallas } from "../src/tpv/pantallasLogica";

const sa = [path.resolve(__dirname, "..", "serviceAccountKey.json"),
  path.resolve(__dirname, "..", "..", "credentials.json")].find((p) => fs.existsSync(p));
if (!sa) {
  console.error("❌ Falta serviceAccountKey.json (Firebase Console → Cuentas de servicio)");
  process.exit(1);
}
admin.initializeApp({ credential: admin.credential.cert(require(sa)) });
const db = admin.firestore();
const aplicar = process.argv.includes("--aplicar");

async function main(): Promise<void> {
  console.log(aplicar ? "⚠️  APLICANDO cambios" : "🔎 Simulación (añade --aplicar para escribir)");

  // ── 1. TPV por pantallas ───────────────────────────────────────────────────
  const empresas = await db.collection("empresas").get();
  const aFijar: { ref: admin.firestore.DocumentReference; nombre: string }[] = [];
  const yaFijadas: string[] = [];
  for (const e of empresas.docs) {
    const susc = await e.ref.collection("suscripcion").doc("actual").get();
    if (!susc.exists) continue;
    const d = susc.data() ?? {};
    const nombre = String(e.get("nombre") ?? e.id);
    if (typeof d.tpv_pantallas === "number") {
      yaFijadas.push(`${nombre}: ${d.tpv_pantallas}`);
      continue;
    }
    if (d.es_demo === true) continue;
    // Mismo criterio que el servidor: si hoy le daría 1 pantalla, se fija 1.
    if (limitePantallas({ ...d, estado: "ACTIVA" }) === 1) aFijar.push({ ref: susc.ref, nombre });
  }
  console.log(`\n🖥️  Empresas con TPV del sistema antiguo → tpv_pantallas = 1: ${aFijar.length}`);
  for (const x of aFijar) console.log(`   · ${x.nombre}`);
  console.log(`   (ya tienen número: ${yaFijadas.length}${yaFijadas.length ? " → " + yaFijadas.join(", ") : ""})`);

  // ── 2. Jefes por nivel → candidatos a encargado ────────────────────────────
  const jefes = await db.collection("usuarios").where("nivel_jerarquico", "<=", 2).get();
  const candidatos = jefes.docs.filter((d) => !["admin", "propietario", "encargado"].includes(String(d.get("rol") ?? "")));
  console.log(`\n🧑‍💼 Empleados con nivel_jerarquico ≤ 2 que pierden ver fichajes/nóminas del equipo: ${candidatos.length}`);
  for (const d of candidatos) {
    console.log(`   · ${d.get("nombre") ?? ""} <${d.get("correo") ?? d.get("email") ?? ""}> empresa=${d.get("empresa_id") ?? ""} nivel=${d.get("nivel_jerarquico")}`);
  }
  if (candidatos.length) console.log("   → Si deben seguir viéndolo, nómbralos «Encargado» en Empleados.");

  if (!aplicar) {
    console.log("\nNada escrito. Ejecuta con --aplicar para migrar.");
    return;
  }
  for (let i = 0; i < aFijar.length; i += 400) {
    const batch = db.batch();
    for (const x of aFijar.slice(i, i + 400)) {
      batch.set(x.ref, {
        tpv_pantallas: 1,
        tpv_pantallas_migrado_en: admin.firestore.FieldValue.serverTimestamp(),
      }, { merge: true });
    }
    await batch.commit();
  }
  console.log(`\n✅ ${aFijar.length} empresas con tpv_pantallas = 1.`);
}

main().then(() => process.exit(0)).catch((e) => {
  console.error("❌", e);
  process.exit(1);
});
