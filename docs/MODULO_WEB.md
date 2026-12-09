# Módulo Web de Fluix — guía técnica verificada

> **Qué es este documento.** La referencia única de cómo Fluix gestiona las webs de los
> clientes: qué piezas hay, cómo se conecta una web, qué llega de verdad a la web y qué no,
> qué está roto y cómo hacerlo de forma eficiente a partir de ahora. Se ha escrito leyendo
> el código (no otros documentos).
>
> | Dato | Valor |
> |---|---|
> | Fecha de verificación | 2026-11-30 |
> | Rama | `ccr-a849ac7e-2hms63` |
> | Ficheros clave | `lib/services/contenido_web_service.dart` (3.560 l.), `lib/features/dashboard/pantallas/pantalla_contenido_web*.dart`, `tab_*_web.dart`, `functions/src/{nazariCache,acentuarteCache,cdnPurge,webPush,blogApi,schedulerBlog}.ts`, `web/*.js` |
>
> **Leyenda:** ✅ verificado y funciona · ⚠️ funciona con matices · ❌ roto o no llega a la web ·
> *(no verificado)* deducido del código sin probarlo en producción.
>
> Sustituye a los documentos antiguos de la raíz sobre webs (ver sección 12).

---

## 1. Resumen en un minuto

- La web del cliente vive en **su** hosting (Hostinger, WordPress…). Fluix es su **CMS**: el
  contenido se edita en la app (módulo **Web**) y se guarda en Firestore bajo `empresas/{id}/…`.
- La web se conecta con **un solo script**, el **Fluix Web SDK v2** (`fluix-sdk.js`), y unos
  **huecos en el HTML** con atributos `data-fluix-*`. El SDK lee Firestore y rellena los huecos
  en tiempo real.
- Las **reservas** no van en el SDK: van con `reservas_widget.js` (hosting de Fluix) que envía a
  la Cloud Function `crearReservaWeb`.
- Para webs con mucho tráfico (Nazarí, Acentuarte) hay **caché estática**: Cloud Functions
  regeneran ficheros `cache/*.js` en Storage cuando cambia el contenido y la web los carga sin
  leer Firestore.
- Conviven **cuatro generaciones** de scripts (SDK v2, `fluix-embed.js`, el generador antiguo
  `fluixcrm_*` y scripts por cliente). **Solo el SDK v2 es el camino a seguir.**
- Hoy hay fallos importantes: el `<script src>` que da la app apunta a un bucket que devuelve
  **404**; lo que se configura en **SEO**, **banner de cookies**, **WhatsApp** y **Google
  Analytics** **no llega a la web**; el botón de **push web** no puede funcionar; y una regla
  deja **escribir estadísticas a cualquiera** (sección 10).

---

## 2. Las piezas

```
                       APP FLUIX (módulo Web)                         BACKEND (Cloud Functions)
 ┌──────────────────────────────────────────────┐        ┌───────────────────────────────────────┐
 │ PantallaContenidoWeb (hub)                   │        │ nazariCache / acentuarteCache          │
 │  · pestañas: secciones, carta, menú, galería,│ escribe│   → Storage cache/*.js (24 h / 1 h)    │
 │    blog, catálogo, eventos, autores, SEO,    │───────►│ cdnPurge → Cloudflare (opcional)       │
 │    config, mensajes, campañas, analítica     │Firestore│ webPush → suscriptores_web (FCM)      │
 │  · desplegarScript() → Storage               │        │ publicarBlogsProgramados (+duplicado)  │
 │    empresas/{id}/fluix-sdk.js                │        │ getBlogEntry / getBlogLista / sitemap  │
 │  · detectarModulosWeb() → GET a sitio_web    │        │ onNuevoMensajeContacto · campañas      │
 └──────────────────────────────────────────────┘        │ crearReservaWeb · notificarReserva     │
                    │                                    │ registrarVisita · tienda Stripe        │
                    ▼                                    └───────────────────────────────────────┘
       Firestore empresas/{id}/…  ◄──────────────── lee (público) ───────────────┐
       Storage   empresas/{id}/fluix-sdk.js, cache/…                              │
                                                                                   │
                         WEB DEL CLIENTE (Hostinger / WordPress)                  │
 ┌────────────────────────────────────────────────────────────────────────────────┴───┐
 │ <script firebase-*-compat 9.23.0>  +  <script src=".../fluix-sdk.js">               │
 │ <div data-fluix-carta> <div data-fluix-blog> <div data-fluix-seccion="horarios"> …  │
 │ <form id="form-reserva"> + reservas_widget.js  → POST crearReservaWeb               │
 └─────────────────────────────────────────────────────────────────────────────────────┘
```

