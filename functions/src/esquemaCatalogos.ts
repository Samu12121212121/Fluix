/**
 * esquemaCatalogos.ts — Detecta los catálogos de la web de un cliente y sus campos.
 *
 * La web marca cada catálogo y los datos que muestra de cada producto:
 *
 *   <div data-fluix-catalogo="motos" data-fluix-catalogo-nombre="Motos de ocasión">
 *     <template data-fluix-item>
 *       <h3   data-fluix-campo="nombre"></h3>
 *       <span data-fluix-campo="cilindrada" data-fluix-etiqueta="Cilindrada (cc)" data-fluix-tipo="numero"></span>
 *     </template>
 *   </div>
 *   <div data-fluix-catalogo-detalle="motos"> … más data-fluix-campo … </div>
 *
 * `detectarEsquemaWeb` recorre la web (página principal + enlaces internos),
 * guarda el esquema en empresas/{id}/config_web/esquema_catalogos y crea una
 * sección del módulo Web por catálogo (web_secciones/cat_{id}, tipo
 * catalogo_dinamico). La app monta el formulario de cada catálogo con esos campos.
 */
import * as admin from "firebase-admin";
import { onCall, HttpsError } from "firebase-functions/v2/https";
import { Parser } from "htmlparser2";
import fetch from "node-fetch";
import { REGION } from "./cacheComun";

if (!admin.apps.length) admin.initializeApp();

export const TIPOS_CAMPO = ["texto", "texto_largo", "numero", "precio", "imagen", "enlace", "si_no", "opciones"] as const;
export type TipoCampo = typeof TIPOS_CAMPO[number];

export interface CampoCatalogo {
  clave: string;
  etiqueta: string;
  tipo: TipoCampo;
  opciones?: string[];
}
export interface CatalogoDetectado {
  id: string;
  nombre: string;
  campos: CampoCatalogo[];
  paginas: string[];
}

/** Claves que gestiona Fluix y no puede definir la web. */
const RESERVADAS = new Set([
  "id", "orden", "activo", "catalogo_id", "seccion_id", "fecha_creacion", "fecha_actualizacion",
]);
const MAX_CATALOGOS = 10;
const MAX_CAMPOS = 40;
const MAX_PAGINAS = 25;
const MAX_BYTES = 2 * 1024 * 1024;
const NAZARI_ID = "0PoomHYDUJf5w8tDFRLhFi9iURF3"; // tiene su propio editor de libros

export function limpiarClave(v: string): string {
  return v.trim().toLowerCase().replace(/[^a-z0-9_-]/g, "").slice(0, 40);
}

function textoPlano(v: string | undefined, max = 60): string {
  return (v ?? "").replace(/[\r\n<>]+/g, " ").replace(/\s+/g, " ").trim().slice(0, max);
}

/** «precio_digital» → «Precio digital» */
export function etiquetaDeClave(clave: string): string {
  const t = clave.replace(/[_-]+/g, " ").trim();
  return t ? t.charAt(0).toUpperCase() + t.slice(1) : clave;
}

function tipoCampo(declarado: string | undefined, clave: string, tag: string): TipoCampo {
  const d = (declarado ?? "").trim().toLowerCase().replace(/-/g, "_");
  if ((TIPOS_CAMPO as readonly string[]).includes(d)) return d as TipoCampo;
  if (tag === "img" || /imagen|foto/.test(clave)) return "imagen";
  if (tag === "a" || /enlace|url|link/.test(clave)) return "enlace";
  if (/^precio/.test(clave)) return "precio";
  if (/descripcion|resumen/.test(clave)) return "texto_largo";
  return "texto";
}

interface Abierto { tag: string; catalogo: string | null }

