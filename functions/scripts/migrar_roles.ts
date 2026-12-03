// functions/scripts/migrar_roles.ts
//
// Modelo de roles:
//   propietario → solo el dueño de Fluix (cuenta con es_plataforma_admin).
//   admin       → quien dirige una empresa cliente.
//   staff       → sus empleados.
//
// Pasa a «admin» las cuentas de clientes que aún tienen rol «propietario»
// (las creaba así crearCuentaConPlan) en usuarios/{uid} y en
// empresas/*/members/{uid}. Guarda el rol anterior en `rol_anterior`.
// Las cuentas de plataforma con rol «propietario» no se tocan: se listan
// para comprobar que solo queda una.
//
// La app y las reglas ya tratan esas cuentas como admin aunque no se
// migren; esto deja los datos coherentes.
//
// Uso (simulación):  cd functions && npm run migrate:roles
// Aplicar:           cd functions && npm run migrate:roles -- --aplicar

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
const db = admin.firestore();
const aplicar = process.argv.includes("--aplicar");

async function main(): Promise<void> {
  console.log(aplicar ? "⚠️  APLICANDO cambios" : "🔎 Simulación (añade --aplicar para escribir)");

  const usuarios = await db.collection("usuarios").where("rol", "==", "propietario").get();
  const plataforma = usuarios.docs.filter((d) => d.get("es_plataforma_admin") === true);
  const clientes = usuarios.docs.filter((d) => d.get("es_plataforma_admin") !== true);
  const clientesUid = new Set(clientes.map((d) => d.id));

  console.log(`\n👑 Propietarios de plataforma (se mantienen): ${plataforma.length}`);
  for (const d of plataforma) console.log(`   · ${d.id}  ${d.get("correo") ?? ""}`);
  if (plataforma.length !== 1) {
    console.warn("   ⚠️  Debería haber exactamente uno. Revisa la lista antes de seguir.");
  }

  console.log(`\n🛡️  Cuentas de clientes con rol propietario → admin: ${clientes.length}`);
  for (const d of clientes) console.log(`   · ${d.id}  ${d.get("correo") ?? ""}  empresa=${d.get("empresa_id") ?? ""}`);

  let membersCliente: admin.firestore.QueryDocumentSnapshot[] = [];
  try {
    const members = await db.collectionGroup("members").where("rol", "==", "propietario").get();
    membersCliente = members.docs.filter((d) => clientesUid.has(String(d.get("user_id") ?? d.id)));
  } catch (e) {
    // Puede faltar el índice de grupo de colecciones: no bloquea lo principal.
    console.warn("   ⚠️  No se pudieron leer las fichas members (¿falta índice?):", (e as Error).message);
  }
  console.log(`\n📇 Fichas members con rol propietario → admin: ${membersCliente.length}`);

  if (!aplicar) {
    console.log("\nNada escrito. Ejecuta con --aplicar para migrar.");
    return;
  }

  const escrituras = [
    ...clientes.map((d) => d.ref),
    ...membersCliente.map((d) => d.ref),
  ];
  for (let i = 0; i < escrituras.length; i += 400) {
    const batch = db.batch();
    for (const ref of escrituras.slice(i, i + 400)) {
      batch.update(ref, {
        rol: "admin",
        rol_anterior: "propietario",
        rol_migrado_en: admin.firestore.FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
  }
  console.log(`\n✅ ${escrituras.length} documentos migrados a admin.`);
}

main().then(() => process.exit(0)).catch((e) => {
  console.error("❌", e);
  process.exit(1);
});
