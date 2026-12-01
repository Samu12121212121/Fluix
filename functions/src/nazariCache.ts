/**
 * nazariCache.ts — Caché estática de la web de Editorial Nazarí
 * ─────────────────────────────────────────────────────────────────────────────
 * Objetivo: la web NO lee Firestore. Cada cambio hecho en Fluix dispara una
 * función que regenera unos ficheros JS en Firebase Storage (`cache/…`) y la
 * web solo descarga esos ficheros.
 *
 *   Fluix edita → trigger Firestore → (espera 2,5 s por si hay más cambios)
 *               → lee la colección UNA vez → sube cache/*.js
 *
 * Frescura: los ficheros se sirven con `Cache-Control: no-cache`, es decir, el
 * navegador pregunta en cada carga si hay versión nueva (respuesta 304 si no la
 * hay, sin coste de Firestore). Así un cambio se ve al instante para cualquier
 * visitante nuevo, sin esperar a que caduque ninguna caché.
 *
 * Ficheros (todos en https://storage.googleapis.com/<bucket>/cache/):
 *   catalogo-data.js   var LIBROS            + window._NAZ_CAT_CACHE  = {docs, ts}
 *   autores-data.js    var AUTORES           + window._NAZ_AUT_CACHE  = {docs, ts}
 *   eventos-data.js    var EVENTOS           + window._NAZ_EVT_CACHE  = {docs, ts}
 *   seleccion-data.js  window._NAZ_SEL_CACHE = {t, docs, pack}
 *   pago-config.js     var PAGO_CONFIG
 *   blog-data.js       var BLOG_POSTS (índice LIGERO, sin texto) + BLOG_CATEGORIAS
 *                      + window._NAZ_BLOG_CACHE = {docs, categorias, ts}
 *   blog-recientes.js  window._NAZ_BLOG_RECIENTES = [12 últimos posts, ligeros]
 *                      + window._NAZ_BLOG_CATEGORIAS (pequeño: lo usa blog-post.html)
 *   blog/<slug>.js     window._NAZ_POSTS[<slug>] = post COMPLETO (con el texto)
 *
 * El blog tiene ~1.300 entradas (~12 MB de texto): por eso el texto completo va
 * en un fichero por entrada y el listado en un índice ligero.
 */

import * as admin from "firebase-admin";
import { onDocumentWritten } from "firebase-functions/v2/firestore";
import { onRequest } from "firebase-functions/v2/https";
import { logger } from "firebase-functions/v2";

const db     = admin.firestore();
const REGION = "europe-west1";
const EID    = "0PoomHYDUJf5w8tDFRLhFi9iURF3";
const BUCKET = "planeaapp-4bea4.firebasestorage.app";

/** Espera para agrupar ráfagas de cambios (p. ej. reordenar 300 libros) en 1 regeneración. */
const DEBOUNCE_MS = 2500;

/** El navegador revalida siempre (304 si no cambió): cambios visibles al instante. */
const CACHE_CONTROL = "public, no-cache, max-age=0, must-revalidate";

type Doc = Record<string, unknown>;

const empresa = () => db.collection("empresas").doc(EID);
const sleep = (ms: number) => new Promise<void>((r) => setTimeout(r, ms));

// ── Utilidades ───────────────────────────────────────────────────────────────

