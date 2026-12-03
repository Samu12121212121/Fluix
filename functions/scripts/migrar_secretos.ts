// functions/scripts/migrar_secretos.ts
//
// Mueve a Secret Manager los secretos que aún están en Firestore:
//   - empresas/*/configuracion/certificado_verifactu  (p12Base64, password)
//   - empresas/*/configuracion/whatsapp_bot           (access_token, verify_token)
// y crea el índice whatsapp_numeros/{phoneNumberId} que usa el webhook.
//
// Ejecutar UNA vez justo después de desplegar las reglas nuevas
// (hasta entonces el staff puede seguir leyendo esos documentos).
//
// Uso (simulación):  cd functions && npm run migrate:secretos
// Aplicar:           cd functions && npm run migrate:secretos -- --aplicar
//
// La cuenta de servicio necesita el rol «Secret Manager Admin».

import * as admin from "firebase-admin";
import * as path from "path";
import * as fs from "fs";

const sa = [path.resolve(__dirname, "..", "serviceAccountKey.json"),
  path.resolve(__dirname, "..", "..", "credentials.json")].find((p) => fs.existsSync(p));
if (!sa) {
  console.error("❌ Falta serviceAccountKey.json (Firebase Console → Cuentas de servicio)");
  process.exit(1);
}
const cuenta = require(sa);
process.env.GCLOUD_PROJECT = cuenta.project_id;
process.env.GOOGLE_APPLICATION_CREDENTIALS = sa; // para el cliente de Secret Manager
admin.initializeApp({ credential: admin.credential.cert(cuenta) });

// Importar después de inicializar (los módulos usan admin.firestore())
// eslint-disable-next-line @typescript-eslint/no-var-requires
const { leerCertificadoVerifactu } = require("../src/certificadoVerifactu");
// eslint-disable-next-line @typescript-eslint/no-var-requires
const { credencialesWhatsApp } = require("../src/whatsappCredenciales");
// eslint-disable-next-line @typescript-eslint/no-var-requires
const { sha256 } = require("../src/utils/secretos");

const aplicar = process.argv.includes("--aplicar");

async function main(): Promise<void> {
  const db = admin.firestore();
  const empresas = await db.collection("empresas").listDocuments();
  let certs = 0, whatsapp = 0;

  for (const emp of empresas) {
    const cfg = emp.collection("configuracion");

    const cert = (await cfg.doc("certificado_verifactu").get()).data();
    if (cert?.p12Base64) {
      certs++;
      console.log(`🔐 Certificado en claro: ${emp.id}`);
      if (aplicar) await leerCertificadoVerifactu(emp.id);
    }

    const wa = (await cfg.doc("whatsapp_bot").get()).data();
    if (wa?.access_token || wa?.verify_token || (wa?.phone_number_id && wa?.activo)) {
      whatsapp++;
      console.log(`💬 WhatsApp: ${emp.id} (${wa.phone_number_id ?? "sin número"})`);
      if (aplicar) {
        const hash = wa.verify_token ? sha256(String(wa.verify_token)) : wa.verify_token_hash;
        if (wa.access_token) await credencialesWhatsApp(emp.id);
        await cfg.doc("whatsapp_bot").set({
          verify_token: admin.firestore.FieldValue.delete(),
          ...(hash ? { verify_token_hash: hash } : {}),
        }, { merge: true });
        if (wa.phone_number_id) {
          await db.collection("whatsapp_numeros").doc(String(wa.phone_number_id)).set({
            empresa_id: emp.id, ...(hash ? { verify_token_hash: hash } : {}),
          }, { merge: true });
        }
      }
    }
  }
  console.log(`${aplicar ? "✅ Migrado" : "🔎 Simulación"}: ${certs} certificados, ${whatsapp} configuraciones de WhatsApp`);
  if (!aplicar) console.log("Añade --aplicar para mover los secretos.");
}

main().catch((e) => { console.error(e); process.exit(1); });