---

## 3. Cómo se conecta una web hoy (camino recomendado)

### 3.1 Requisitos previos en Fluix
1. La empresa tiene el módulo **Web** activo (`configuracion/contenido_web.activo = true`).
2. En la ficha de empresa, `sitio_web` con el dominio (se usa para detectar módulos y para el
   filtro de origen de `catalogoPublico`).
3. Firebase Auth con el proveedor **Anónimo activado**: el SDK inicia sesión anónima en cada
   visita (`contenido_web_service.dart:1714`). Si está desactivado, **el SDK no arranca**.

### 3.2 Pegar el script (una vez, antes de `</body>`, en todas las páginas)

La app lo genera en **Web → Integración → Copiar snippet** (`pantalla_integracion_script.dart:282`).
⚠️ **Hoy ese snippet está roto** (sección 10, P0-1). El código correcto es:

```html
<script src="https://www.gstatic.com/firebasejs/9.23.0/firebase-app-compat.js"></script>
<script src="https://www.gstatic.com/firebasejs/9.23.0/firebase-firestore-compat.js"></script>
<script src="https://www.gstatic.com/firebasejs/9.23.0/firebase-auth-compat.js"></script>
<script src="https://www.gstatic.com/firebasejs/9.23.0/firebase-messaging-compat.js"></script>
<script src="https://firebasestorage.googleapis.com/v0/b/planeaapp-4bea4.firebasestorage.app/o/empresas%2F{EMPRESA_ID}%2Ffluix-sdk.js?alt=media"></script>
```

- El fichero `fluix-sdk.js` lo **sube la propia app** cada vez que alguien abre el módulo Web
  (`desplegarScript`, `contenido_web_service.dart:932`), solo si cambió (hash SHA-256 guardado
  en `config_web/script_version`). Caché del navegador: 5 min.
- Lleva el id de empresa incrustado (`__EMPRESA__` se sustituye al subir).
- En escritorio (Windows/macOS/Linux) la app **no** lo sube: hay que abrir el módulo Web
  desde móvil o web al menos una vez.

### 3.3 Marcar los huecos en el HTML
Se añaden `div` con atributos `data-fluix-*` (referencia completa en la sección 4). Dos modos:

- **Render automático:** el `div` vacío; el SDK pinta su propio HTML (con clases `fluix-*` para
  dar estilo).
- **Plantilla:** dentro del `div` un `<template data-fluix-item>` con el diseño del cliente y
  `data-fluix-campo="nombre"` en cada dato. El SDK clona la plantilla por cada elemento. **Es el
  modo recomendado**: el diseño es del cliente y el SDK solo pone los datos.

### 3.4 Crear el contenido en la app
Cada hueco lee una colección concreta (sección 4). Para `data-fluix-seccion="ID"`, el **ID debe
coincidir** con el id del documento en `contenido_web` (se ve en la app al editar la sección).

### 3.5 Comprobar
- Consola del navegador: `Fluix Web SDK activo · N módulo(s): [...]`.
- En la app, **Integración** muestra «SDK activo» y los módulos de la última visita
  (`config_web/sdk_status`, que escribe el SDK en cada carga).

### 3.6 Reservas (si el negocio las usa)
Ver sección 5: formulario propio + `reservas_widget.js`.

---

## 4. Referencia del SDK v2

Fuente: `_fluixWebSdk`, `contenido_web_service.dart:1103-1743`. Todos los módulos leen de
`empresas/{EMPRESA}/…` con lectura pública en las reglas.

