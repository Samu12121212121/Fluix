# Webs de clientes conectadas a Fluix — Mapa técnico

> **Para qué sirve:** describe cómo están construidas y cómo se conectan a Fluix las cuatro
> webs de clientes que viven en el repositorio `webs-empresa`, y las compara con lo que
> decía la documentación (`ARQUITECTURA_FLUIX.md`, §7.15 y §14.2).
>
> | Dato | Valor |
> |---|---|
> | Fecha del análisis | 2026-12-01 |
> | Origen | Repo `webs-empresa`, commit `f48ce14` (carpetas `nazari/`, `acentuarte/`, `catapan/`, `taberna_juanita/`) |
> | Backend contrastado | Repo `fluix`, rama `main`, commit `0a0d3f75` |
> | Referencia (web «por defecto») | **Nazarí** (`nazari/`) |
>
> **Leyenda:** ✅ coincide con la doc · ⚠️ hallazgo (desfase, riesgo o deuda) · *(no verificado)*
> = deducido sin poder comprobarlo en ejecución (no se ha desplegado ni abierto ninguna web).
> Todo lo demás se comprobó leyendo el código de las webs y el de Fluix.

---

## 1. Resumen en una pantalla

| | **Nazarí** (referencia) | **Acentuarte** | **Taberna Juanita** (Dama Juana) | **Catapan** |
|---|---|---|---|---|
| Sector | Editorial (libros, tienda online, ebooks) | Editorial de servicios (catálogo, sin venta) | Restaurante (carta, reservas) | Panadería (catálogo, pedidos) |
| Tamaño | 1.477 ficheros: 24 HTML + 347 fichas `libro/*/index.html` | 20 HTML | 10 HTML | 11 HTML |
| Empresa Fluix (`empresaId`) | `0PoomHY…URF3` | `pU4wGaE…YNO` | `AP6JV9b…vWM2` | **ninguna** (no usa Firestore) |
| Cómo habla con Fluix | `fluix.js` + Firestore directo + **JS estáticos de Storage** + 3 Cloud Functions | `fluix.js` + Firestore directo | SDK `_sdk_tmp.js` (copia antigua del Fluix Web SDK) + Firestore directo | **Solo Cloud Functions** (`fetch`) |
| Lectura de contenido | Caché JS (`cache/*.js`) → fallback Firestore | Firestore en vivo (sin caché) | Firestore en vivo (`onSnapshot`) | CF `catapanGetCatalogo` → fallback a catálogo estático |
| Escritura desde el visitante | Contacto, manuscritos (+Storage), visitas, pedidos (vía CF/Stripe) | Contacto | Reservas, visitas, valoraciones (SDK) | Pedido (vía CF) |
| Auth del visitante | Ninguna (anónimo sin sesión) | Ninguna | **Anónima** (`signInAnonymously`) | Ninguna |
| Analítica de visitas | ✅ `tracking.js` → `estadisticas/*` | ❌ | ✅ (SDK) | ❌ |
| Carrito / pago | ✅ carrito + **Stripe Checkout** (CF) + ebooks | ❌ (enlaza a `editorialacentuarte.es`) | ❌ | Carrito + pedido **sin pago online** |
| ¿Existe la CF que usa? | ✅ las 3 existen | n/a | n/a | ⚠️ **ninguna de las 3 existe en `fluix`** |

---

## 2. Qué decía la documentación y qué hay realmente

La documentación (`ARQUITECTURA_FLUIX.md` §7.15, §14.2) afirmaba:

| # | Afirmación de la doc | Resultado | Detalle |
|---|---|---|---|
| 1 | Los scripts de `web/`, `public_web_visor/` y `wordpress-integration/` leen Firestore con lectura pública | ⚠️ **Parcial** | Las 4 webs reales no usan esos scripts. Nazarí y Acentuarte usan su propio `fluix.js`; Taberna usa una copia del SDK generado desde la app; Catapan no lee Firestore. Ver §3. |
| 2 | Las webs son «WordPress/Hostinger» | ⚠️ **Falso para las 4** | Son HTML/JS **estático** subido a Hostinger. Nazarí fue WordPress y se migró (`scripts/nazari/master.json`, `migrar_imagenes.js`), pero ya no lo es. |
| 3 | Las CFs de caché (`nazariCache`, `acentuarteCache`) regeneran JS estáticos en Storage `cache/*.js` | ✅ **Nazarí**, ⚠️ **Acentuarte** | Nazarí consume 5 de los 6 ficheros que genera (§4.3). Acentuarte **no** carga `acentuarte-data.js`: lee Firestore directo. |
| 4 | Analítica de visitas con la CF `registrarVisita` | ⚠️ **Falso en la práctica** | Ninguna web llama a `registrarVisita`. Nazarí (`tracking.js`) y Taberna (SDK) escriben **directamente** en `estadisticas/*`. |
| 5 | `generarSitemap`, `ogProxy`, `getBlogEntry`, `getBlogLista` sirven SEO/blog | ⚠️ **Solo `ogProxy`** | Nazarí usa `ogProxy` (compartir entradas del blog). Nadie llama a `generarSitemap`, `getBlogEntry` ni `getBlogLista`: el `sitemap.xml` de Nazarí es un fichero estático. |
| 6 | Variantes por cliente «Dama Juana, Guadalajara, Fluixtech» | ⚠️ **Incompleto** | Taberna Juanita **es** Dama Juana (contacto `damajuanaguadalajara@…`). **Acentuarte, Catapan y Nazarí no figuraban** como webs en §14.2. Catapan no aparecía en toda la doc. |
| 7 | Formulario de contacto + mensajes de contacto | ✅ | Nazarí, Acentuarte y (vía SDK) Taberna escriben en `contacto_web`. Catapan **no**: su pedido va a una CF. |
| 8 | Checkout Stripe de Nazarí (`crearCheckoutNazari`, ebooks) | ✅ | `cart.js` llama a `crearCheckoutNazari`; `descarga.html` a `verificarDescargaEbook`. Ambas existen en `nazariEbooks.ts`. |
| 9 | Backend con clientes hardcodeados | ✅ y ampliado | Los IDs de empresa también están **hardcodeados en las webs** (§6) y Catapan depende de 3 CFs que no existen. |