/** Catálogos y campos marcados en una página. */
export function extraerCatalogos(html: string): Map<string, { nombre: string; campos: CampoCatalogo[] }> {
  const res = new Map<string, { nombre: string; campos: CampoCatalogo[] }>();
  const pila: Abierto[] = [];
  const actual = () => (pila.length ? pila[pila.length - 1].catalogo : null);

  const parser = new Parser({
    onopentag(tag, attrs) {
      let cat = actual();
      const esLista = "data-fluix-catalogo" in attrs;
      const esDetalle = "data-fluix-catalogo-detalle" in attrs;
      if (esLista || esDetalle) {
        cat = limpiarClave(attrs[esLista ? "data-fluix-catalogo" : "data-fluix-catalogo-detalle"] ?? "") || "general";
        if (!res.has(cat) && res.size < MAX_CATALOGOS) res.set(cat, { nombre: "", campos: [] });
        const nombre = textoPlano(attrs["data-fluix-catalogo-nombre"]);
        const c = res.get(cat);
        if (c && nombre && !c.nombre) c.nombre = nombre;
      }
      const campo = attrs["data-fluix-campo"];
      const c = cat ? res.get(cat) : undefined;
      if (c && campo !== undefined) {
        const clave = limpiarClave(campo);
        if (clave && !RESERVADAS.has(clave) && !c.campos.some((x) => x.clave === clave) && c.campos.length < MAX_CAMPOS) {
          const tipo = tipoCampo(attrs["data-fluix-tipo"], clave, tag);
          const nuevo: CampoCatalogo = {
            clave,
            etiqueta: textoPlano(attrs["data-fluix-etiqueta"]) || etiquetaDeClave(clave),
            tipo,
          };
          const opciones = (attrs["data-fluix-opciones"] ?? "").split("|").map((o) => textoPlano(o, 40)).filter(Boolean);
          if (tipo === "opciones") nuevo.opciones = opciones.slice(0, 30);
          c.campos.push(nuevo);
        }
      }
      pila.push({ tag, catalogo: cat });
    },
    onclosetag(tag) {
      // Cierra hasta la etiqueta correspondiente (HTML mal cerrado no rompe el resto)
      for (let i = pila.length - 1; i >= 0; i--) {
        if (pila[i].tag === tag) { pila.length = i; return; }
      }
    },
  }, { decodeEntities: true, lowerCaseTags: true, lowerCaseAttributeNames: true });
  parser.write(html);
  parser.end();
  return res;
}

/** Enlaces a otras páginas de la misma web (sin anclas, imágenes ni documentos). */
export function enlacesInternos(html: string, base: URL): string[] {
  const urls = new Set<string>();
  const parser = new Parser({
    onopentag(tag, attrs) {
      if (tag !== "a" || !attrs.href || attrs.href.startsWith("#")) return;
      let u: URL;
      try { u = new URL(attrs.href, base); } catch { return; }
      if (u.host !== base.host || !/^https?:$/.test(u.protocol)) return;
      if (/\.(jpe?g|png|gif|webp|avif|svg|pdf|zip|docx?|xlsx?|mp4|mp3|css|js|xml|json)$/i.test(u.pathname)) return;
      u.hash = "";
      u.search = "";
      urls.add(u.toString());
    },
  }, { lowerCaseTags: true, lowerCaseAttributeNames: true });
  parser.write(html);
  parser.end();
  return [...urls];
}

/** Une los catálogos de varias páginas: la lista y el detalle aportan campos. */
export function fusionar(
  porPagina: Array<{ url: string; catalogos: ReturnType<typeof extraerCatalogos> }>,
): CatalogoDetectado[] {
  const total = new Map<string, CatalogoDetectado>();
  for (const { url, catalogos } of porPagina) {
    for (const [id, c] of catalogos) {
      let t = total.get(id);
      if (!t) {
        if (total.size >= MAX_CATALOGOS) continue;
        t = { id, nombre: "", campos: [], paginas: [] };
        total.set(id, t);
      }
      if (!t.nombre && c.nombre) t.nombre = c.nombre;
      if (!t.paginas.includes(url)) t.paginas.push(url);
      for (const campo of c.campos) {
        if (t.campos.length < MAX_CAMPOS && !t.campos.some((x) => x.clave === campo.clave)) t.campos.push(campo);
      }
    }
  }
  for (const t of total.values()) {
    if (!t.nombre) t.nombre = t.id === "general" ? "Catálogo" : etiquetaDeClave(t.id);
    // Todo producto necesita nombre para listarse en Fluix
    if (!t.campos.some((c) => c.clave === "nombre")) {
      t.campos.unshift({ clave: "nombre", etiqueta: "Nombre", tipo: "texto" });
    }
  }
  return [...total.values()];
}