| Atributo | Lee de | Tiempo real | Opciones | Notas |
|---|---|---|---|---|
| `data-fluix-seccion="ID"` | `contenido_web/{ID}` → `contenido.items` | ✅ | plantilla `<template data-fluix-plantilla>` + `<div data-fluix-lista>` | Oculta la sección si `activa:false`; oculta items con `disponible:false`. Sin plantilla solo cambia la visibilidad |
| `data-fluix-carta` | `carta_web` (orden `categoria`,`orden`) | ✅ | `limite`, `categoria` | Agrupa por categoría; precio 0 = «Consultar» |
| `data-fluix-menu-semanal` | `menu_semanal` (`activo==true`, orden `orden`) | ✅ | — | Primeros/segundos/postres/bebida/nota |
| `data-fluix-galeria` | `galeria_web` (orden `subida` desc) | ✅ | `limite`, `cols`, `min-width`, `ratio` | Solo `<img>` en rejilla |
| `data-fluix-blog` | `blog` (`publicada==true`, orden `fecha_publicacion` desc) + `blog_categorias` | ✅ | `limite`, `tipo`, `categoria` (slug; si falta, `?categoria=` de la URL), `vacio` | **Requiere** `<template data-fluix-blog-card>` (o `data-fluix-item`); campos `link` → `?post=slug`, `categoria` (nombre) y `categoria_link` → `?categoria=slug` |
| `data-fluix-blog-categorias` | `blog_categorias` (sin `eliminado`, orden `orden`) | ✅ | `todas` (texto del botón «Todas»; vacío = sin él) | Filtros enlazados a `?categoria=slug`, el activo con `aria-current`; `[data-fluix-blog-categoria-titulo]` muestra el nombre elegido |
| `data-fluix-blog-post` | `blog` (`slug==?post`) | — | — | Usa `contenido_html`; Markdown solo si la web carga `marked`; JSON-LD Article |
| `data-fluix-catalogo` | `catalogo_web` (`activo==true`) | ✅ | `limite`, `categoria` | Botón «Comprar» si hay `stripe_link` |
| `data-fluix-catalogo-detalle` | `catalogo_web/{?item}` | — | — | JSON-LD Product |
| `data-fluix-agenda` | `eventos` (`activo==true`, orden `fecha`) | ✅ | `limite`, `tipo` (lista), `ciudad`, `detalle-url` | |
| `data-fluix-agenda-detalle` | `eventos/{?evento}` | — | `data-fluix-nav*` | Navegación anterior/siguiente; JSON-LD Event |
| `data-fluix-autores` | `autores` (orden `nombre`) | ✅ | `limite`, `rol` | Pensado para editoriales |
| `data-fluix-resenas` | `valoraciones` (orden `fecha_creacion` desc) | — | `limite` | Media de estrellas |
| `data-fluix-contacto` | escribe `contacto_web` | — | `titulo` | Formulario propio o generado; llega a **Mensajes** + push/email (`onNuevoMensajeContacto`) |
| `data-fluix-push` | `config_web/push_config` + escribe `suscriptores_web` | — | `texto` | ❌ No puede funcionar hoy (sección 10, P1-3) |
| `data-fluix-seleccion-nazari` | `seleccion_nazari` | ✅ | `limite`, `libro-del-mes` | Solo Nazarí |
| *(siempre)* popup | `configuracion/web_avanzada` (`popup_*`) | — | — | Texto o menú semanal; frecuencia y dispositivo |

**Campos de plantilla** (`data-fluix-campo`): cualquier campo del documento. Reglas del SDK:
`img` → `src`; `a` → `href`; `fecha` → `dd/mm/aaaa`; arrays → lista separada por comas.

**Lo que NO tiene el SDK v2:** reservas, banner de cookies, botón de WhatsApp, Google
Analytics/Pixel, etiquetas SEO de la portada, formulario de contacto configurable
(`configuracion/formulario_contacto` no se usa) ni analítica de visitas.

---

## 5. Reservas en la web

- Script: `https://planeaapp-4bea4.web.app/reservas_widget.js` con
  `window.FluixReservaConfig = { empresaId: 'ID' }`.
- Busca campos por id: `nombre`, `telefono`, `email`, `fecha`, `hora`, `personas`, `zona`,
  `alergenos`, `detalle_alergenos`, `notas`, `servicio`; botón `btn-submit`; mensajes en
  `mensaje-resultado` (cabecera de `web/reservas_widget.js`).
- Envía a **`crearReservaWeb`** (puerta única): validación, límite anti-spam por IP, aforo,
  confirmación automática o manual según `config_reservas/config.requiere_confirmacion`, y
  avisos por el canal único `notificarReserva`. Detalle en `docs/ARQUITECTURA_FLUIX.md` §7.4.