---

## 3. Mecanismos de conexión (la «pieza común»)

Hay **tres** formas distintas de conectar una web a Fluix. Cada web usa una:

### 3.1 `fluix.js` — conector propio (Nazarí y Acentuarte)
* Fichero idéntico en ambas webs salvo el `EID` (y un BOM al inicio). Cabecera: «Conector central
  Editorial Nazarí ↔ Fluix CRM v1.0». Inicializa Firebase (compat) y expone `window.Fluix`
  (`cargar`, `cargarUno`, `escuchar`, `guardar`, `normalizar`, `mdToHtml`, `db`, `EID`…).
* **Atributos HTML** `data-fluix-seccion`, `-limite`, `-orden`, `-dir`, `-filtro`, `-estado`,
  `-tipo` y el legacy `data-fluix-agenda`. En la práctica **solo `eventos.html` de Nazarí** los usa
  (7 apariciones); el resto de páginas llaman a Firestore o a la caché por código.
* **Normalización** de campos entre la app y la web: `imagen`↔`imagen_url`, `nombre`→`titulo`,
  `campo_autor`→`autor`, `categoria`→`genero` (primer valor), `stripe_link`→`payment_link`,
  `descripcion`→`descripcionLarga`, tipo de evento en minúsculas → capitalizado.
* **Filtros fijos por colección:** `libros`/`catalogo_web` → `activo == true`; `blog` →
  `publicada == true`; `seleccion_nazari` → `activo == true`; todo registro con `eliminado == true`
  se descarta (soft-delete de la app).
* ⚠️ **Es una copia por cliente**, con el ID incrustado: añadir una web nueva implica copiar y editar el fichero.
  Además es un tercer script «genérico» que convive con `web/fluix-embed.js` y `fluix_script_universal.js`.

### 3.2 Fluix Web SDK generado desde la app (Taberna Juanita)
* `taberna_juanita/_sdk_tmp.js` es el SDK que genera `lib/services/contenido_web_service.dart`
  (`_fluixWebSdk`, con `__EMPRESA__` sustituido por `AP6JV9b…`). Es lo que la app despliega en
  Storage como `empresas/{id}/fluix-sdk.js` (método `desplegarScript`, cacheado por hash en
  `config_web/script_version`).
* **Detecta atributos HTML** (`detect(...)`): `data-fluix-agenda`, `-agenda-detalle`, `-catalogo`,
  `-catalogo-detalle`, `-blog`, `-blog-post`, `-carta`, `-menu-semanal`, `-resenas`, `-contacto`,
  `-autores`, `-seleccion-nazari`, `-libro-del-mes`, `-seccion` (+ `<template data-fluix-plantilla>`),
  `-push`. Lee `eventos`, `catalogo_web`, `blog`, `carta_web`, `menu_semanal`, `valoraciones`,
  `autores`, `seleccion_nazari`, `contenido_web/{id}`; escribe `contacto_web`, `suscriptores_web`,
  `estadisticas/*` y un ping `config_web/sdk_status`.
* ⚠️ **La copia de Taberna está desfasada.** Comparada con el `_fluixWebSdk` actual hay ~257
  líneas de diferencia: usa una app Firebase con nombre (`FluixApp`) en vez de la por defecto, y le
  faltan, entre otras, el soporte de `categorias[]` y de campos tipo lista y (probablemente) la
  navegación entre eventos. Para actualizarla basta con volver a cargar el `fluix-sdk.js` que ya despliega la app.
* ⚠️ El fichero se llama `_sdk_tmp.js` (temporal) y es el único que carga `index.html`. Las demás
  páginas (carta, galería, reservas, menú) **no** usan el SDK: tienen su propio código inline.

