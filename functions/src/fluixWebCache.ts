/**
 * fluixWebCache.ts — Caché estática del blog de fluixtech.com (empresa propietaria)
 * ─────────────────────────────────────────────────────────────────────────────
 * Igual que nazariCache/acentuarteCache: la web NO lee Firestore. Cada cambio en
 * Web → Blog (o en sus categorías) regenera un único fichero en Storage y
 * blog.html solo descarga ese fichero.
 *
 *   cache/<EID>/blog-data.js   window.FLUIX_BLOG = { posts, categorias, ts }
 *
 * Solo entran las entradas publicadas (las programadas entran cuando el
 * planificador las publica, porque esa escritura también dispara el trigger).
 * El blog de Fluix es pequeño: las entradas van completas en un solo fichero.
 */

import * as admin from "firebase-admin";
import { onDocumentWritten } from "firebase-functions/v2/firestore";
import { REGION, Doc, subirCache, serDoc, tsMs, coalescer as coalescerComun } from "./cacheComun";

const db = admin.firestore();
const EID = "37KyODVYpXYD04VwG3Vf";
const MAX_POSTS = 300;

const empresa = () => db.collection("empresas").doc(EID);

function estaPublicado(p: Doc): boolean {
  if (p.eliminado === true || p.estado === "eliminado") return false;
  return p.estado === "publicado" || p.publicada === true;
}

/** HTML del artículo: `contenido_html`, o `contenido` si no es Delta de Quill. */
function htmlDe(p: Doc): string {
  const html = typeof p.contenido_html === "string" ? p.contenido_html.trim() : "";
  if (html) return html;
  const c = typeof p.contenido === "string" ? p.contenido.trim() : "";
  return c.startsWith("[") ? "" : c;
}

const texto = (v: unknown): string => (typeof v === "string" ? v : "");
const lista = (v: unknown): unknown[] => (Array.isArray(v) ? v : []);

/** Solo los campos que pinta la web (sin borradores, versiones ni datos internos). */
export function postWeb(p: Doc): Doc {
  const seo = (p.seo && typeof p.seo === "object" ? p.seo : {}) as Doc;
  const imagenes = lista(p.imagenes).filter((u) => typeof u === "string");
  return {
    id: p.id,
    titulo: texto(p.titulo),
    slug: texto(p.slug) || String(p.id),
    resumen: texto(p.resumen),
    contenido_html: htmlDe(p),
    imagen_url: texto(p.imagen_url) || texto(imagenes[0]),
    imagen_alt: texto(p.imagen_alt),
    categoria_id: texto(p.categoria_id),
    etiquetas: lista(p.etiquetas),
    autor: texto(p.autor),
    tipo: texto(p.tipo) || "articulo",
    video_url: texto(p.video_url),
    fecha_publicacion: p.fecha_publicacion ?? null,
    seo: {
      meta_title: texto(seo.meta_title),
      meta_description: texto(seo.meta_description),
      keywords: lista(seo.keywords),
    },
    faq: lista(p.faq),
  };
}

export async function regenerarBlogFluixWeb(): Promise<number> {
  const [snap, catSnap] = await Promise.all([
    empresa().collection("blog").get(),
    empresa().collection("blog_categorias").get(),
  ]);
  const posts = snap.docs
    .map((d) => serDoc(d.data(), d.id))
    .filter(estaPublicado)
    .sort((a, b) => tsMs(b.fecha_publicacion) - tsMs(a.fecha_publicacion))
    .slice(0, MAX_POSTS)
    .map(postWeb);
  const categorias = catSnap.docs
    .map((d) => serDoc(d.data(), d.id))
    .filter((c) => c.eliminado !== true)
    .sort((a, b) => (Number(a.orden) || 0) - (Number(b.orden) || 0))
    .map((c) => ({ id: c.id, nombre: texto(c.nombre), slug: texto(c.slug) }));
  const ts = Date.now();
  // `</` escapado: el contenido HTML no puede cerrar el <script> que carga el fichero.
  const json = JSON.stringify({ posts, categorias, ts }).replace(/<\//g, "<\\/");
  await subirCache(
    `cache/${EID}/blog-data.js`,
    `// Blog de fluixtech.com — generado ${new Date(ts).toISOString()}\nwindow.FLUIX_BLOG = ${json};\n`
  );
  return posts.length;
}

const regenerar = () => coalescerComun(empresa(), "blog_web", async () => { await regenerarBlogFluixWeb(); });

export const onFluixWebBlogCambio = onDocumentWritten(
  { document: `empresas/${EID}/blog/{docId}`, region: REGION },
  async () => regenerar()
);

export const onFluixWebBlogCategoriasCambio = onDocumentWritten(
  { document: `empresas/${EID}/blog_categorias/{docId}`, region: REGION },
  async () => regenerar()
);