- La configuración del formulario (días, horarios, aforo) se edita en **Reservas →
  Configuración** y se guarda en `configuracion/reservas` y `configuracion/reservas_web`
  (lectura pública).
- Otras entradas que ya usan `crearReservaWeb`: `web/reservas.js`,
  `web/fluix_script_universal.js` y la ruta Flutter `/reservar/{empresaId}`.
- ⚠️ Las copias **pegadas** en webs antiguas (`wordpress-integration/`, `public_web_visor/`)
  escriben directamente en Firestore. `notificarReserva` registra qué negocios las usan en
  `plataforma/reservas_legado/empresas/{id}`.

---

## 6. Qué se edita en la app y si llega a la web

| Pestaña / pantalla | Guarda en | ¿Llega a la web? |
|---|---|---|
| Secciones (`pantalla_contenido_web_secciones`, `pantalla_items_seccion`) | `contenido_web/{id}` (+ `historial`, `versiones`) | ✅ con `data-fluix-seccion` |
| Carta (`tab_carta_web`) | `carta_web` (y copia a sección con `sincronizarCartaASeccion`) | ✅ `data-fluix-carta` |
| Menú semanal (`tab_menu_semanal_web`) | `menu_semanal`, `menu_plantillas` | ✅ `data-fluix-menu-semanal` y popup |
| Galería (`pantalla_contenido_web_galeria`) | `galeria_web` + Storage | ✅ `data-fluix-galeria` |
| Blog / noticias / entrevistas (`pantalla_contenido_web_blog`, `pantalla_editor_word`, `pantalla_editor_blog`; categorías en la ventana emergente `mostrarCategoriasBlog` de `pantalla_categorias_blog`, desde el botón «Categorías» del listado o el campo Categoría de «Configurar»; importar artículo preparado (JSON) y modo HTML en `blog/`) | `blog`, `blog_categorias` | ✅ `data-fluix-blog(-post)`, `data-fluix-blog-categorias`; programados vía scheduler |
| Catálogo (`tab_catalogo_web`) | `catalogo_web` | ✅ `data-fluix-catalogo(-detalle)`; Stripe opcional |
| Eventos (`tab_eventos_web`) | `eventos` | ✅ `data-fluix-agenda(-detalle)` |
| Autores (`pantalla_contenido_web_autores`) | `autores`, `configuracion/orden_autores` | ✅ `data-fluix-autores` |
| Selección Nazarí | `seleccion_nazari`, `configuracion/pack_seleccion` | ✅ solo Nazarí |
| **SEO** (`tab_seo_web`) | `configuracion/seo_web` | ❌ **No.** Solo lo usaba el generador antiguo (código muerto) y el documento no es de lectura pública |
| **Configuración avanzada** (`tab_config_web`): popup | `configuracion/web_avanzada` | ✅ popup |
| idem: banner de cookies, WhatsApp flotante, GA/Pixel | `configuracion/web_avanzada` | ❌ **No** (solo en el generador antiguo) |
| Mensajes de contacto (`tab_mensajes_contacto`) | `contacto_web` | ← recibe de la web ✅ |
| Campañas de email (`tab_campanas_email`) | `campanas_email` | Envío por `enviarCampanaEmail` ⚠️ (sección 10, P1-5) |
| Analítica (`tab_analytics_web`) | lee `estadisticas/trafico_web`, `analytics_visitas` | Solo si la web lleva `fluix-embed.js` o un script de WordPress (el SDK v2 no mide) |
| Integración (`pantalla_integracion_script`) | `config_web/{script_version,sdk_status,push_config,cdn_config}` | Copia el snippet (⚠️ roto), VAPID, Cloudflare |
| Módulos del hub (`web_modulos_config_screen`) | `web_secciones`, `configuracion/web_modulos` | Solo organiza la app |

**Detección de módulos** (`detectarModulosWeb`, `contenido_web_service.dart:446`): descarga la
**portada** de `sitio_web`, busca `data-fluix-*` y con eso crea o desactiva fichas del hub
(`web_secciones`). Caché de 24 h en `config_web/modulos_detectados`. Limitaciones: solo ve la
portada; en Flutter **web** la petición la bloquea CORS *(no verificado)*; Nazarí está excluida.

---

## 7. Backend que da servicio a las webs