### 3.3 Solo Cloud Functions (Catapan)
* Sin SDK de Firebase. Tres `fetch` a `https://europe-west1-planeaapp-4bea4.cloudfunctions.net/`:
  * `catapanWebConfig` (GET) → imagen del hero (`{ok, imagen_url}`) — `js/main1.js`.
  * `catapanGetCatalogo` (GET) → `{ok, productos[]}` — `js/catalogo1.js`; mapea `nombre`,
    `categoria_web`, `precio_texto`/`precio`, `imagen_url`, `sin_gluten`, `temporada`, `novedad`,
    `destacado`, `emoji`.
  * `catapanPedidoWeb` (POST) → envía el pedido — `js/pedido1.js` (`FLUIX_ENABLED = true`).
* ⚠️ **Ninguna de las 3 existe en `functions/src` de Fluix** (búsqueda en todo el repo: solo
  aparece «catapan» en dos JSON de datos). La web degrada con elegancia (catálogo estático de 62
  productos y portada por defecto), pero **el pedido fallaría** («Error al enviar… llámanos»).
  Hay que confirmar si están desplegadas desde otro sitio o si falta subir su código.

---

## 4. Nazarí (web de referencia) — detalle

### 4.1 Estructura (24 HTML en la raíz)
| Grupo | Páginas |
|---|---|
| Tienda | `index`, `catalogo`, `libro`, `autores`, `autor`, `conocenos` |
| Agenda | `eventos`, `evento` (dinámica) + 4 `evento-*.html` ⚠️ **vacías (0 bytes)** |
| Revista | `blog`, `blog-post`, `entrevistas` (⚠️ **vacío, 0 bytes**; el sitemap anuncia `/entrevistas/`) |
| Cliente | `contacto`, `manuscritos`, `gracias`, `descarga` |
| Legal | `politica-privacidad`, `terminos-condiciones`, `desistimiento` |
| Herramientas internas | `importar_eventos`, `importar_entrevistas` (⚠️ publicadas junto a la web, escriben en Firestore) |
| SEO / IA | `sitemap.xml` (356 URLs, estático), `robots.txt` (permite GPTBot/ClaudeBot…, `ai-train=no`), `llms.txt`, `index.md`, `.well-known/mcp/server-card.json` |

* **347 fichas estáticas** `libro/{slug}/index.html` (≈10 KB, con `Book`/`Offer`/`Organization`
  en JSON-LD, sin JavaScript) para SEO; coinciden con las 347 entradas de `libros-data.js`.
  ⚠️ No se encontró el generador en `webs-empresa` ni en `fluix` (se regeneran a mano o con una
  herramienta externa): si cambian precio o sinopsis en la app, la ficha estática queda obsoleta.
  La CF `ogProxy` ya construye URLs `/libro/{slug}/` para compartir.
* `la-muerte-como-pretexto/` — página oculta (`noindex`) con el «final alternativo» exclusivo de un libro.
* `public_html/blog-post.html` — copia **divergente** de `blog-post.html` (73 líneas de diferencia;
  los «✓» aparecen como «?» por un problema de codificación). Parece una copia de subida a Hostinger.

### 4.2 Colecciones de Firestore que toca la web
Lectura: `catalogo_web`, `libros`, `autores`, `blog`, `blog_categorias`, `eventos`,
`seleccion_nazari`, `configuracion/{pack_seleccion, web_version}`.
Escritura: `contacto_web` (contacto **y** manuscritos), `estadisticas/{visitas_YYYY-MM-DD, trafico_web, trafico_web/historico_diario/*}`.
Storage: `manuscritos/{ts}_{nombre}.{ext}` (subida de manuscritos).

### 4.3 Caché estática (el mecanismo clave) — rediseñada el 2026-12-01
**Objetivo:** la web de Nazarí tiene mucho tráfico y **no debe leer Firestore**. Cada cambio hecho
en Fluix se refleja al instante para cualquier visitante nuevo, sin coste de lecturas.

> ⚠️ **Hallazgo crítico (2026-12-01).** La web pedía los ficheros a
> `https://storage.googleapis.com/<bucket>/cache/<f>.js`, que devuelve **403 AccessDenied** a cualquier visitante
> anónimo (los objetos no son públicos por IAM). Los ficheros **existen y estaban al día**, pero la web no podía
> descargarlos y caía siempre a Firestore (por eso «la caché» no ahorraba nada). Se piden ahora por la API de
> Firebase Storage, que responde 200 de forma anónima (las reglas de `storage.rules` permiten `read` en
> `cache/**`), admite `ETag` (304) y sirve JavaScript:
> `https://firebasestorage.googleapis.com/v0/b/<bucket>/o/cache%2F<f>.js?alt=media`.
> Medido desde fuera de la web real; conviene confirmarlo con F12 → Red en editorialnazari.com.

**Datos reales en Fluix (2026-12-01):** 347 libros (`catalogo_web`), 255 autores publicados (de 256), 237 eventos
publicados (de 255: 18 con `activo=false` y 16 eliminados) y 1.255 entradas de blog publicadas (de 1.343:
28 eliminadas, 16 borradores, resto no publicadas). `blog_categorias` está **vacía**. La caché de producción
coincidía exactamente con esas cifras. El `blog-data.js` de producción pesaba **8,1 MB** (texto completo de
todas las entradas); el índice ligero nuevo pesa 2,1 MB (288 KB gzip).

