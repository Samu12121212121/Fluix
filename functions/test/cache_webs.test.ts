// Contrato de caché de las webs (un fichero por web, con SU formato):
//   Acentuarte → cache/<EID>/catalogo-data.js (window._AC_CAT_CACHE) y autores-data.js (window._AC_AUT_CACHE)
//   Nazarí     → cache/catalogo-data.js (var LIBROS + window._NAZ_CAT_CACHE) en la raíz de cache/
// Reproduce el fallo de diciembre: cache/<EID de Acentuarte>/ tenía formato de Nazarí.
// Necesita los emuladores de Firestore y Storage:
//   firebase emulators:exec --only firestore,storage --project demo-fluix "cd functions && npm run test:cache"
import { test, before, beforeEach } from "node:test";
import * as assert from "node:assert/strict";
import * as admin from "firebase-admin";

const HAY_EMULADOR = !!process.env.FIRESTORE_EMULATOR_HOST && !!process.env.FIREBASE_STORAGE_EMULATOR_HOST;
const ACENTUARTE = "pU4wGaElcyoDR5dA0YNO";
const NAZARI = "0PoomHYDUJf5w8tDFRLhFi9iURF3";
const BUCKET = "planeaapp-4bea4.firebasestorage.app";

if (HAY_EMULADOR && !admin.apps.length) admin.initializeApp({ projectId: "demo-fluix" });

let ac: typeof import("../src/acentuarteCache");
let naz: typeof import("../src/nazariCache");

before(async () => {
  if (!HAY_EMULADOR) return;
  ac = await import("../src/acentuarteCache");
  naz = await import("../src/nazariCache");
});

beforeEach(async () => {
  if (!HAY_EMULADOR) return;
  await fetch(
    `http://${process.env.FIRESTORE_EMULATOR_HOST}/emulator/v1/projects/demo-fluix/databases/(default)/documents`,
    { method: "DELETE" },
  );
});

const opts = { skip: !HAY_EMULADOR };

async function leer(ruta: string): Promise<string> {
  const [buf] = await admin.storage().bucket(BUCKET).file(ruta).download();
  return buf.toString("utf8");
}

/** Ejecuta el JS de caché como lo haría el navegador y devuelve `window`. */
function evaluar(js: string): Record<string, any> {
  const window: Record<string, any> = {};
  new Function("window", js)(window);
  return window;
}

test("Acentuarte: catálogo en cache/<EID>/ con su formato y sinopsis = descripción", opts, async () => {
  const col = admin.firestore().collection(`empresas/${ACENTUARTE}/catalogo_web`);
  const desc = "Primer párrafo con _cursiva_ y **negrita**.\nSegundo párrafo.";
  await col.doc("b").set({ titulo: "B", orden: 2, descripcion: desc, sinopsis: "vieja", campo_isbn: "978-84-0000-000-1" });
  await col.doc("a").set({ titulo: "A", orden: 1, descripcion: "Otra" });
  await col.doc("x").set({ titulo: "Oculto", orden: 0, activo: false });

  assert.equal(await ac.regenerarCatalogoAcentuarte(), 2);

  const js = await leer(`cache/${ACENTUARTE}/catalogo-data.js`);
  assert.doesNotMatch(js, /var LIBROS|_NAZ_/, "no debe llevar el formato de Nazarí");
  const w = evaluar(js);
  const docs = w._AC_CAT_CACHE.docs;
  assert.deepEqual(docs.map((d: any) => d.id), ["a", "b"], "orden de Fluix y sin inactivos");
  assert.equal(docs[1].descripcion, desc);
  assert.equal(docs[1].sinopsis, desc, "el fichero sale ya con la sinopsis nueva");
  assert.equal(docs[1].campo_isbn, "978-84-0000-000-1");

  const enBd = (await col.doc("b").get()).data()!;
  assert.equal(enBd.sinopsis, desc, "sinopsis copiada en Firestore");
  // Segunda pasada: ya no hay nada pendiente (sin bucle con el trigger).
  assert.equal(await ac.sincronizarSinopsis((await col.get()).docs), 0);
});

test("Acentuarte: autores en cache/<EID>/autores-data.js con el orden de Fluix", opts, async () => {
  const emp = admin.firestore().doc(`empresas/${ACENTUARTE}`);
  await emp.collection("autores").doc("p").set({ nombre: "Pepa" });
  await emp.collection("autores").doc("z").set({ nombre: "Zoe", eliminado: true });
  await emp.collection("configuracion").doc("orden_autores").set({ ids: ["p"] });

  assert.equal(await ac.regenerarAutoresAcentuarte(), 1);
  const w = evaluar(await leer(`cache/${ACENTUARTE}/autores-data.js`));
  assert.deepEqual(w._AC_AUT_CACHE.orden, ["p"]);
  assert.equal(w._AC_AUT_CACHE.docs[0].nombre, "Pepa");
  assert.equal(w._NAZ_AUT_CACHE, undefined);
});

test("Nazarí: catálogo en la raíz de cache/ (no en cache/<EID>/)", opts, async () => {
  await admin.firestore().doc(`empresas/${NAZARI}/catalogo_web/l1`).set({ titulo: "Libro", orden: 1 });
  assert.equal(await naz.regenerarCatalogo(), 1);
  const w = evaluar(await leer("cache/catalogo-data.js"));
  assert.equal(w._NAZ_CAT_CACHE.docs[0].titulo, "Libro");
  const [existe] = await admin.storage().bucket(BUCKET).file(`cache/${NAZARI}/catalogo-data.js`).exists();
  assert.equal(existe, false);
});
