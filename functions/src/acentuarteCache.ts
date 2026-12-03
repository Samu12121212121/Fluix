/**
 * acentuarteCache.ts — Caché estática de la web de Editorial Acentuarte
 * ─────────────────────────────────────────────────────────────────────────────
 * Mismo diseño que nazariCache.ts (ver cacheComun.ts): la web NO lee Firestore.
 * Cada cambio en Fluix regenera estos ficheros en Storage:
 *
 *   cache/<EID>/catalogo-data.js   window._AC_CAT_CACHE = { docs, ts }     (libros)
 *   cache/<EID>/autores-data.js    window._AC_AUT_CACHE = { docs, orden, ts }  (autores)
 *
 * Se guardan los documentos COMPLETOS (con campo_isbn, campo_paginas, autores[],
 * orden…) para que la web los interprete igual que desde Firestore. Antes se
 * generaba una versión recortada (`window.__DATA__`) que perdía esos campos y
 * emparejaba autor-libro por nombre exacto; ninguna página la usaba.
 *
 * Además copia `descripcion` → `sinopsis` en Firestore (ver sincronizarSinopsis).
 * El antiguo `cache/acentuarte-data.js` (window.__DATA__) ya no se escribe: ninguna
 * página de webs-empresa lo lee.
 *
 * `orden` (en autores) son los ids en el orden guardado por Fluix al reordenar
 * (configuracion/orden_autores), para que la web no tenga que leer ese documento.
 */

import * as admin from "firebase-admin";
import { onDocumentWritten } from "firebase-functions/v2/firestore";
import { onRequest } from "firebase-functions/v2/https";
import { logger } from "firebase-functions/v2";
import { CACHE_REGEN_KEY } from "./config/secretos";
import { claveValida } from "./utils/claves";
import { REGION, subirCache, serDoc, porOrden, coalescer as coalescerComun } from "./cacheComun";

const db  = admin.firestore();
const EID = "pU4wGaElcyoDR5dA0YNO";

const empresa = () => db.collection("empresas").doc(EID);
const ruta = (f: string) => `cache/${EID}/${f}`;
const coalescer = (nombre: string, regenerar: () => Promise<void>) => coalescerComun(empresa(), nombre, regenerar);

/**
 * La web antigua (y los navegadores con su copia en caché) lee `sinopsis` antes que
 * `descripcion`, que es lo que edita la app: se copia `descripcion` en `sinopsis` para
 * que todas las versiones muestren lo mismo. Devuelve cuántos libros se actualizaron.
 * La escritura vuelve a disparar el trigger, pero esa segunda pasada ya no encuentra
 * pendientes (no hay bucle).
 */
export async function sincronizarSinopsis(docs: FirebaseFirestore.QueryDocumentSnapshot[]): Promise<number> {
  const pendientes = docs.filter((d) => {
    const x = d.data();
    return typeof x.descripcion === "string" && x.descripcion.trim() !== "" && x.sinopsis !== x.descripcion;
  });
  for (let i = 0; i < pendientes.length; i += 400) {
    const batch = db.batch();
    pendientes.slice(i, i + 400).forEach((d) => batch.update(d.ref, { sinopsis: d.data().descripcion }));
    await batch.commit();
  }
  if (pendientes.length) logger.info(`[Acentuarte] sinopsis sincronizada en ${pendientes.length} libro(s)`);
  return pendientes.length;
}

export async function regenerarCatalogoAcentuarte(): Promise<number> {
  const snap = await empresa().collection("catalogo_web").get();
  await sincronizarSinopsis(snap.docs);
  const libros = snap.docs
    .map((d) => {
      const x = d.data();
      // El fichero sale ya con la sinopsis sincronizada (no hace falta esperar a la 2.ª pasada).
      const sin = typeof x.descripcion === "string" && x.descripcion.trim() !== "" ? { sinopsis: x.descripcion } : {};
      return serDoc({ ...x, ...sin }, d.id);
    })
    .filter((l) => l.activo !== false && l.eliminado !== true)
    .sort(porOrden);
  const ts = Date.now();
  await subirCache(
    ruta("catalogo-data.js"),
    `// Catálogo Acentuarte — generado ${new Date(ts).toISOString()}\n` +
      `window._AC_CAT_CACHE = ${JSON.stringify({ docs: libros, ts })};\n`
  );
  return libros.length;
}

export async function regenerarAutoresAcentuarte(): Promise<number> {
  const [snap, ordenDoc] = await Promise.all([
    empresa().collection("autores").get(),
    empresa().collection("configuracion").doc("orden_autores").get(),
  ]);
  const orden: string[] = ordenDoc.exists ? ((ordenDoc.data()?.ids as string[]) ?? []).map(String) : [];
  const autores = snap.docs
    .map((d) => serDoc(d.data(), d.id))
    .filter((a) => a.activo !== false && a.eliminado !== true);
  const ts = Date.now();
  await subirCache(
    ruta("autores-data.js"),
    `// Autores Acentuarte — generado ${new Date(ts).toISOString()}\n` +
      `window._AC_AUT_CACHE = ${JSON.stringify({ docs: autores, orden, ts })};\n`
  );
  return autores.length;
}

// ── Triggers ──────────────────────────────────────────────────────────────────

export const onAcentuarteCatalogoCambio = onDocumentWritten(
  { document: `empresas/${EID}/catalogo_web/{docId}`, region: REGION },
  async () => coalescer("catalogo", async () => { await regenerarCatalogoAcentuarte(); })
);

export const onAcentuarteAutoresCambio = onDocumentWritten(
  { document: `empresas/${EID}/autores/{docId}`, region: REGION },
  async () => coalescer("autores", async () => { await regenerarAutoresAcentuarte(); })
);

export const onAcentuarteOrdenAutoresCambio = onDocumentWritten(
  { document: `empresas/${EID}/configuracion/orden_autores`, region: REGION },
  async () => coalescer("autores", async () => { await regenerarAutoresAcentuarte(); })
);

/**
 * Se conserva el nombre para no obligar a borrar la función al desplegar, pero ya no hace nada:
 * la web de Acentuarte no tiene blog. Se puede eliminar con `firebase functions:delete`.
 */
export const onAcentuarteBlogCambio = onDocumentWritten(
  { document: `empresas/${EID}/blog/{docId}`, region: REGION },
  async () => { return; }
);

// ── HTTP: regeneración manual (llamar tras el primer deploy o una importación) ─
// GET https://.../regenerarCacheAcentuarte?key=<CACHE_REGEN_KEY>
export const regenerarCacheAcentuarte = onRequest(
  { region: REGION, cors: false, secrets: [CACHE_REGEN_KEY] },
  async (req, res) => {
    const apiKey = req.query.key as string | undefined;
    if (!claveValida(apiKey, CACHE_REGEN_KEY.value())) {
      res.status(401).json({ error: "No autorizado" });
      return;
    }
    const [libros, autores] = await Promise.all([regenerarCatalogoAcentuarte(), regenerarAutoresAcentuarte()]);
    res.json({ ok: true, counts: { libros, autores } });
  }
);