| Función | Tipo | Qué hace | Alcance |
|---|---|---|---|
| `onCatalogoWebCambio`, `onAutoresCambio`, `onOrdenAutoresCambio`, `onBlogCambio`, `onEventosCambio`, `onSeleccionCambio`, `onPackSeleccionCambio`, `onPagosConfigCambio`, `regenerarCacheNazari` | triggers + HTTP | Regeneran `cache/*.js` en la **raíz** de Storage, `max-age` 24 h | **Solo Nazarí** (id fijo) |
| `onAcentuarte*Cambio`, `regenerarCacheAcentuarte` | triggers + HTTP | `cache/acentuarte-data.js`, 1 h | **Solo Acentuarte** |
| `publicarCacheWeb` (en la **app**) | — | `cache/{empresaId}/{catalogo,autores,eventos}-data.js` al guardar | Cualquier empresa; no en escritorio |
| `purgeEventoCdn`, `purgeBlogCdn`, `purgeCatalogoCdn` | triggers | Purga Cloudflare si `config_web/cdn_config` existe | Cualquiera |
| `pushNuevoEvento`, `pushNuevoPost`, `pushNuevoCatalogo` | triggers | Push web a `suscriptores_web` | Cualquiera (❌ sin suscriptores posibles hoy) |
| `publicarBlogsProgramados` (cada 10 min) y `publicarPostsProgramados` (cada 15 min) | programadas | Pasan `programado` → `publicado` | ⚠️ **Duplicadas** |
| `desactivarPreventaPasada` | programada | Quita `preventa` caducada en `catalogo_web` | Cualquiera |
| `getBlogEntry`, `getBlogLista` | HTTP | Blog renderizado en servidor (Markdown→HTML) | Cualquiera |
| `generarSitemap` | HTTP | `?empresa=ID&base=URL` → sitemap.xml con el blog | Cualquiera |
| `ogProxy` | HTTP | Metaetiquetas OG para compartir | **Solo Nazarí** |
| `catalogoPublico` | HTTP | Catálogo JSON con filtro de origen por `sitio_web` | Cualquiera |
| `registrarVisita` | HTTP | Analítica de visitas | Lo usan los scripts de WordPress |
| `onNuevoMensajeContacto`, `onMensajeContactoRespondido` | triggers | Push + email al recibir/contestar | Cualquiera ✅ |
| `enviarCampanaEmail` | trigger | Envío por lotes con Resend | ⚠️ |
| `crearCheckoutTienda`, `stripeWebhookTienda` | HTTP | Tienda genérica con Stripe | Cualquiera (config por cliente) |
| `crearCheckoutNazari`, `stripeWebhookNazari`, `verificarDescargaEbook`, … | HTTP/triggers | Tienda y ebooks de Nazarí | **Solo Nazarí** |
| `crearReservaWeb` | HTTP | Puerta única de reservas web | Cualquiera ✅ |

**Coste de una escritura en `blog` de Nazarí:** dispara hasta 5 funciones (caché Nazarí, caché
Acentuarte si aplica, purga CDN, push web y, en catálogo, `sincronizarLibroStripe`).

---

## 8. Reglas que afectan a las webs

| Ruta | Lectura | Escritura | Estado |
|---|---|---|---|
| `contenido_web`, `carta_web`, `menu_semanal`, `galeria_web`, `blog`, `catalogo_web`, `eventos`, `autores`, `seleccion_nazari`, `valoraciones` | pública | admin/propietario (+ staff con módulo en algunas) | ✅ |
| `configuracion/{reservas, reservas_web, formulario_contacto, popup_web, web_avanzada, vacaciones, pack_seleccion, web_version}` | pública | admin | ✅ (`seo_web` **no** es pública) |
| `contacto_web` | admin | **crear sin login** con validación de campos y longitudes | ✅ (sin límite de ritmo ni casilla RGPD) |
| `config_web/*` | miembros | **cualquier autenticado, también anónimo** (`firestore.rules:969`) | ❌ ver P1-4 |
| `suscriptores_web` | — | — | ❌ sin regla: denegado |
| `estadisticas/{doc}`, `estadisticas/trafico_web/historico_diario/*` | miembros | **`if true`** (`firestore.rules:1084-1096`) | ❌ ver P0-3 |
| `blog` | pública | además, creación **anónima** solo para Nazarí (importador) | ⚠️ |
| Storage `empresas/{id}/fluix-sdk.js`, `cache/{id}/…`, zonas públicas | pública | miembros de la empresa | ✅ (corregido en la rama) |

