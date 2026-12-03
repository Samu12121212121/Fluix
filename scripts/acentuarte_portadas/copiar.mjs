// Copia las portadas de Acentuarte de WordPress (editorialacentuarte.es/wp-content)
// a Firebase Storage y, solo con --aplicar, cambia imagen_url/imagen en Fluix.
// Hay que hacerlo ANTES de apuntar editorialacentuarte.es a Hostinger: después,
// wp-content deja de existir y las 135 portadas se rompen.
//
// Uso (Node 20+, sin dependencias; FIREBASE_TOKEN = refresh token de firebase-tools):
//   node scripts/acentuarte_portadas/copiar.mjs             → SIMULA: lista y comprueba cada URL (no escribe nada)
//   node scripts/acentuarte_portadas/copiar.mjs --copiar    → sube las imágenes a Storage (no toca Firestore)
//   node scripts/acentuarte_portadas/copiar.mjs --aplicar   → sube lo que falte y cambia las URLs en Firestore
//
// Seguro de repetir: no vuelve a subir lo que ya está en Storage, no toca libros que
// ya apuntan a Storage y guarda la URL antigua en `imagen_url_wp` (para deshacer).
// Escribe un informe en scripts/acentuarte_portadas/informe-<fecha>.json.
import { writeFileSync } from "node:fs";

const PROYECTO = "planeaapp-4bea4";
const BUCKET = "planeaapp-4bea4.firebasestorage.app";
const EID = "pU4wGaElcyoDR5dA0YNO";
const COL = `empresas/${EID}/catalogo_web`;
const modo = process.argv.includes("--aplicar") ? "aplicar" : process.argv.includes("--copiar") ? "copiar" : "simular";

const token = process.env.FIREBASE_TOKEN;
if (!token) throw new Error("Falta FIREBASE_TOKEN");
const r = await fetch("https://oauth2.googleapis.com/token", {
  method: "POST",
  headers: { "content-type": "application/x-www-form-urlencoded" },
  body: new URLSearchParams({
    grant_type: "refresh_token",
    refresh_token: token,
    // Cliente OAuth público de firebase-tools (el mismo que usa scripts/acentuarte_orden).
    client_id: "563584335869-fgrhgmd47bqnekij5i8b5pr03ho849e6.apps.googleusercontent.com",
    client_secret: "j9iVZfS8kkCEFUPaAeJV0sAi",
  }),
});
if (!r.ok) throw new Error(`OAuth ${r.status}`);
const auth = { authorization: `Bearer ${(await r.json()).access_token}` };

const esWp = (u) => typeof u === "string" && /^https?:\/\/(www\.)?editorialacentuarte\.es\/wp-content\//i.test(u);
const urlPublica = (ruta) => `https://firebasestorage.googleapis.com/v0/b/${BUCKET}/o/${encodeURIComponent(ruta)}?alt=media`;
const ext = (u, tipo) => (u.match(/\.(jpe?g|png|webp|gif)(?:$|\?)/i)?.[1] ?? tipo?.split("/")[1] ?? "jpg").toLowerCase().replace("jpeg", "jpg");

// 1. Libros (Firestore REST, paginado).
const libros = [];
for (let pageToken = ""; ;) {
  const res = await fetch(`https://firestore.googleapis.com/v1/projects/${PROYECTO}/databases/(default)/documents/${COL}?pageSize=300${pageToken ? `&pageToken=${pageToken}` : ""}`, { headers: auth });
  if (!res.ok) throw new Error(`Firestore ${res.status} ${await res.text()}`);
  const j = await res.json();
  for (const d of j.documents ?? []) {
    const f = d.fields ?? {};
    libros.push({ id: d.name.split("/").pop(), titulo: f.titulo?.stringValue ?? "", imagen_url: f.imagen_url?.stringValue, imagen: f.imagen?.stringValue });
  }
  if (!j.nextPageToken) break;
  pageToken = j.nextPageToken;
}