**Flujo:**
```
Fluix edita un documento → trigger de Firestore (functions/src/nazariCache.ts)
  → espera 2,5 s por si hay más cambios (agrupa ráfagas en UNA regeneración)
  → lee la colección una vez → sube cache/*.js a Storage (gzip, Cache-Control: no-cache)
Visitante → la página descarga cache/*.js (el navegador revalida: 304 si no cambió) → 0 lecturas
```
* **Frescura:** `Cache-Control: public, no-cache, max-age=0, must-revalidate`. Antes era `max-age=86400`
  (24 h) con URL fija (`?v=20261124` a mano): un cambio podía tardar un día en verse.
* **Agrupación de cambios (`coalescer`)**: cada trigger anota una «ficha» en
  `empresas/{id}/cache_estado/{nombre}`, espera `DEBOUNCE_MS = 2500` y solo regenera si nadie anotó una
  ficha posterior. Si la coordinación falla, regenera directamente (nunca se queda sin actualizar).
  Ej.: reordenar 300 libros = 300 eventos → 1 regeneración (probado con 50 simultáneos).
* **Un solo productor:** solo la Cloud Function. La app ya no publica caché
  (`ContenidoWebService.publicarCacheWeb` desactivada: leía 3 colecciones enteras desde el móvil en cada
  edición y escribía en otra ruta, `cache/{empresaId}/…`, que ninguna web usaba).

| Fichero (`…/cache/`) | Globales que define | Se regenera al cambiar | Lo cargan |
|---|---|---|---|
| `catalogo-data.js` | `LIBROS`, `_NAZ_CAT_CACHE{docs,ts}` | `catalogo_web` | index, catalogo, libro, conocenos, autores, autor, evento, (carrito/buscador a demanda) |
| `autores-data.js` | `AUTORES`, `_NAZ_AUT_CACHE{docs,ts}` | `autores`, `configuracion/orden_autores` | index, autores, libro, conocenos, autor, evento |
| `eventos-data.js` | `EVENTOS`, `_NAZ_EVT_CACHE{docs,ts}` | `eventos` | index, eventos, evento |
| `seleccion-data.js` | `_NAZ_SEL_CACHE{t,docs,pack}` | `seleccion_nazari`, `configuracion/pack_seleccion` | index, catalogo |
| `pago-config.js` | `PAGO_CONFIG` | `configuracion/pagos` | gracias |
| `blog-data.js` | `BLOG_POSTS` (**índice ligero, sin texto**), `BLOG_CATEGORIAS`, `_NAZ_BLOG_CACHE` | `blog`, `blog_categorias` | blog, autor, autores, buscador (a demanda) |
| `blog-recientes.js` | `_NAZ_BLOG_RECIENTES` (12), `_NAZ_BLOG_CATEGORIAS` | ídem | blog-post |
| `blog/<slug>.js` | `_NAZ_POSTS[<slug>]` (**entrada completa**) | solo esa entrada | blog-post |

* **El blog tiene 1.255 entradas publicadas (~8 MB de texto).** Por eso no cabe en un solo fichero: el listado
  va en un índice ligero (se descarta todo campo > 1.500 caracteres) y el texto en **un fichero por
  entrada**. Antes `blog.html` leía todas las entradas completas (1.343 documentos) en cada visita.
* **Formato único.** Antes la función generaba `var AUTORES`/`var EVENTOS` pero las páginas buscaban
  `window._NAZ_AUT_CACHE`/`_NAZ_EVT_CACHE` (formato de la app): **nunca coincidían** y esas páginas caían
  siempre a Firestore. Ahora cada fichero define las dos formas. Los eventos salen ya normalizados como
  `Fluix.normalizar` (fecha `YYYY-MM-DD` en hora de Madrid, `tipo` capitalizado, `descripcionLarga`).
* **Libros sin campo `orden`** entran en la caché (al final, por título).

**En la web (`nazari/`):**
* `cache.js` (nuevo) es el único punto de acceso: `NazCache.libros()/autores()/eventos()/seleccion()/blog()/
  recientes()`, `NazCache.post(slug)`, `NazCache.cargar(fichero)`, `blogSnap()`, `catalogoSnap()`.
* **Regla:** primero la caché; Firestore **solo si la caché no existe** (antes del primer despliegue, o si
  Storage falla). Probado: con la caché disponible las 10 páginas principales hacen **0 lecturas**; sin ella
  siguen funcionando leyendo Firestore.
* `fluix.js` (de Nazarí) es ahora *cache-first*: `cargar('eventos'|'autores'|'libros'|'catalogo_web')` y
  `cargarUno()` responden desde la caché; si un id no está (p. ej. recién creado, la caché tarda ~3 s) hace
  1 lectura.
* Se eliminaron los «refrescos desde Firestore» de `index`, `autores` y `conocenos` (las cifras salen de
  `LIBROS`/`AUTORES`), la lectura del blog completo en `blog`, `autor` y `autores`, la doble lectura de
  `eventos`, las 3 colecciones del buscador (`script.js`) y las lecturas de catálogo de `cart.js`/`ventas.js`.