---

## 9. Sistemas que conviven y qué hacer con ellos

| Sistema | Dónde | Estado | Qué hacer |
|---|---|---|---|
| **SDK v2** (`data-fluix-*`) | `_fluixWebSdk` → Storage | ✅ el bueno | Estándar único |
| `fluix-embed.js` (`.fluix-widget data-empresa data-seccion`) | `web/fluix-embed.js` (1.205 l.) | ⚠️ renderiza `contenido_web` y hace **analítica** escribiendo directo en `estadisticas`; su «auto-crear sección desde el HTML» **nunca funciona** (no inicia sesión y la regla exige admin) | Pasar su analítica al SDK v2 vía `registrarVisita` y retirarlo |
| Generador antiguo `fluixcrm_*` | `generarCodigoJavaScript`/`generarCodigoCompleto` (`contenido_web_service.dart:582-900`) | ❌ solo lo usa `modulo_contenido_web_simplificado.dart`, que no está en ninguna pantalla | Recuperar de aquí SEO, cookies, WhatsApp y GA para el SDK v2; borrar el resto |
| `fluix_script_universal.js` | `web/` | ⚠️ script genérico con `data-id`; reservas ya por `crearReservaWeb` | Retirar cuando no quede ninguna web que lo use |
| `fluix-setup-hostinger.js` | `web/` | ⚠️ añade atributos a una carta hecha con el constructor de Hostinger | Mantener solo como utilidad puntual |
| `reservas_widget.js`, `reservas.js` | `web/` | ✅ por `crearReservaWeb` | Integrar como módulo `data-fluix-reservas` del SDK |
| Snippets pegados por cliente | `wordpress-integration/`, `public_web_visor/` | ⚠️ copias fijas, escriben directo | Sustituir por el snippet del SDK v2 |
| Script inline del SDK | `generarScriptHostinger` (lo usa `gestionar_cuentas_screen`) | ⚠️ copia el SDK entero en la web: no se actualiza solo | Usar siempre el `<script src>` |

> El hosting `planeaapp-4bea4.web.app` publica la carpeta `web/` tal cual (`firebase.json`), así
> que los `.js` de `web/` son públicos en esa URL *(no verificado desde aquí: la red lo bloquea)*.

---

## 10. Problemas detectados (priorizados)

**P0 — rompen webs o son de seguridad**
1. **El snippet de la app apunta a un bucket que no existe.** `urlScript()` usa
   `planeaapp-4bea4.appspot.com` (`contenido_web_service.dart:917`) → **404**. El fichero real
   está en `planeaapp-4bea4.firebasestorage.app` (comprobado: 200, 41 KB con el SDK de Nazarí).
   Toda web nueva que pegue el snippet de **Integración** no carga nada. Arreglo: una línea.
2. **SEO, banner de cookies, WhatsApp y GA/Pixel no llegan a la web.** Se guardan en
   `configuracion/seo_web` y `web_avanzada`, pero el SDK v2 no los lee (solo el generador muerto).
   Además falta el **consentimiento RGPD**: sin banner y sin casilla en contacto/reservas.
3. **Cualquiera puede escribir estadísticas de cualquier empresa sin iniciar sesión**:
   `estadisticas/{visitaDoc}` con `allow write: if true` incluye `estadisticas/resumen`, que
   alimenta los KPI del dashboard. Arreglo: restringir la escritura a `trafico_web` e
   `historico_diario` con validación de campos, o mejor que solo escriba `registrarVisita`.

**P1 — funcionan mal**
1. **Duplicidad de sistemas** (sección 9): cuatro formas distintas de conectar una web.
2. **Cada visita lee Firestore en directo** (`onSnapshot` por módulo) e **inicia sesión anónima**
   (crea un usuario anónimo en Firebase Auth por visitante). Coste y ruido crecen con el tráfico.
   La caché estática existe pero solo para Nazarí/Acentuarte y con dos implementaciones (app y
   functions) y dos rutas distintas (`cache/*.js` y `cache/{id}/*.js`).
