/**
 * certificadoVerifactu.ts — Certificado digital (.p12) de cada empresa.
 *
 * El archivo y su contraseña viven en Secret Manager
 * (secreto «verifactu-cert-{empresaId}»). En Firestore
 * (empresas/{id}/configuracion/certificado_verifactu) solo quedan los datos
 * que muestra la app: nombre de archivo, fecha, titular y caducidad.
 * Solo el propietario/admin puede subirlo o borrarlo, siempre vía estas
 * funciones; ningún usuario puede leer el certificado.
 */

import * as admin from "firebase-admin";
import { onCall, HttpsError } from "firebase-functions/v2/https";
import * as forge from "node-forge";
import { verificarAdminEmpresa } from "./utils/authGuard";
import { borrarSecreto, guardarSecreto, idSecreto, leerSecreto } from "./utils/secretos";

const REGION = "europe-west1";
const MAX_P12_BASE64 = 200_000;

const refMetadatos = (empresaId: string) => admin.firestore()
  .collection("empresas").doc(empresaId)
  .collection("configuracion").doc("certificado_verifactu");

interface DatosCertificado {
  titular: string;
  nif: string | null;
  caduca: Date;
}

/** Abre el .p12 con la contraseña; lanza error si no es válido. */
export function analizarP12(p12Base64: string, password: string): DatosCertificado {
  const der = forge.util.createBuffer(Buffer.from(p12Base64, "base64").toString("binary"));
  const p12 = forge.pkcs12.pkcs12FromAsn1(forge.asn1.fromDer(der), password);
  const cert = p12.getBags({ bagType: forge.pki.oids.certBag })[forge.pki.oids.certBag]?.[0]?.cert;
  const key = p12.getBags({ bagType: forge.pki.oids.pkcs8ShroudedKeyBag })[forge.pki.oids.pkcs8ShroudedKeyBag]?.[0]?.key;
  if (!cert || !key) throw new Error("El archivo no contiene certificado y clave privada");
  const attr = (n: string) => cert.subject.getField(n)?.value as string | undefined;
  return {
    titular: attr("CN") ?? "Desconocido",
    nif: attr("serialNumber") ?? null,
    caduca: cert.validity.notAfter,
  };
}

/**
 * Certificado para firmar/remitir (solo uso interno de las Cloud Functions).
 * Si aún está en Firestore (formato antiguo), lo mueve a Secret Manager.
 */
export async function leerCertificadoVerifactu(
  empresaId: string
): Promise<{ p12Buffer: Buffer; password: string }> {
  // 1. ¿Hay un .p12 en Firestore? Solo lo escribe la app ANTIGUA (la nueva
  //    usa guardarCertificadoVerifactu), así que si existe es el más reciente:
  //    se usa y se mueve a Secret Manager. Así conviven ambas versiones de la
  //    app durante la transición sin firmar nunca con un certificado viejo.
  const ref = refMetadatos(empresaId);
  const legado = (await ref.get()).data();
  if (legado?.p12Base64) {
    const password = (legado.password as string) ?? "";
    await guardarSecreto(idSecreto("verifactu-cert", empresaId),
      JSON.stringify({ p12Base64: legado.p12Base64, password }));
    let extra: Record<string, unknown> = {};
    try {
      const d = analizarP12(legado.p12Base64, password);
      extra = { titular: d.titular, nif_titular: d.nif, caduca: admin.firestore.Timestamp.fromDate(d.caduca) };
    } catch { /* se guarda igualmente; la firma dará el error concreto */ }
    await ref.update({
      p12Base64: admin.firestore.FieldValue.delete(),
      password: admin.firestore.FieldValue.delete(),
      en_secret_manager: true,
      ...extra,
    });
    return { p12Buffer: Buffer.from(legado.p12Base64, "base64"), password };
  }

  // 2. Formato nuevo: Secret Manager.
  const secreto = await leerSecreto(idSecreto("verifactu-cert", empresaId));
  if (secreto) {
    const { p12Base64, password } = JSON.parse(secreto);
    return { p12Buffer: Buffer.from(p12Base64, "base64"), password };
  }

  throw new Error(
    "Esta empresa no tiene certificado digital configurado para Verifactu. " +
    "Ve a Configuración → Verifactu → Certificado para subir tu archivo .p12."
  );
}

export const guardarCertificadoVerifactu = onCall({ region: REGION }, async (request) => {
  const { empresaId, p12Base64, password, nombreArchivo } = (request.data ?? {}) as Record<string, string>;
  if (!empresaId || !p12Base64 || typeof password !== "string") {
    throw new HttpsError("invalid-argument", "Faltan el archivo, la contraseña o la empresa");
  }
  if (p12Base64.length > MAX_P12_BASE64) throw new HttpsError("invalid-argument", "Archivo demasiado grande");
  const uid = await verificarAdminEmpresa(request, empresaId);

  let datos: DatosCertificado;
  try {
    datos = analizarP12(p12Base64, password);
  } catch {
    throw new HttpsError("invalid-argument", "No se pudo abrir el certificado. Revisa el archivo y la contraseña.");
  }
  if (datos.caduca.getTime() < Date.now()) {
    throw new HttpsError("failed-precondition", "El certificado está caducado");
  }

  await guardarSecreto(idSecreto("verifactu-cert", empresaId), JSON.stringify({ p12Base64, password }));
  await refMetadatos(empresaId).set({
    nombre_archivo: String(nombreArchivo ?? "certificado.p12").slice(0, 120),
    fecha_subida: admin.firestore.FieldValue.serverTimestamp(),
    subido_por: uid,
    titular: datos.titular,
    nif_titular: datos.nif,
    caduca: admin.firestore.Timestamp.fromDate(datos.caduca),
    en_secret_manager: true,
  });
  return { ok: true, titular: datos.titular, caduca: datos.caduca.toISOString() };
});

export const eliminarCertificadoVerifactu = onCall({ region: REGION }, async (request) => {
  const { empresaId } = (request.data ?? {}) as Record<string, string>;
  if (!empresaId) throw new HttpsError("invalid-argument", "Falta la empresa");
  await verificarAdminEmpresa(request, empresaId);
  await borrarSecreto(idSecreto("verifactu-cert", empresaId));
  await refMetadatos(empresaId).delete();
  return { ok: true };
});