* `tracking.js`: una visita por página y sesión (antes 3 escrituras por cada carga).
* El buscador ya no distingue tildes («fenix» encuentra «Fénix»).

**Lecturas que quedan (conscientemente):** `contacto_web`/`manuscritos` (escritura), `estadisticas` (3 escrituras
por página y sesión), y en `blog-post` el libro/autor enlazado (≤ 2 documentos) si la caché de catálogo no está
cargada en esa página.

**Despliegue (orden):**
0. (Una vez) Nada que hacer en Storage: las reglas ya permiten leer `cache/**`. Ojo: **no** hace falta hacer los
   objetos públicos; la web usa la API de Firebase Storage.
1. `firebase deploy --only functions:onAcentuarteCatalogoCambio,functions:onAcentuarteAutoresCambio,functions:onAcentuarteOrdenAutoresCambio,functions:regenerarCacheAcentuarte,functions:onCatalogoWebCambio,functions:onAutoresCambio,functions:onOrdenAutoresCambio,functions:onBlogCambio,functions:onBlogCategoriasCambio,functions:onEventosCambio,functions:onSeleccionCambio,functions:onPackSeleccionCambio,functions:onPagosConfigCambio,functions:regenerarCacheNazari` (o la acción manual *deploy-functions*). Nueva: `onBlogCategoriasCambio`.
2. Generar todos los ficheros una vez: `…/regenerarCacheNazari?key=<CACHE_REGEN_KEY>&posts=1` y `…/regenerarCacheAcentuarte?key=<CACHE_REGEN_KEY>`
   (`posts=1` crea además los ~1.255 ficheros `blog/<slug>.js`; puede tardar uno o dos minutos; la función admite hasta 540 s).
3. Subir la web de Nazarí a Hostinger (hasta entonces sigue funcionando como antes).
4. Comprobar: cambiar algo en Fluix y recargar la web → debe verse en ~3 s.
Si se sube la web **antes** que las funciones, no se rompe nada: usa Firestore como antes.

### 4.4 Flujo de compra (Stripe) y ebooks
1. `cart.js` guarda el carrito en `localStorage` (`nazari_cart`), valida que cada línea tenga
   `catalogo_id` y pide email, teléfono y zona de envío.
2. `POST …/crearCheckoutNazari` con `{email, telefono, zona, items[]}` (3 llamadas en `cart.js`:
   carrito, compra directa, pack). Devuelve la URL de Stripe Checkout; se guarda copia del carrito
   en `sessionStorage` por si se cancela.
3. Stripe → `stripeWebhookNazari` → `onPedidoNazariPagado`/`onNuevoPedidoWeb*` (pedidos en
   `pedidos_web_nazari`, emails, resumen; según §10.4 de `ARQUITECTURA_FLUIX.md`, no re-verificado aquí).
4. `gracias.html` muestra la confirmación (y el Bizum de `pago-config.js`). Los ebooks se descargan en
   `descarga.html?token=…` verificando con `verificarDescargaEbook`.
5. Camino legacy: `ventas.js` abre un `payment_link` de Stripe si el producto lo trae.
* Envío gratis > 30 €, WhatsApp flotante (+34 620 32 75 27) y buscador global en `script.js`.

### 4.5 Analítica
`tracking.js` incrementa `estadisticas/visitas_YYYY-MM-DD`, `estadisticas/trafico_web` y
`…/historico_diario/{fecha}` (con `paginas.{página}`) **sin autenticación** — consistente con las
reglas actuales (`allow write: if true` en esas rutas). Lo lee la pestaña *Analytics web* de la app.
No usa la CF `registrarVisita`.

### 4.6 Observaciones sobre Nazarí
* ⚠️ `firebase-config.js` y `fluix.js` **duplican** la configuración y el `EMPRESA_ID`; el comentario
  de `firebase-config.js` aún habla de un `SECCION_CATALOGO_ID` vacío (resto de una arquitectura anterior).
* ⚠️ Mezcla SDK Firebase **9.23.0** (index, libro, eventos, blog…) y **10.12.2** (catalogo, contacto,
  manuscritos, gracias). Funciona, pero conviene unificar.
* ⚠️ `entrevistas.html` está vacío y `sitemap.xml` apunta a rutas limpias (`/catalogo/`, `/blog/`,
  `/entrevistas/`) que no coinciden con los ficheros `.html` publicados *(no verificado cómo reescribe Hostinger)*.

---

## 5. Diferencias entre las webs (respecto a Nazarí)

### 5.1 Acentuarte
* **Misma base que Nazarí** (`fluix.js` idéntico salvo el ID). Datos reales a 2026-12-01: **135 libros y 67
  autores** en Fluix (`catalogo_web` / `autores`), todos publicados.
* **Caché estática desde 2026-12-01** (antes leía `catalogo_web` en vivo con `onSnapshot` en cada visita y el
  `acentuarte-data.js` del backend no lo usaba nadie). Ver §5.1.1.