const informe = [];
for (const l of libros) {
  const origen = esWp(l.imagen_url) ? l.imagen_url : esWp(l.imagen) ? l.imagen : null;
  if (!origen) { informe.push({ ...l, estado: "sin_wp" }); continue; }
  const fila = { id: l.id, titulo: l.titulo, origen };
  informe.push(fila);
  try {
    const img = await fetch(origen);
    if (!img.ok) { fila.estado = `wp_${img.status}`; continue; }
    const tipo = img.headers.get("content-type") ?? "image/jpeg";
    if (!tipo.startsWith("image/")) { fila.estado = `no_es_imagen (${tipo})`; continue; }
    const ruta = `empresas/${EID}/catalogo_web/portadas/${l.id}.${ext(origen, tipo)}`;
    fila.destino = urlPublica(ruta);
    if (modo === "simular") { fila.estado = "ok_simulado"; continue; }

    const meta = await fetch(`https://storage.googleapis.com/storage/v1/b/${BUCKET}/o/${encodeURIComponent(ruta)}`, { headers: auth });
    if (meta.status === 404) {
      const up = await fetch(`https://storage.googleapis.com/upload/storage/v1/b/${BUCKET}/o?uploadType=media&name=${encodeURIComponent(ruta)}`, {
        method: "POST",
        headers: { ...auth, "content-type": tipo },
        body: Buffer.from(await img.arrayBuffer()),
      });
      if (!up.ok) { fila.estado = `subida_${up.status}`; continue; }
    } else if (!meta.ok) { fila.estado = `storage_${meta.status}`; continue; }
    // Comprobar que la URL nueva se lee sin sesión (reglas: catalogo_web es público).
    const ver = await fetch(fila.destino, { headers: { range: "bytes=0-0" } });
    await ver.arrayBuffer().catch(() => null);
    if (!ver.ok) { fila.estado = `lectura_publica_${ver.status}`; continue; }
    fila.estado = "copiada";
    if (modo !== "aplicar") continue;

    // Solo se cambia el campo que apunta a WordPress (o está vacío): si una portada
    // ya se cambió en Fluix, no se pisa.
    const campos = { imagen_url_wp: origen };
    if (!l.imagen_url || esWp(l.imagen_url)) campos.imagen_url = fila.destino;
    if (!l.imagen || esWp(l.imagen)) campos.imagen = fila.destino;
    const mask = Object.keys(campos).map((k) => `updateMask.fieldPaths=${k}`).join("&");
    const p = await fetch(`https://firestore.googleapis.com/v1/projects/${PROYECTO}/databases/(default)/documents/${COL}/${l.id}?${mask}&currentDocument.exists=true`, {
      method: "PATCH",
      headers: { ...auth, "content-type": "application/json" },
      body: JSON.stringify({ fields: Object.fromEntries(Object.entries(campos).map(([k, v]) => [k, { stringValue: v }])) }),
    });
    fila.estado = p.ok ? "aplicada" : `firestore_${p.status}`;
  } catch (e) {
    fila.estado = `error: ${e.message}`;
  }
}

const cuenta = informe.reduce((m, f) => ((m[f.estado] = (m[f.estado] ?? 0) + 1), m), {});
const fichero = new URL(`./informe-${new Date().toISOString().slice(0, 19).replace(/:/g, "")}.json`, import.meta.url);
writeFileSync(fichero, JSON.stringify({ modo, cuenta, informe }, null, 2));
console.log(`Modo: ${modo}. Libros: ${libros.length}.`, cuenta);
for (const f of informe.filter((f) => !["sin_wp", "ok_simulado", "copiada", "aplicada"].includes(f.estado))) {
  console.log(`✗ ${f.estado}  ${f.titulo}  ${f.origen}`);
}
const malos = informe.filter((f) => f.origen && !["ok_simulado", "copiada", "aplicada"].includes(f.estado)).length;
if (malos) process.exit(1);