/** Solo http(s) a un dominio público (nada de IPs ni nombres internos). */
export function urlWebValida(sitio: string): URL | null {
  let u: URL;
  try { u = new URL(/^https?:\/\//i.test(sitio) ? sitio : `https://${sitio}`); } catch { return null; }
  if (!/^https?:$/.test(u.protocol) || u.username || u.password || u.port) return null;
  const h = u.hostname.toLowerCase();
  if (!h.includes(".") || /^[\d.]+$/.test(h) || h.includes(":") ||
      h === "localhost" || /\.(local|internal|localhost)$/.test(h) || h === "metadata.google.internal") return null;
  return u;
}

async function descargar(url: string): Promise<string | null> {
  try {
    const r = await fetch(url, {
      headers: { "User-Agent": "FluixCRM-Escaner/1.0", "Accept": "text/html" },
      timeout: 8000, size: MAX_BYTES, redirect: "follow", follow: 3,
    });
    if (!r.ok || !(r.headers.get("content-type") ?? "").includes("html")) return null;
    // Una redirección no puede sacarnos del dominio
    if (new URL(r.url).host !== new URL(url).host) return null;
    return await r.text();
  } catch {
    return null;
  }
}

/** Recorre la web (página principal y enlaces internos) y devuelve sus catálogos. */
export async function escanearWeb(inicio: URL): Promise<{ catalogos: CatalogoDetectado[]; revisadas: number }> {
  const pendientes = [inicio.toString()];
  const vistas = new Set<string>();
  const porPagina: Array<{ url: string; catalogos: ReturnType<typeof extraerCatalogos> }> = [];
  while (pendientes.length && vistas.size < MAX_PAGINAS) {
    const lote = pendientes.splice(0, 5).filter((u) => !vistas.has(u));
    lote.forEach((u) => vistas.add(u));
    const htmls = await Promise.all(lote.map(descargar));
    lote.forEach((url, i) => {
      const html = htmls[i];
      if (!html) return;
      const catalogos = extraerCatalogos(html);
      if (catalogos.size) porPagina.push({ url, catalogos });
      for (const e of enlacesInternos(html, new URL(url))) {
        if (!vistas.has(e) && !pendientes.includes(e)) pendientes.push(e);
      }
    });
  }
  return { catalogos: fusionar(porPagina), revisadas: vistas.size };
}

/** Callable: escanea la web de la empresa y guarda el esquema de sus catálogos. */
export const detectarEsquemaWeb = onCall(
  { region: REGION, timeoutSeconds: 120, memory: "512MiB" },
  async (request) => {
    const empresaId = String(request.data?.empresaId ?? "");
    if (!empresaId) throw new HttpsError("invalid-argument", "Falta empresaId");
    // Import diferido: authGuard usa Firestore al cargarse y los tests no inicializan Firebase
    const { verificarAdminEmpresa } = await import("./utils/authGuard");
    await verificarAdminEmpresa(request, empresaId);
    if (empresaId === NAZARI_ID) {
      throw new HttpsError("failed-precondition", "Nazarí usa su propio editor de catálogo.");
    }

    const db = admin.firestore();
    const empresaRef = db.collection("empresas").doc(empresaId);
    const empresa = (await empresaRef.get()).data() ?? {};
    const sitio = String(empresa.sitio_web ?? "").trim();
    const inicio = sitio ? urlWebValida(sitio) : null;
    if (!inicio) {
      throw new HttpsError("failed-precondition", "La empresa no tiene una web válida en «sitio_web».");
    }

    const { catalogos, revisadas } = await escanearWeb(inicio);

    const batch = db.batch();
    batch.set(empresaRef.collection("config_web").doc("esquema_catalogos"), {
      catalogos,
      url: inicio.toString(),
      paginas_revisadas: revisadas,
      ts: admin.firestore.FieldValue.serverTimestamp(),
    });
    // Una sección del módulo Web por catálogo; las que ya no están en la web se ocultan
    const secciones = empresaRef.collection("web_secciones");
    const existentes = await secciones.where("tipo", "==", "catalogo_dinamico").get();
    const ids = new Set(catalogos.map((c) => `cat_${c.id}`));
    existentes.docs.forEach((d) => {
      if (!ids.has(d.id)) batch.set(d.ref, { activa: false }, { merge: true });
    });
    catalogos.forEach((c, i) => {
      const ref = secciones.doc(`cat_${c.id}`);
      const previa = existentes.docs.find((d) => d.id === ref.id);
      batch.set(ref, {
        tipo: "catalogo_dinamico",
        catalogo_id: c.id,
        activa: true,
        // El nombre solo se pone al crearla: si el negocio lo cambia en Fluix, se respeta
        ...(previa ? {} : { nombre: c.nombre, orden: 30 + i }),
      }, { merge: true });
    });
    await batch.commit();

    return { catalogos, paginasRevisadas: revisadas, url: inicio.toString() };
  },
);