* **Sin tienda ni analítica:** no hay carrito, Stripe ni `tracking.js`. Cada libro enlaza a
  `editorialacentuarte.es` (WooCommerce/WordPress externo, no gestionado desde Fluix).
* **Contenido propio de Fluix:** libros (`catalogo_web`, con `es_libro_del_mes` y `es_mas_vendido`
  que pueblan la portada: 3 por sección), autores y su orden (`configuracion/orden_autores`).
  Contacto → `contacto_web` con `origen: 'web_acentuarte'`.
* **Páginas de libro duplicadas:** `libro.html` (dinámica) **y** 12 `libro-*.html` estáticas; desde 2026-12-09
  las estáticas cargan `ficha-estatica.js`, que redirige a `libro.html?id=…` si el libro está en Fluix.
* **Libros institucionales (2026-12-09):** en el editor del catálogo (`BloqueLibroInstitucional`,
  `lib/features/dashboard/widgets/`) se guardan `institucional`, `campo_institucion`, `paginas_muestra`
  (URLs en orden, Storage `empresas/<id>/catalogo_web/muestra/`) y `contraportada_url`. `libro.html` monta con
  ellos un libro 3D que se hojea (`libro-3d.js`): portada = `imagen_url`. Sin precio ni tienda; autoría = institución.
* ⚠️ **Código muerto de una versión anterior (SPA):** `app.js` (con textos de servicios/contacto
  embebidos), `data.json` (42 KB con libros y autores) y `firebase-catalog.js` **no los carga ningún HTML**.
  `acentuarte-catalog.js?v=11` es la versión activa (cabecera «v8 2026-11-28»; el sufijo de
  versión de la URL y el de la cabecera no coinciden).
* Sin `descarga`/`gracias`/`manuscritos`; menos páginas: `servicios`, `conocenos`, `contacto`,
  `politica-privacidad` (solo política de privacidad, **sin** cookies/aviso legal propios).
* Datos de contacto: `info@editorialacentuarte.es` y **el mismo teléfono que Nazarí** (620 32 75 27).

#### 5.1.1 Caché de Acentuarte y fallos de datos encontrados con los datos reales
* **Ficheros** (`functions/src/acentuarteCache.ts`, helpers en `cacheComun.ts`), en `cache/<EID>/`:
  `catalogo-data.js` → `window._AC_CAT_CACHE = {docs, ts}` y `autores-data.js` → `window._AC_AUT_CACHE =
  {docs, orden, ts}` (`orden` = ids de `configuracion/orden_autores`, para que la web no lea ese documento).
  Se guardan los documentos **completos** (antes se generaba una versión recortada, `window.__DATA__`, que
  perdía `isbn13`, `formato`, `autores[]`… y emparejaba autor–libro por nombre exacto).
  450 KB (65 KB gzip) + 242 KB (39 KB gzip). Triggers: `catalogo_web`, `autores`, `configuracion/orden_autores`;
  HTTP `regenerarCacheAcentuarte?key=…`. `onAcentuarteBlogCambio` queda como función vacía (la web no tiene blog).
* **Web:** `acentuarte-utils.js` (`AcCache`, `AcUtil`) lee primero la caché; Firestore solo si no existe. Con la
  caché: **0 lecturas** en portada, catálogo, libro y autor; sin ella, sigue funcionando como antes.
* **Causa real de «la info de algunos libros no aparece» (verificada con los 135 libros reales):** el ID del
  documento de Fluix es un hash (`0Ta6SEf1Rh4c28BRH2xN`) distinto del slug (`9-el-pajaro-y-el-hombre`) en
  **los 135 libros**, y el catálogo enlazaba con `libro.html?id=<slug>` mientras `libro.html` buscaba por ID de
  documento → «Libro no encontrado». Ahora se acepta slug o ID (`AcUtil.buscarLibro`): 135/135 fichas.
* Los libros reales traen `formato: "14 x 21 cm"` (son las **medidas**) y `encuadernacion` aparte, e `isbn`
  formateado además de `isbn13`; **ninguno trae `paginas`** (esa fila no se muestra). Un libro trae dos autores en
  un texto («María Teresa Cobo / Ana María Herrera»): se reconocen por separado (67/67 autores con sus libros;
  antes por nombre exacto podían quedar sin libros).
* La portada tiene `es_libro_del_mes` (1 libro) pero **no existe** el bloque `#grid-mas-vendidos`: los 3 libros
  marcados `es_mas_vendido` no se muestran en ningún sitio.
* ⚠️ **Cambio de comportamiento:** la caché solo incluye `activo !== false` y no eliminados (la web antigua
  mostraba todos). Hoy los 135 están activos, así que no cambia nada visible.

### 5.2 Taberna Juanita (Dama Juana)
* **Conexión distinta:** SDK generado por la app (`_sdk_tmp.js`) en `index.html`; el resto de páginas
  inicializan Firebase por su cuenta con `EMPRESA`/`EID` repetido **en cada fichero** (8 apariciones).