3. **Push web imposible:** el visitante (anónimo) no puede leer `config_web/push_config`
   (regla solo miembros) y `suscriptores_web` no tiene regla, así que no se guarda ningún
   suscriptor y `pushNuevo*` no envía nada. La pantalla muestra siempre 0 suscriptores.
4. **`config_web` escribible por cualquier anónimo:** puede sobrescribir `push_config` (VAPID),
   `cdn_config` (token de Cloudflare) o `script_version`. Arreglo: solo admin, salvo
   `sdk_status` con validación.
5. **`enviarCampanaEmail` no declara el secreto `RESEND_API_KEY`** (las demás funciones de
   email sí). Si la clave solo está como secreto, las campañas fallan al enviar
   *(no verificado: revisar registros)*.
6. **Programación del blog duplicada:** `publicarBlogsProgramados` (10 min) y
   `publicarPostsProgramados` (15 min) hacen lo mismo.
7. **Detección de módulos limitada a la portada** y bloqueada en Flutter web *(no verificado)*;
   el SDK ya informa de los módulos de **todas** las páginas en `config_web/sdk_status`.
8. **El SDK no se publica desde escritorio** (`desplegarScript` sale en Windows/macOS/Linux): si
   un cliente solo usa Windows, su `fluix-sdk.js` no se actualiza.

**P2 — calidad y mantenimiento**
1. **Inyección de HTML:** el render automático de carta, catálogo, agenda, menú y selección
   concatena textos sin escapar (`autores` sí escapa). El contenido lo escribe el negocio, pero el
   blog admite creación anónima en Nazarí.
2. **Código específico por cliente:** el id de Nazarí aparece en 15 ficheros (app, functions y
   reglas); Acentuarte y «Juanita» también tienen ramas propias.
3. **Ficheros gigantes:** `contenido_web_service.dart` 3.560 l. (con el SDK como `String` de 640
   líneas), `pantalla_contenido_web.dart` 2.709 l., `pantalla_editor_blog.dart` 3.303 l.
4. **Formulario de contacto no configurable** en la web (`configuracion/formulario_contacto`
   existe pero el SDK genera uno fijo).
5. **El SDK v2 no mide visitas**: la pestaña Analítica solo tiene datos si la web lleva otro script.

---

## 11. Cómo hacerlo de forma eficiente (objetivo)

### 11.1 Principios
1. **Un único script** para todas las webs: el SDK v2. Nada de copias pegadas.
2. **Un único fichero de SDK genérico**, servido desde el hosting con versión:
   `https://planeaapp-4bea4.web.app/sdk/v2.js` + `data-empresa="ID"` en la etiqueta. Así no hay
   que «desplegar» un SDK por empresa desde la app, se actualiza para todos a la vez y se puede
   versionar (`v2`, `v3`).
3. **Lectura desde caché estática por defecto, Firestore solo si hace falta.** Generalizar
   `nazariCache` a una función para **todas** las empresas que, en cada cambio, escriba
   `cache/{empresaId}/{modulo}.json` (caché corta + purga). El SDK carga el JSON (cero lecturas
   de Firestore y sin sesión anónima) y solo se suscribe en tiempo real en la vista previa del
   propio negocio (`?fluix=preview`).
4. **Toda escritura desde la web por Cloud Functions** (como `crearReservaWeb`): contacto,
   visitas, suscripción push. Con validación, límite por IP y RGPD. Así se pueden cerrar las
   reglas públicas de escritura y quitar el inicio de sesión anónimo.
5. **Configuración, no código:** lo propio de cada cliente (tienda, ebooks, selección, OG) como
   módulos activables por configuración, nunca `if (empresaId == …)`.
6. **Diseño del cliente, datos de Fluix:** usar siempre el modo plantilla
   (`<template data-fluix-item>`).