/** Sube un fichero JS a Storage (público, comprimido, siempre revalidable). */
async function uploadCache(filename: string, content: string): Promise<void> {
  const file = admin.storage().bucket(BUCKET).file(`cache/${filename}`);
  await file.save(content, {
    gzip: true,
    contentType: "application/javascript; charset=utf-8",
    metadata: { cacheControl: CACHE_CONTROL },
  });
  logger.info(`✅ cache/${filename} subido (${Math.round(content.length / 1024)} KB sin comprimir)`);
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
function fechaMadrid(d: Date): string {
  return d.toLocaleDateString("sv-SE", { timeZone: "Europe/Madrid" });
}

function tsMs(v: unknown): number {
  if (!v) return 0;
  if (typeof (v as { toDate?: unknown }).toDate === "function") return (v as admin.firestore.Timestamp).toDate().getTime();
  if (typeof v === "object" && (v as { seconds?: number }).seconds) return (v as { seconds: number }).seconds * 1000;
  const t = new Date(String(v)).getTime();
  return isNaN(t) ? 0 : t;
}

function porOrden(a: Doc, b: Doc): number {
  const oa = typeof a.orden === "number" ? a.orden : 9999;
  const ob = typeof b.orden === "number" ? b.orden : 9999;
  if (oa !== ob) return oa - ob;
  return String(a.titulo ?? a.nombre ?? "").localeCompare(String(b.titulo ?? b.nombre ?? ""), "es");
}

/**
 * Agrupa ráfagas de cambios: cada invocación anota su "ficha", espera
 * DEBOUNCE_MS y solo regenera si nadie anotó una ficha más reciente. Si falla la
 * coordinación, regenera directamente (nunca se queda sin actualizar).
 */
async function coalescer(nombre: string, regenerar: () => Promise<void>): Promise<void> {
  const ref = empresa().collection("cache_estado").doc(nombre);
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

// ── Constructores de cada fichero ────────────────────────────────────────────

export async function regenerarCatalogo(): Promise<number> {
  const snap = await empresa().collection("catalogo_web").get();
  const libros = snap.docs
    .map((d) => serDoc(d.data(), d.id))
    .filter((l) => l.activo !== false && l.eliminado !== true)
    .sort(porOrden);
  const ts = Date.now();
  await uploadCache(
    "catalogo-data.js",
    `// Catálogo Nazarí — generado ${new Date(ts).toISOString()}\n` +
      `var LIBROS = ${JSON.stringify(libros)};\n` +
      `window._NAZ_CAT_CACHE = { docs: LIBROS, ts: ${ts} };\n`
  );
  return libros.length;
}

export async function regenerarAutores(): Promise<number> {
  const snap = await empresa().collection("autores").get();
  const prio = (x: Doc) => {
    const p = typeof x.prioridad === "number" ? x.prioridad : 0;
    if (p !== 0) return p;
    return typeof x.orden === "number" ? x.orden : 9999;
  };
  const autores = snap.docs
    .map((d) => serDoc(d.data(), d.id))
    .filter((a) => a.activo !== false && a.eliminado !== true)
    .sort((a, b) => {
      const pa = prio(a), pb = prio(b);
      if (pa !== pb) return pa - pb;
      return String(a.nombre ?? "").localeCompare(String(b.nombre ?? ""), "es");
    });
  const ts = Date.now();
  await uploadCache(
    "autores-data.js",
    `// Autores Nazarí — generado ${new Date(ts).toISOString()}\n` +
      `var AUTORES = ${JSON.stringify(autores)};\n` +
      `window._NAZ_AUT_CACHE = { docs: AUTORES, ts: ${ts} };\n`
  );
  return autores.length;
}

const TIPO_EVENTO: Record<string, string> = {
  presentacion: "Presentación", "presentación": "Presentación", feria: "Feria",
  taller: "Taller", lectura: "Lectura", firma: "Firma", otro: "Evento",
};

/** Mismo formato que `Fluix.normalizar` en la web, para que cache y Firestore sean intercambiables. */
function serEvento(raw: FirebaseFirestore.DocumentData, id: string): Doc {
  const data = { ...raw };
  const f = data.fecha as { toDate?: () => Date } | undefined;
  if (f && typeof f.toDate === "function") data.fecha = fechaMadrid(f.toDate());
  const d = serDoc(data, id);
  if (typeof d.tipo === "string") d.tipo = TIPO_EVENTO[d.tipo.toLowerCase()] ?? d.tipo;
  if (!d.descripcionLarga && d.descripcion) d.descripcionLarga = d.descripcion;
  if (!d.imagen && d.imagen_url) d.imagen = d.imagen_url;
  if (!d.imagen_url && d.imagen) d.imagen_url = d.imagen;
  return d;
}

export async function regenerarEventos(): Promise<number> {
  const snap = await empresa().collection("eventos").get();
  const eventos = snap.docs
    .map((d) => serEvento(d.data(), d.id))
    .filter((e) => e.activo !== false && e.eliminado !== true)
    .sort((a, b) => (new Date(String(b.fecha ?? "")).getTime() || 0) - (new Date(String(a.fecha ?? "")).getTime() || 0));
  const ts = Date.now();
  await uploadCache(
    "eventos-data.js",
    `// Eventos Nazarí — generado ${new Date(ts).toISOString()}\n` +
      `var EVENTOS = ${JSON.stringify(eventos)};\n` +
      `window._NAZ_EVT_CACHE = { docs: EVENTOS, ts: ${ts} };\n`
  );
  return eventos.length;
}

export async function regenerarSeleccion(): Promise<void> {
  const [selSnap, packDoc] = await Promise.all([
    empresa().collection("seleccion_nazari").get(),
    empresa().collection("configuracion").doc("pack_seleccion").get(),
  ]);
  const docs = selSnap.docs
    .map((d) => serDoc(d.data(), d.id))
    .filter((d) => d.activo !== false && d.eliminado !== true)
    .sort(porOrden);
  const pack = packDoc.exists ? serDoc(packDoc.data()!, packDoc.id) : {};
  await uploadCache(
    "seleccion-data.js",
    `// Selección Nazarí — generado ${new Date().toISOString()}\n` +
      `window._NAZ_SEL_CACHE = ${JSON.stringify({ t: Date.now(), docs, pack })};\n`
  );
}

export async function regenerarPagos(data: Doc): Promise<void> {
  const cfg = {
    acepta_tarjeta:        data.acepta_tarjeta        ?? true,
    acepta_bizum:          data.acepta_bizum          ?? false,
    bizum_numero:          data.bizum_numero          ?? "",
    acepta_transferencia:  data.acepta_transferencia  ?? false,
    transferencia_iban:    data.transferencia_iban    ?? "",
    transferencia_titular: data.transferencia_titular ?? "",
    acepta_paypal:         data.acepta_paypal         ?? false,
  };
  await uploadCache(
    "pago-config.js",
    `// Pagos Nazarí — generado ${new Date().toISOString()}\nvar PAGO_CONFIG = ${JSON.stringify(cfg)};\n`
  );
}

// ── Blog ─────────────────────────────────────────────────────────────────────

const CAMPOS_PESADOS = new Set([
  "contenido", "contenido_html", "html", "contenido_delta", "delta", "versiones",
  "contenido_md", "contenido_markdown", "cuerpo", "texto",
]);

function estaPublicado(p: Doc): boolean {
  if (p.eliminado === true || p.estado === "eliminado") return false;
  return p.estado === "publicado" || p.publicada === true;
}

/** Versión ligera de una entrada para listados: sin el texto ni campos grandes. */
export function postLigero(p: Doc): Doc {
  const out: Doc = {};
  for (const [k, v] of Object.entries(p)) {
    if (CAMPOS_PESADOS.has(k)) continue;
    if (typeof v === "string" && v.length > 1500) continue;
    if (v && typeof v === "object" && JSON.stringify(v).length > 1500) continue;
    out[k] = v;
  }
  return out;
}

/** Nombre de fichero seguro para un slug. La web aplica EXACTAMENTE la misma regla. */
export function slugSeguro(slug: string): string {
  return String(slug).toLowerCase().normalize("NFD").replace(/[̀-ͯ]/g, "")
    .replace(/[^a-z0-9_-]+/g, "-").replace(/^-+|-+$/g, "").slice(0, 120);
}

export async function regenerarBlogIndice(): Promise<number> {
  const [snap, catSnap] = await Promise.all([
    empresa().collection("blog").get(),
    empresa().collection("blog_categorias").get(),
  ]);
  const posts = snap.docs
    .map((d) => serDoc(d.data(), d.id))
    .filter(estaPublicado)
    .sort((a, b) => tsMs(b.fecha_publicacion) - tsMs(a.fecha_publicacion))
    .map(postLigero);
  const categorias = catSnap.docs.map((d) => serDoc(d.data(), d.id));
  const ts = Date.now();
  await Promise.all([
    uploadCache(
      "blog-data.js",
      `// Blog Nazarí (índice ligero) — generado ${new Date(ts).toISOString()}\n` +
        `var BLOG_POSTS = ${JSON.stringify(posts)};\n` +
        `var BLOG_CATEGORIAS = ${JSON.stringify(categorias)};\n` +
        `window._NAZ_BLOG_CACHE = { docs: BLOG_POSTS, categorias: BLOG_CATEGORIAS, ts: ${ts} };\n`
    ),
    uploadCache(
      "blog-recientes.js",
      `// Blog Nazarí (recientes) — generado ${new Date(ts).toISOString()}\n` +
        `window._NAZ_BLOG_RECIENTES = ${JSON.stringify(posts.filter((p) => p.thumbnail_url || p.imagen_url).slice(0, 12))};\n` +
        `window._NAZ_BLOG_CATEGORIAS = ${JSON.stringify(categorias)};\n`
    ),
  ]);
  return posts.length;
}

async function subirPost(p: Doc): Promise<void> {
  const slug = String(p.slug ?? "");
  if (!slug) return;
  await uploadCache(
    `blog/${slugSeguro(slug)}.js`,
    `window._NAZ_POSTS = window._NAZ_POSTS || {};\n` +
      `window._NAZ_POSTS[${JSON.stringify(slugSeguro(slug))}] = ${JSON.stringify(p)};\n`
  );
}

async function borrarPost(slug: string): Promise<void> {
  if (!slug) return;
  await admin.storage().bucket(BUCKET).file(`cache/blog/${slugSeguro(slug)}.js`)
    .delete({ ignoreNotFound: true });
}

// ── Triggers: cada cambio en Fluix regenera su fichero ───────────────────────

export const onCatalogoWebCambio = onDocumentWritten(
  { document: `empresas/${EID}/catalogo_web/{docId}`, region: REGION },
  async () => coalescer("catalogo", async () => { await regenerarCatalogo(); })
);

export const onAutoresCambio = onDocumentWritten(
  { document: `empresas/${EID}/autores/{docId}`, region: REGION },
  async (event) => {
    // El reorden por drag & drop lo gestiona onOrdenAutoresCambio (un solo write).
    if (event.data?.before?.exists && event.data?.after?.exists) {
      const b = event.data.before.data()!;
      const a = event.data.after.data()!;
      const contentFields = ["nombre", "bio", "descripcion", "foto_url", "foto", "activo", "rol", "genero", "lugar", "eliminado", "orden"];
      if (!contentFields.some((k) => JSON.stringify(b[k]) !== JSON.stringify(a[k]))) return;
    }
    await coalescer("autores", async () => { await regenerarAutores(); });
  }
);

export const onOrdenAutoresCambio = onDocumentWritten(
  { document: `empresas/${EID}/configuracion/orden_autores`, region: REGION },
  async () => coalescer("autores", async () => { await regenerarAutores(); })
);

export const onBlogCambio = onDocumentWritten(
  { document: `empresas/${EID}/blog/{docId}`, region: REGION },
  async (event) => {
    const antes = event.data?.before?.exists ? serDoc(event.data.before.data()!, event.params.docId) : null;
    const despues = event.data?.after?.exists ? serDoc(event.data.after.data()!, event.params.docId) : null;

    // 1) Fichero de la propia entrada (no lee Firestore: el evento ya trae el documento)
    try {
      if (despues && estaPublicado(despues)) {
        await subirPost(despues);
        if (antes && antes.slug && antes.slug !== despues.slug) await borrarPost(String(antes.slug));
      } else if (antes) {
        await borrarPost(String(antes.slug ?? ""));
      }
    } catch (e) {
      logger.error("onBlogCambio: no se pudo actualizar el fichero de la entrada", e);
    }

    // 2) Índice y recientes (agrupado: una sola pasada aunque se editen muchas entradas)
    await coalescer("blog", async () => { await regenerarBlogIndice(); });
  }
);

export const onBlogCategoriasCambio = onDocumentWritten(
  { document: `empresas/${EID}/blog_categorias/{docId}`, region: REGION },
  async () => coalescer("blog", async () => { await regenerarBlogIndice(); })
);

export const onEventosCambio = onDocumentWritten(
  { document: `empresas/${EID}/eventos/{docId}`, region: REGION },
  async () => coalescer("eventos", async () => { await regenerarEventos(); })
);

export const onSeleccionCambio = onDocumentWritten(
  { document: `empresas/${EID}/seleccion_nazari/{docId}`, region: REGION },
  async () => coalescer("seleccion", regenerarSeleccion)
);

export const onPackSeleccionCambio = onDocumentWritten(
  { document: `empresas/${EID}/configuracion/pack_seleccion`, region: REGION },
  async () => coalescer("seleccion", regenerarSeleccion)
);

export const onPagosConfigCambio = onDocumentWritten(
  { document: `empresas/${EID}/configuracion/pagos`, region: REGION },
  async (event) => {
    await regenerarPagos((event.data?.after?.data() ?? {}) as Doc);
  }
);

// ── HTTP: regeneración manual de todo (llamar tras el primer deploy) ─────────
//   .../regenerarCacheNazari?key=…            índices, catálogo, autores, eventos…
//   .../regenerarCacheNazari?key=…&posts=1    además, un fichero por cada entrada del blog
export const regenerarCacheNazari = onRequest(
  { region: REGION, cors: false, timeoutSeconds: 540, memory: "1GiB" },
  async (req, res) => {
    const apiKey = req.query.key as string | undefined;
    if (!apiKey || apiKey !== process.env.CACHE_REGEN_KEY) {
      res.status(401).json({ error: "No autorizado" });
      return;
    }

    const pagosDoc = await empresa().collection("configuracion").doc("pagos").get();
    const [libros, autores, eventos, posts] = await Promise.all([
      regenerarCatalogo(),
      regenerarAutores(),
      regenerarEventos(),
      regenerarBlogIndice(),
      regenerarSeleccion(),
      regenerarPagos((pagosDoc.exists ? pagosDoc.data()! : {}) as Doc),
    ]);

    let ficheros = 0;
    if (req.query.posts === "1") {
      const snap = await empresa().collection("blog").get();
      const publicados = snap.docs.map((d) => serDoc(d.data(), d.id)).filter(estaPublicado);
      for (let i = 0; i < publicados.length; i += 20) {
        await Promise.all(publicados.slice(i, i + 20).map(subirPost));
        ficheros += Math.min(20, publicados.length - i);
      }
    }

    logger.info("✅ regenerarCacheNazari — cachés regenerados");
    res.json({ ok: true, counts: { libros, autores, eventos, posts, ficheros_de_entradas: ficheros } });
  }
);
