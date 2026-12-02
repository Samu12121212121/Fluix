/**
 * utils/secretos.ts — Secretos por empresa en Google Secret Manager.
 *
 * Nada que permita actuar en nombre de la empresa (certificado digital,
 * tokens de WhatsApp/Google…) se guarda en Firestore: solo las Cloud
 * Functions pueden leerlo.
 */

import { createHash } from "crypto";

function proyecto(): string {
  const p = process.env.GCLOUD_PROJECT || process.env.GCP_PROJECT ||
    JSON.parse(process.env.FIREBASE_CONFIG || "{}").projectId || "";
  if (!p) throw new Error("No se pudo determinar el proyecto de Google Cloud");
  return p;
}

async function cliente() {
  const { SecretManagerServiceClient } = await import("@google-cloud/secret-manager");
  return new SecretManagerServiceClient();
}

/** Ids válidos en Secret Manager: [A-Za-z0-9_-], máx. 255. */
export function idSecreto(tipo: string, empresaId: string): string {
  return `${tipo}-${empresaId}`.replace(/[^A-Za-z0-9_-]/g, "_").slice(0, 255);
}

/** Guarda una nueva versión y destruye las anteriores. */
export async function guardarSecreto(secretId: string, valor: string): Promise<void> {
  const sm = await cliente();
  const parent = `projects/${proyecto()}`;
  const nombre = `${parent}/secrets/${secretId}`;
  try {
    await sm.getSecret({ name: nombre });
  } catch {
    await sm.createSecret({ parent, secretId, secret: { replication: { automatic: {} } } });
  }
  const [nueva] = await sm.addSecretVersion({ parent: nombre, payload: { data: Buffer.from(valor, "utf8") } });
  const [versiones] = await sm.listSecretVersions({ parent: nombre });
  for (const v of versiones) {
    if (v.name && v.name !== nueva.name && v.state !== "DESTROYED") {
      await sm.destroySecretVersion({ name: v.name }).catch(() => undefined);
    }
  }
}

/** Devuelve el valor o null si el secreto no existe. */
export async function leerSecreto(secretId: string): Promise<string | null> {
  const sm = await cliente();
  try {
    const [v] = await sm.accessSecretVersion({
      name: `projects/${proyecto()}/secrets/${secretId}/versions/latest`,
    });
    return v.payload?.data?.toString() ?? null;
  } catch (e: any) {
    if (e?.code === 5 /* NOT_FOUND */) return null;
    throw e;
  }
}

export async function borrarSecreto(secretId: string): Promise<void> {
  const sm = await cliente();
  await sm.deleteSecret({ name: `projects/${proyecto()}/secrets/${secretId}` })
    .catch((e: any) => { if (e?.code !== 5) throw e; });
}

export function sha256(valor: string): string {
  return createHash("sha256").update(valor).digest("hex");
}
