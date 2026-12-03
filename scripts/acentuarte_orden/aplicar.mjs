// Aplica en Firestore el orden del catálogo de Acentuarte tomado de
// editorialacentuarte.es/catalogo (WooCommerce). Solo toca el campo `orden`
// de documentos que ya existen. Lo ejecuta el workflow «Acentuarte — orden».
import { readFileSync } from "node:fs";

const PROYECTO = "planeaapp-4bea4";
const RUTA = "empresas/pU4wGaElcyoDR5dA0YNO/catalogo_web";
const lista = JSON.parse(readFileSync(new URL("./orden.json", import.meta.url)));

const token = process.env.FIREBASE_TOKEN;
if (!token) throw new Error("Falta FIREBASE_TOKEN");
const ids = new Set(lista.map((l) => l.id));
if (ids.size !== lista.length || lista.some((l) => !Number.isInteger(l.orden))) {
  throw new Error("orden.json no es válido");
}

// Token de acceso a partir del refresh token de firebase-tools (cliente OAuth público de la CLI).
const r = await fetch("https://oauth2.googleapis.com/token", {
  method: "POST",
  headers: { "content-type": "application/x-www-form-urlencoded" },
  body: new URLSearchParams({
    grant_type: "refresh_token",
    refresh_token: token,
    client_id: "563584335869-fgrhgmd47bqnekij5i8b5pr03ho849e6.apps.googleusercontent.com",
    client_secret: "j9iVZfS8kkCEFUPaAeJV0sAi",
  }),
});
if (!r.ok) throw new Error(`OAuth ${r.status}`);
const { access_token } = await r.json();

let ok = 0;
for (const { id, orden, titulo } of lista) {
  const url = `https://firestore.googleapis.com/v1/projects/${PROYECTO}/databases/(default)/documents/${RUTA}/${id}` +
    "?updateMask.fieldPaths=orden&currentDocument.exists=true";
  const res = await fetch(url, {
    method: "PATCH",
    headers: { authorization: `Bearer ${access_token}`, "content-type": "application/json" },
    body: JSON.stringify({ fields: { orden: { integerValue: String(orden) } } }),
  });
  if (!res.ok) { console.error(`✗ ${orden} ${titulo}: ${res.status} ${await res.text()}`); continue; }
  ok++;
}
console.log(`Orden aplicado a ${ok}/${lista.length} libros`);

// La caché de la web se regenera con cada escritura y puede leer el catálogo a
// mitad de la tanda: cuando todo está escrito, se fuerza una última regeneración.
await new Promise((res) => setTimeout(res, 20000));
const ult = lista[lista.length - 1];
const tick = await fetch(
  `https://firestore.googleapis.com/v1/projects/${PROYECTO}/databases/(default)/documents/${RUTA}/${ult.id}` +
    "?updateMask.fieldPaths=_cache_tick&currentDocument.exists=true",
  {
    method: "PATCH",
    headers: { authorization: `Bearer ${access_token}`, "content-type": "application/json" },
    body: JSON.stringify({ fields: { _cache_tick: { integerValue: String(Date.now()) } } }),
  },
);
console.log(`Regeneración final de la caché: ${tick.status}`);
if (ok !== lista.length) process.exit(1);
