// Detección de catálogos y campos en la web del cliente. Ejecutar: npm run test:catalogos
import { test } from "node:test";
import * as assert from "node:assert/strict";
import { extraerCatalogos, enlacesInternos, fusionar, urlWebValida } from "../src/esquemaCatalogos";

const LISTA = `
<section data-fluix-catalogo="motos" data-fluix-catalogo-nombre="Motos de ocasión">
  <template data-fluix-item>
    <article>
      <img data-fluix-campo="imagen_url">
      <h3 data-fluix-campo="nombre"></h3>
      <span data-fluix-campo="cilindrada" data-fluix-etiqueta="Cilindrada (cc)" data-fluix-tipo="numero"></span>
      <span data-fluix-campo="precio"></span>
      <span data-fluix-campo="estado" data-fluix-tipo="opciones" data-fluix-opciones="Nueva|Seminueva|Usada"></span>
      <span data-fluix-campo="orden"></span>
    </article>
  </template>
</section>
<div data-fluix-catalogo="servicios">
  <template data-fluix-item><p data-fluix-campo="duracion"></p></template>
</div>
<div data-fluix-blog><template data-fluix-item><h2 data-fluix-campo="titulo"></h2></template></div>
<a href="/moto.html?item=1">Ver</a> <a href="https://otra.com/x">fuera</a> <a href="foto.jpg">img</a> <a href="#top">ancla</a>`;

const DETALLE = `<main data-fluix-catalogo-detalle="motos">
  <h1 data-fluix-campo="nombre"></h1><p data-fluix-campo="descripcion"></p>
  <a data-fluix-campo="ficha_pdf">Ficha</a></main>`;

test("detecta cada catálogo con sus campos, etiquetas y tipos", () => {
  const r = extraerCatalogos(LISTA);
  assert.deepEqual([...r.keys()], ["motos", "servicios"]);
  const motos = r.get("motos")!;
  assert.equal(motos.nombre, "Motos de ocasión");
  assert.deepEqual(motos.campos.map((c) => `${c.clave}:${c.tipo}`),
    ["imagen_url:imagen", "nombre:texto", "cilindrada:numero", "precio:precio", "estado:opciones"]);
  assert.equal(motos.campos[2].etiqueta, "Cilindrada (cc)");
  assert.deepEqual(motos.campos[4].opciones, ["Nueva", "Seminueva", "Usada"]);
  // «orden» es de Fluix y el «titulo» del blog no es del catálogo
  assert.ok(!motos.campos.some((c) => c.clave === "orden" || c.clave === "titulo"));
});

test("la ficha de detalle añade campos al mismo catálogo y se rellena el nombre", () => {
  const cats = fusionar([
    { url: "https://web.es/", catalogos: extraerCatalogos(LISTA) },
    { url: "https://web.es/moto.html", catalogos: extraerCatalogos(DETALLE) },
  ]);
  const motos = cats.find((c) => c.id === "motos")!;
  assert.ok(motos.campos.some((c) => c.clave === "descripcion" && c.tipo === "texto_largo"));
  assert.ok(motos.campos.some((c) => c.clave === "ficha_pdf" && c.tipo === "enlace"));
  assert.equal(motos.paginas.length, 2);
  const serv = cats.find((c) => c.id === "servicios")!;
  assert.equal(serv.nombre, "Servicios");
  assert.equal(serv.campos[0].clave, "nombre"); // añadido aunque la web no lo muestre
});

test("catálogo sin nombre → general; HTML mal cerrado no rompe", () => {
  const r = extraerCatalogos(`<div data-fluix-catalogo><template data-fluix-item><p data-fluix-campo="Talla<x>"><span></div><p data-fluix-campo="fuera">`);
  assert.deepEqual([...r.keys()], ["general"]);
  assert.deepEqual(r.get("general")!.campos.map((c) => c.clave), ["tallax"]);
});

test("solo enlaces internos de páginas", () => {
  assert.deepEqual(enlacesInternos(LISTA, new URL("https://web.es/")), ["https://web.es/moto.html"]);
});

test("solo se escanean dominios públicos", () => {
  assert.equal(urlWebValida("tabernajuanita.es")?.toString(), "https://tabernajuanita.es/");
  for (const mal of ["http://localhost/x", "http://169.254.169.254/", "ftp://web.es", "https://web.es:8080", "metadata.google.internal", "intranet"]) {
    assert.equal(urlWebValida(mal), null, mal);
  }
});