* **Autenticación anónima** en `carta`, `galeria`, `reservas` y `seed`; es la única web que la usa
  (las reglas actuales aceptan reservas tanto sin auth como con auth anónima).
* **Reservas web** (`reservas.html`) escriben **directamente** en `empresas/{id}/reservas` con
  `estado: 'pendiente'`, `origen: 'web'` y muchos alias de campos (`nombre`/`nombre_cliente`,
  `email`/`correo`/`email_cliente`…) para que la app los lea. **No usa** el flujo B2C de `negocios_publicos`
  ni `gestionarReservaPublica`/`expirarReservasPublicas`. Lee `configuracion/reservas_web`.
* **Contenido:** `carta_web` (ordenado por `orden`), `galeria_web`, `valoraciones` (reseñas en portada),
  `menu_semanal` y `config_web/menu_semanal`, popup configurable en `configuracion/web_avanzada`
  (`popup_activo`, `popup_tipo = menu_semanal`…).
* ⚠️ **Herramientas de administración dentro de la web pública:** `seed.html` (carga masiva de
  carta/galería/valoraciones/menú con login por correo) y `menu-semanal.html` (editor del menú con
  login; la restricción es una comparación de correo **en el navegador**, `ALLOWED_EMAIL`).
  `admin_carta.html` está vacío (solo BOM). La seguridad real depende de las reglas de Firestore.
* ⚠️ Cartas estáticas coexistentes: `carta_desayunos.html` y `carta_taberna.html` no leen Firestore.
* Sin carrito ni pagos, sin caché estática. Dos teléfonos distintos en la web: 949 38 29 19 (texto/llamada) y WhatsApp 650 06 56 63 en el botón flotante.

### 5.3 Catapan
* **No es una web «de Fluix» al nivel de las otras:** no incluye Firebase ni tiene `empresaId`.
  Todo pasa por 3 CFs `catapan*` (§3.3) que **no están en el repositorio de Fluix**.
* **Catálogo híbrido:** `PRODUCTS` estático de 62 productos (9 categorías: sin gluten 16, bollos 11,
  tartas 11, temporada 5, pasteles 5, galletas 5, empanadas 3, tortillas 4, desayunos 2) y, si la CF
  responde, se sustituye por el catálogo de Fluix.
* **Pedido sin pago:** carrito en `localStorage`, formulario en 3 pasos (datos, entrega, confirmación),
  payload `{source:'catapan_web', cliente, entrega, productos[], total_estimado}`; recogida o
  domicilio; confirmación «por WhatsApp o email» (WhatsApp 949 21 96 85). Página especial
  `exclusivo-navidad.html` y `catering.html`.
* **Legal más completo:** `aviso-legal`, `condiciones-compra`, `cookies`, `privacidad`, `accesibilidad`.
* **Marca «Gestionado con Fluix ⚡»** en el pie (otras webs no la muestran).
* ⚠️ **Ficheros triplicados:** `main/main1/main2.js`, `catalogo*.js`, `carrito*.js`, `pedido*.js` y
  `main/main1/main2.css`, `sections*.css` son **idénticos** (mismo MD5). Las páginas cargan solo las
  variantes `*1`; las otras dos copias sobran. También hay un `img/petisus.htm` suelto.
* Sin analítica de visitas ni contacto en `contacto_web`.

### 5.4 Tabla de diferencias técnicas

| Aspecto | Nazarí | Acentuarte | Taberna | Catapan |
|---|---|---|---|---|
| Firebase SDK | 9.23.0 **y** 10.12.2 | 9.23.0 | 9.23.0 (app con nombre `FluixApp`) | — |
| Módulos extra de Firebase | Auth (catalogo, import), Storage (manuscritos) | — | Auth (anónima) | — |
| Caché estática en Storage | ✅ 5 ficheros | ❌ | ❌ | ❌ (usa CF) |
| `data-fluix-*` en HTML | solo `eventos.html` | no | solo `index` (vía SDK) | no |
| Colección de contacto | `contacto_web` | `contacto_web` | `contacto_web` (SDK) / `reservas` | CF de pedido |
| Páginas legales propias | privacidad, términos, desistimiento | privacidad | privacidad | 5 páginas |
| `sitemap.xml` / `robots.txt` / `llms.txt` | ✅ / ✅ / ✅ | ❌ | ❌ | ❌ |
| JSON-LD / SEO por ficha | ✅ (fichas `libro/`) | básico | básico | básico |
| Botón WhatsApp | ✅ flotante | ❌ | ✅ flotante | ✅ (enlaces) |
| Tipo de contenido que gestiona la app | libros, autores, eventos, blog, pack | libros, autores, destacados | carta, galería, reservas, menú, reseñas | catálogo, portada, pedidos |
| Dónde se aloja | Hostinger | Hostinger *(no verificado)* | Hostinger *(no verificado)* | Hostinger *(no verificado)* |

---

## 6. Hallazgos para corregir (ordenados)