### 11.2 Plan propuesto (en orden)
| # | Cambio | Esfuerzo |
|---|---|---|
| 1 | Arreglar `urlScript` (bucket) | S |
| 2 | Cerrar `estadisticas` y `config_web` en reglas; regla para `suscriptores_web` vía función | S |
| 3 | Módulos nuevos en el SDK v2: `data-fluix-reservas` (con `crearReservaWeb`), banner de cookies, WhatsApp, GA/Pixel, SEO de portada (leyendo `seo_web` desde caché), analítica vía `registrarVisita`, casilla RGPD en contacto y reservas | M |
| 4 | Sacar el SDK de Dart a un fichero `web/sdk/v2.js` versionado (y escapar HTML en los render automáticos) | M |
| 5 | Caché genérica `cache/{empresaId}/*.json` para todas las empresas; SDK lee caché primero | M |
| 6 | Contacto y suscripción push por Cloud Function; quitar sesión anónima del SDK | M |
| 7 | Detección de módulos con `sdk_status` (todas las páginas) en lugar de descargar la portada | S |
| 8 | Unificar programadores del blog; declarar secreto en campañas | S |
| 9 | Retirar `fluix-embed.js`, el generador antiguo y los snippets por cliente; migrar sus webs | M |
| 10 | Kit de arranque: plantilla HTML de ejemplo (web demo) con todos los módulos | S |

### 11.3 Receta para una web nueva (cuando esté el plan aplicado)
1. Crear la empresa y activar el módulo Web; rellenar `sitio_web`.
2. Copiar la plantilla del kit y adaptar el diseño.
3. Pegar **una** línea: `<script src="https://planeaapp-4bea4.web.app/sdk/v2.js" data-empresa="ID" defer></script>`.
4. Marcar los huecos con `data-fluix-*` y plantillas.
5. Rellenar el contenido en la app y revisar **Integración** (módulos detectados en todas las páginas).
6. Activar reservas, cookies y analítica desde la app, sin tocar el HTML.

---

## 12. Documentación previa: qué vale y qué no

| Documento | Estado |
|---|---|
| `docs/fluix-sdk-referencia.html` | ✅ Válido para atributos del SDK v2; le faltan carta, galería, menú semanal y autores |
| `GUIA_MAPEO_HTML_FLUIXCRM.md` | ✅ Concepto válido (`seccion`/`item`/`campo`); el paso de pegar el código está desactualizado |
| `docs/analisis/02_web_nazari.md` | ⚠️ Parcial: ya no son ciertos «no hay `firestore.indexes.json`», «no hay sitemap», «hash = longitud», «`simularCompraEbook` sin auth» ni el `if (false)`; la clave `AIza…` web no es secreta |
| `GUIA_INTEGRACION_WEB_DESARROLLADOR.md` | ❌ Obsoleto: aforo en el navegador; su formulario de contacto no envía nada |
| `SISTEMA_SCRIPTS_DINAMICOS_MULTIEMPRESA.md`, `GUIA_FUTURAS_EMPRESAS_CUALQUIER_WEB.md` | ❌ Describen `generarScriptEmpresa`/`obtenerScriptJSON`, **eliminadas** |
| `MAPA_CONTENIDO_WEB.md`, `MODULO_CONTENIDO_WEB_DOCUMENTACION.md`, `FUNCIONALIDAD_CONTENIDO_WEB.md`, `GUIA_ADMINISTRADOR_CONTENIDO.md` | ❌ Tamaños y ficheros de otra época |
| `public_web_visor/INSTRUCCIONES_INTEGRACION.txt`, `script_hostinger_v2.txt` | ⚠️ Instrucciones de scripts pegados (sistemas antiguos) |

Recomendación: mover los ❌ a `docs/archivo/` y enlazar este documento desde `ARQUITECTURA_FLUIX.md` §7.15.

---

## 13. Cómo revalidar este documento

```bash
# Módulos que soporta el SDK v2
grep -n 'detect("\[data-fluix' lib/services/contenido_web_service.dart
# Colecciones que lee el SDK
awk 'NR>=1103 && NR<=1743' lib/services/contenido_web_service.dart | grep -oE 'collection\("[a-z_]+"\)' | sort -u
# Bucket del snippet (debe ser firebasestorage.app)
grep -n "firebasestorage.googleapis.com/v0/b/" lib/services/contenido_web_service.dart
# Reglas de escritura pública
grep -n "allow write: if true\|allow create: if isAuth()" firestore.rules
# Funciones web exportadas
grep -nE "nazariCache|acentuarteCache|cdnPurge|webPush|blogApi|schedulerBlog" functions/src/index.ts
# ¿Responde el SDK de una empresa?
curl -s -o /dev/null -w "%{http_code}\n" "https://firebasestorage.googleapis.com/v0/b/planeaapp-4bea4.firebasestorage.app/o/empresas%2F{ID}%2Ffluix-sdk.js?alt=media"
```
