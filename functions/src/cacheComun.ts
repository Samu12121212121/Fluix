/**
 * cacheComun.ts — piezas comunes de las cachés estáticas de las webs de clientes
 * (nazariCache.ts, acentuarteCache.ts). Una web nueva solo necesita su propio
 * fichero con sus colecciones y sus triggers; todo esto se reutiliza.
 *
 * Principio: la web NO lee Firestore. Cada cambio en Fluix regenera unos JS en
 * Storage y la web solo descarga esos ficheros, que se sirven con
 * `Cache-Control: no-cache` (el navegador revalida → cambios al instante, 304 si
 * no hay cambios).
 */

import * as admin from "firebase-admin";
import { logger } from "firebase-functions/v2";

export const REGION = "europe-west1";
export const BUCKET = "planeaapp-4bea4.firebasestorage.app";

/** Espera para agrupar ráfagas de cambios (p. ej. reordenar 300 libros) en 1 regeneración. */
export const DEBOUNCE_MS = 2500;

/** El navegador revalida siempre (304 si no cambió): cambios visibles al instante. */
export const CACHE_CONTROL = "public, no-cache, max-age=0, must-revalidate";

export type Doc = Record<string, unknown>;

export const sleep = (ms: number) => new Promise<void>((r) => setTimeout(r, ms));

/** Sube un fichero JS a Storage (público, comprimido, siempre revalidable). `ruta` es la ruta dentro del bucket. */
export async function subirCache(ruta: string, content: string): Promise<void> {
  const file = admin.storage().bucket(BUCKET).file(ruta);
  await file.save(content, {
    gzip: true,
    contentType: "application/javascript; charset=utf-8",
    metadata: { cacheControl: CACHE_CONTROL },
  });
  logger.info(`✅ ${ruta} subido (${Math.round(content.length / 1024)} KB sin comprimir)`);
}

/** Serializa un doc de Firestore a JSON plano (Timestamps → ISO). */
export function serDoc(data: FirebaseFirestore.DocumentData, id: string): Doc {
  const out: Doc = { id, ...data };
  for (const [k, v] of Object.entries(out)) {
    if (v && typeof v === "object" && "toDate" in (v as object)) {
      out[k] = (v as admin.firestore.Timestamp).toDate().toISOString();
    }
  }
  return out;
}

/** Fecha 'YYYY-MM-DD' en hora de Madrid (como la ve el visitante, no en UTC). */
export function fechaMadrid(d: Date): string {
  return d.toLocaleDateString("sv-SE", { timeZone: "Europe/Madrid" });
}

export function tsMs(v: unknown): number {
  if (!v) return 0;
  if (typeof (v as { toDate?: unknown }).toDate === "function") return (v as admin.firestore.Timestamp).toDate().getTime();
  if (typeof v === "object" && (v as { seconds?: number }).seconds) return (v as { seconds: number }).seconds * 1000;
  const t = new Date(String(v)).getTime();
  return isNaN(t) ? 0 : t;
}

/** Orden de catálogo: primero los que tienen `orden`, luego el resto por título. */
export function porOrden(a: Doc, b: Doc): number {
  const oa = typeof a.orden === "number" ? a.orden : 9999;
  const ob = typeof b.orden === "number" ? b.orden : 9999;
  if (oa !== ob) return oa - ob;
  return String(a.titulo ?? a.nombre ?? "").localeCompare(String(b.titulo ?? b.nombre ?? ""), "es");
}

/**
 * Agrupa ráfagas de cambios: cada invocación anota su "ficha" en
 * `<empresa>/cache_estado/<nombre>`, espera DEBOUNCE_MS y solo regenera si nadie
 * anotó una ficha más reciente. Si falla la coordinación, regenera directamente
 * (nunca se queda sin actualizar).
 */
export async function coalescer(
  empresaRef: FirebaseFirestore.DocumentReference,
  nombre: string,
  regenerar: () => Promise<void>
): Promise<void> {
  const ref = empresaRef.collection("cache_estado").doc(nombre);
  const ficha = `${Date.now()}-${Math.random().toString(36).slice(2, 10)}`;
  try {
    await ref.set({ ficha, solicitado: admin.firestore.FieldValue.serverTimestamp() });
    await sleep(DEBOUNCE_MS);
    const snap = await ref.get();
    if (snap.get("ficha") !== ficha) {
      logger.info(`⏭️ ${nombre}: hay un cambio más reciente, regenerará esa invocación`);
      return;
    }
  } catch (e) {
    logger.warn(`coalescer(${nombre}): sin coordinación, se regenera directamente`, e);
  }
  await regenerar();
}