| # | Hallazgo | Dónde | Recomendación |
|---|---|---|---|
| 1 | ⚠️ **Catapan depende de 3 CFs que no existen en `fluix`** | `catapan/js/*1.js` | Confirmar si están desplegadas desde otro repo; si no, crear `catapanWebConfig`, `catapanGetCatalogo` y `catapanPedidoWeb` (sin ellas el pedido falla). Mientras tanto, mostrar el teléfono/WhatsApp en el error. |
| 2 | ⚠️ **Acentuarte no usa su caché** aunque el backend la mantiene (pendiente; Nazarí ya resuelto, ver §4.3) | `acentuarteCache.ts` vs `acentuarte-catalog.js` | O se carga `acentuarte-data.js`, o se elimina `acentuarteCache` (cada escritura en `blog`/`catalogo_web` dispara una función inútil). |
| 3 | ✅ **`blog-data.js` se generaba y no se usaba** | `nazariCache.ts` | Resuelto 2026-12-01: ahora es un índice ligero que usan blog, autor, autores y el buscador (§4.3). |
| 4 | ⚠️ **IDs de empresa hardcodeados en cada web** y repetidos por fichero | las 4 webs | Un único fichero de configuración por web (Taberna tiene el ID en 8 sitios). |
| 5 | ⚠️ **SDK de Taberna desfasado** | `_sdk_tmp.js` | Sustituir por el `fluix-sdk.js` que despliega la app (`empresas/{id}/fluix-sdk.js`). |
| 6 | ⚠️ **Herramientas de admin publicadas en las webs** | `taberna_juanita/seed.html`, `menu-semanal.html`; `nazari/importar_*.html` | Sacarlas del hosting público; la restricción por correo en cliente no es seguridad. |
| 7 | ⚠️ **Código/ficheros muertos o duplicados** | Acentuarte `app.js`/`data.json`/`firebase-catalog.js`; Catapan `*2.js`/`*.css`; Nazarí `libros-data.js`, `search.js`, `evento-render.js`, `migrar-colecciones.js`, `public_html/` | Borrar tras comprobar que el servidor no los referencia. |
| 8 | ⚠️ **Instantáneas de datos antiguas junto al código** | `nazari/seleccion-data.js` (2026-09-28), `libros-data.js` | No versionar datos generados; ya los sirve Storage. |
| 9 | ⚠️ **Fichas `libro/*/index.html` estáticas sin generador conocido** | Nazarí | Documentar o versionar el script que las genera y encadenarlo al cambio de `catalogo_web`. |
| 10 | ⚠️ **`entrevistas.html` vacío; sitemap con rutas distintas a los ficheros** | Nazarí | Completar/eliminar la página y alinear el sitemap. |
| 11 | ⚠️ **Escrituras abiertas por diseño** | reglas: `estadisticas/*` (`write: if true`), `contacto_web` (create público validado) | Aceptable para analítica/contacto, pero permite inflar métricas; valorar limitar a rutas concretas o mover a una CF con límite. |
| 12 | ⚠️ **Versiones mezcladas del SDK de Firebase** | Nazarí (9.23.0 / 10.12.2) | Unificar. |
| 13 | ⚠️ **Tres «scripts genéricos» diferentes** (`fluix.js`, SDK de la app, `web/fluix-embed.js`) | — | Converger en el SDK de la app (único mantenido desde Flutter). |

---

## 7. Cómo revalidar este documento

Desde la raíz de `webs-empresa`:

```bash
# Qué carga cada página (scripts) — comprobar fluix.js / SDK / cache
for f in nazari/*.html; do echo "$f: $(grep -oE 'src="[^"]+\.js[^"]*"' $f | tr '\n' ' ')"; done

# IDs de empresa usados
grep -rhoE "0PoomHYDUJf5w8tDFRLhFi9iURF3|pU4wGaElcyoDR5dA0YNO|AP6JV9bxONgibrjaKzvrrk4xvWM2" --include=*.js --include=*.html . | sort | uniq -c

# Cloud Functions que llaman las webs
grep -rhoE "cloudfunctions.net/[A-Za-z0-9_]+" --include=*.js --include=*.html . | sort | uniq -c

# Colecciones que toca cada web
grep -rhoE "collection\(['\"][a-z_]+['\"]\)" --include=*.js --include=*.html nazari | sort | uniq -c
```

Y desde la raíz de `fluix`, comprobar que existen las CFs:

```bash
for n in crearCheckoutNazari verificarDescargaEbook ogProxy registrarVisita catapanWebConfig catapanGetCatalogo catapanPedidoWeb; do
  echo "$n: $(grep -rlE "export const $n\b" functions/src | tr '\n' ' ')"; done
grep -n "cache/" functions/src/nazariCache.ts functions/src/acentuarteCache.ts
```

> **Nota sobre «HTML2» / `public_html`:** en `webs-empresa` no existe una carpeta con ese nombre.
> La web de Nazarí es `nazari/` (su raíz equivale a lo que se sube a `public_html` en Hostinger);
> la subcarpeta `nazari/public_html/` solo contiene una copia divergente de `blog-post.html`.
> Si la versión «por defecto» es otra, hay que repetir la comparación contra esa.
