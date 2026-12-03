# Fluix CRM — Mapa técnico completo de la aplicación

> **Para qué sirve este documento:** es la referencia única de cómo está construida
> Fluix hoy. Se generó leyendo el código real (no otros documentos) para que no haga
> falta repetir el análisis cada vez que se necesite saber cómo funciona algo.
>
> | Dato | Valor |
> |---|---|
> | Fecha del análisis | 2026-11-30 |
> | Commit base | `f0160efc` (`main` tras el PR #1) |
> | Versión de la app | `1.0.30+31` (`pubspec.yaml`) |
> | Paquete Dart | `planeag_flutter` (nombre comercial: Fluix CRM / PlaneaGuada) |
> | Proyecto Firebase | `planeaapp-4bea4` |
> | Región de Cloud Functions | `europe-west1` |
> | Flutter / Dart | Flutter **3.41.x** (Dart 3.11). Con Flutter 3.50 **no compila** (`flutter_quill 11.5.0`) |
>
> **Leyenda:** ⚠️ = hallazgo (riesgo, incoherencia o deuda). *(no verificado)* = deducido
> sin comprobarlo en ejecución. Todo lo demás se comprobó leyendo el código.
>
> **Cuándo actualizarlo:** al añadir un módulo, una Cloud Function, una colección
> importante, un plan o una integración. La sección 17 explica cómo revalidar los datos.

---

## Índice

1. [Qué es Fluix](#1-qué-es-fluix)
2. [Mapa del repositorio](#2-mapa-del-repositorio)
3. [Arquitectura de la app Flutter](#3-arquitectura-de-la-app-flutter)
4. [Roles, permisos y multi-empresa](#4-roles-permisos-y-multi-empresa)
5. [Planes, packs y módulos](#5-planes-packs-y-módulos)
6. [Modelo de datos: Firestore y Storage](#6-modelo-de-datos-firestore-y-storage)
7. [Módulos de la aplicación (detalle)](#7-módulos-de-la-aplicación-detalle)
8. [Facturación y VeriFactu (flujo completo)](#8-facturación-y-verifactu-flujo-completo)
9. [Módulo fiscal y modelos AEAT](#9-módulo-fiscal-y-modelos-aeat)
10. [Cloud Functions: catálogo completo](#10-cloud-functions-catálogo-completo)
11. [Documentos que genera la aplicación](#11-documentos-que-genera-la-aplicación)
12. [Integraciones externas](#12-integraciones-externas)
13. [Flujos de extremo a extremo](#13-flujos-de-extremo-a-extremo)
14. [Componentes fuera de la app Flutter](#14-componentes-fuera-de-la-app-flutter)
15. [CI/CD, despliegue y vista previa web](#15-cicd-despliegue-y-vista-previa-web)
16. [Seguridad y deuda técnica detectada](#16-seguridad-y-deuda-técnica-detectada)
17. [Cómo revalidar este documento](#17-cómo-revalidar-este-documento)
18. [Documentación previa y su fiabilidad](#18-documentación-previa-y-su-fiabilidad)
19. [Hoja de ruta: acceso de empresas y cobro (tareas por fases)](#19-hoja-de-ruta-acceso-de-empresas-y-cobro-tareas-por-fases)

> Documento complementario: **[`WEBS_CLIENTES.md`](WEBS_CLIENTES.md)** — webs de clientes
> (Nazarí, Acentuarte, Taberna Juanita, Catapan): conexión con Fluix, diferencias y hallazgos.

---

## 1. Qué es Fluix

CRM/ERP **multiempresa (SaaS)** para pymes españolas, construido con **Flutter** sobre
**Firebase**. Cada cliente es una *empresa* con sus usuarios, y todos comparten la misma
app y el mismo proyecto Firebase (multi-tenant lógico por `empresa_id`).

Cubre: reservas/citas, clientes, servicios, empleados, fichajes, vacaciones, nóminas y
finiquitos, tareas, facturación con **VeriFactu**, contabilidad y **modelos de la AEAT**,
TPV (bar, peluquería/estética, tienda), pedidos y catálogo, chatbot de WhatsApp, gestión
de reseñas de Google, contenido web/blog (CMS para webs de clientes), fidelización y una
app de cliente final (B2C) con marketplace de negocios.

**Plataformas con carpeta en el repo:** Android, iOS, Web, Windows, macOS, Linux.
Hay código específico para Windows (impresión ESC/POS por COM/TCP, notificaciones,
Firestore con caché limitada) y para móvil (Bluetooth, escáner, biometría, GPS).

**Tamaño real (medido):**

| Parte | Ficheros | Líneas |
|---|---|---|
| App Flutter (`lib/`) | 685 `.dart` | ~345.000 |
| Cloud Functions (`functions/src/`) | 64 `.ts` | ~23.300 (de ellas `index.ts`: 6.235) |
| Reglas Firestore / Storage | 2 | 1.890 / 301 |
| Índices compuestos de Firestore | 106 | — |
| Tests Dart (`test/`) | 42 archivos | — |
| `billing_service` (Dart, aparte) | 65 ficheros | ~4.200 |

---

## 2. Mapa del repositorio

| Carpeta | Contenido | Notas |
|---|---|---|
| `lib/` | App Flutter | Ver sección 3 |
| `functions/` | Cloud Functions (TypeScript, Node 22) | `src/` + `lib/` compilado |
| `billing_service/` | Microservicio Dart (shelf + PostgreSQL) de facturación automática | ⚠️ **Aislado**: nadie lo referencia (sección 14) |
| `web/` | Plantilla web de Flutter **y además** scripts embebibles (`fluix-embed.js`, `reservas*.js`, `fluix_script_universal.js`, `privacidad.html`, `terminos.html`) | Es lo que sirve `firebase.json → hosting.public` |
| `public_web_visor/` | HTML/JS para pegar en webs de clientes (Hostinger) | Código de integración manual |
| `wordpress-integration/` | Scripts y plugin PHP para webs WordPress de clientes | Incluye `planeaguada-crm-integration.php` |
| `demo/fluix-tpv/` | Demo del TPV | |
| `scripts/` | Utilidades Node/TS/Python/Dart de mantenimiento y migración | Datos de clientes concretos (Nazarí, Guadalajara…) |
| `funcionamiento/` | 18 documentos `.md` previos (00–17) | ⚠️ Parcialmente desfasados (sección 18) |
| `docs/` | Documentación, HTML auxiliares y archivos sueltos | Contiene 2.736 ficheros trackeados, casi todos `.js/.map/.ts` (parece un `node_modules`) |
| `test/` | Tests Dart | 42 archivos, sobre todo cálculo (nóminas, IVA, VeriFactu) |
| `android/ ios/ macos/ windows/ linux/` | Proyectos de plataforma | |
| `.github/workflows/` | 7 workflows | Sección 15 |
| `.claude/`, `.claude-flow/`, `.swarm/`, `.agents/` | Configuración de agentes (Ruflo/claude-flow) | 168 ficheros trackeados |
| `firestore.rules`, `storage.rules`, `firestore.indexes.json`, `firebase.json` | Backend Firebase | |

**Raíz del repo:** 484 ficheros sueltos, de ellos **226 `.md` y 19 `.txt`** (auditorías,
checklists, informes de cambios por fecha). 79 ficheros en la raíz y 138 en `functions/`
tienen nombres basura (`!r._error`, `(s`, `Navigator.pop(ctx)`…), restos de redirecciones
de shell mal escritas. ⚠️ Además hay `node_modules` **trackeado**: raíz 6.730 ficheros y
`functions/` 12.856.

---

## 3. Arquitectura de la app Flutter

### 3.1 Capas reales

```
lib/
├── main.dart                 Arranque (618 líneas)
├── firebase_options.dart
├── core/                     config, router, navegación, proveedores, utilidades, tema, enums
├── domain/                   modelos (61), casos_uso (2), repositorios (4 interfaces)
├── data/                     datasources (1), repositorios (1)  ← casi vacío
├── features/                 38 módulos funcionales (341 ficheros)
├── services/                 198 ficheros: AQUÍ está la lógica de negocio real
├── models/                   14 modelos "antiguos" (conviven con domain/modelos)
├── modulos/tpv_bar/          plano de mesas del TPV bar
├── screens/                  7 pantallas sueltas
├── widgets/                  20 widgets compartidos (+10 de TPV)
└── utils/, scripts/
```

**Importante:** aunque existe estructura tipo Clean Architecture (`domain/`, `data/`),
**no se usa de verdad**. La lógica vive en `services/` y en las propias pantallas, que
acceden directamente a Firestore (`FirebaseFirestore.instance.collection(...)`).
`FeatureFlags.USE_REPOSITORY_PATTERN = false` y `USE_DI = false` (`get_it` está declarado
pero desactivado). Los flags activos son `USE_PLATFORM_AWARE_FIRESTORE` y
`USE_SAFE_STREAM_MIXIN`.

### 3.2 Arranque (`lib/main.dart`)

1. `Firebase.initializeApp` con `firebase_options.dart`; si falla muestra `_AppError`.
2. **Crashlytics** solo en móvil *release* (no web ni escritorio).
3. **App Check** solo fuera de web y de *debug*: Play Integrity (Android), DeviceCheck
   (Apple) y `WindowsDebugProvider` (Windows).
4. `_configurarFirestore()` ajusta la persistencia según plataforma (caché limitada en Windows).
5. `runApp` con `MultiProvider`: `AppConfigProvider` (tema/ajustes), `MesaThemeProvider`
   (tema de mesas TPV) y `FluixModuleActionsNotifier` (acciones de la barra por módulo).
6. `StreamBuilder` sobre `authStateChanges()`; con sesión → `SesionService().iniciar` y `_PantallaRuta`.

### 3.3 Navegación y enrutado

* **Se usa `Navigator` clásico** con `navigatorKey` global (`AppNavigator`). `go_router`
  está en `pubspec.yaml` pero **no gobierna la navegación** (⚠️ los docs antiguos dicen lo contrario).
* **Ruta pública web:** si `kIsWeb` y la URL es `/reservar/{empresaId}` se muestra
  `PantallaReservaPublica` sin autenticación.
* **Decisión tras el login** (`_PantallaRuta` en `main.dart` y `core/router/splash_router.dart`):

```
sin documento usuarios/{uid}  ─────────────► PantallaExplorar (cliente B2C)
rol == 'clienteFinal'  ────────────────────► PantallaExplorar
sin empresa_id  ───────────────────────────► PantallaExplorar
multi-sede sin sede activa  ───────────────► SelectorSedeScreen
empresa inexistente o sin onboarding  ─────► PantallaOnboarding
suscripción vencida/suspendida  ───────────► PantallaSuscripcionVencida
resto  ────────────────────────────────────► PantallaDashboard
```

* **El Dashboard es el hub.** `pantalla_dashboard.dart` tiene **9.752 líneas** (⚠️ fichero
  gigante). Contiene dos `switch` que mapean el id de módulo a su pantalla
  (`dashboard, facturacion, contabilidad, clientes, web, tpv, empleados, pedidos, tareas,
  cuentas, perfil, reservas/citas, valoraciones, fichaje, vacaciones, operaciones, nominas,
  servicios, plantillas_pdf, app, propietario, grafo_app, whatsapp, estadisticas, soporte`),
  la barra lateral, el buscador global, los KPI y el cambio de vista (empresa/usuario/rol).

### 3.4 Estado y sesión

* **Provider** (`ChangeNotifier`) para ajustes globales; el resto es `StatefulWidget` +
  `StreamBuilder` sobre Firestore (`SafeStreamMixin` cancela suscripciones).
* `SesionService` (`services/auth/`): cierre automático por inactividad. ⚠️ El comentario
  dice 30 min pero el código fija **4 horas** (`_tiempoInactividad`).
* `TokenRefreshService` refresca claims del JWT; `BiometriaService`, `DosFactoresService`
  y `FuerzaBrutaService` (llama a la CF `verificarLoginIntento`) completan la autenticación.
* **Offline:** `sqflite` + `sqflite_common_ffi`. `offline_queue_service` (TPV) encola
  pedidos sin conexión; `cache_service` cachea datos. Firestore usa su caché nativa.

### 3.5 Tema, idioma y accesibilidad

Material 3, tema claro/oscuro desde `AppConfigProvider`, `google_fonts`. Localización
`es_ES` (y `en_US` soportado). Se cierra el teclado al tocar fuera de campos.

---

## 4. Roles, permisos y multi-empresa

### 4.1 Roles de la app (`core/utils/permisos_service.dart`)

`enum RolApp { propietario, admin, encargado, staff, clienteFinal, desconocido }`

| Rol | Qué es | Capacidades (getters de `SesionUsuario`) |
|---|---|---|
| `propietario` | **El dueño de Fluix, y nadie más** (rol `propietario` + `es_plataforma_admin`) | Todo: todos los módulos sin mirar plan, panel de plataforma, selector de todos los TPV, cambiar la vista de rol para probar, herramientas de prueba |
| `admin` | El **titular** de una empresa cliente | `esAdmin`: finanzas, empleados, servicios, clientes, reservas, pedidos, facturas, nóminas, fiscal, web, tareas, **TPV**, suscripción (aviso y pago) |
| `encargado` | Lleva el día a día de una empresa | `esEncargadoOSuperior`: **TPV y caja** (abre pantallas del TPV, cierre de caja), reservas, **clientes**, pedidos, catálogo, valoraciones, tareas, equipo (fichajes, vacaciones y horarios de todos), estadísticas; emite las facturas de venta del TPV. **Sin** suscripción, facturación (módulo), fiscalidad, gastos, nóminas ajenas, web, ni alta de usuarios. Sus módulos son fijos (`modulos_permitidos` no los recorta) |
| `staff` | Empleado de una empresa | Módulos de trabajo diario de `modulos_permitidos` (por defecto: reservas, valoraciones, fichaje, empleados, web, tareas). **Nunca abre el TPV ni ve clientes**, aunque se le asignen: cobra con su **PIN** en una pantalla del TPV que abrió el encargado |
| `clienteFinal` | Cliente B2C | Va a `PantallaExplorar` |
| plataforma (flag) | Dueño de Fluix | `es_plataforma_admin` + claim `plataforma_admin`: gestionar cuentas, `grafo_app`, TPV de todos los negocios |

Una cuenta con `rol: propietario` sin `es_plataforma_admin` (clientes creados antes del
cambio) se trata como `admin` en la app (`PermisosService`) y en las reglas (`getRol()`);
`npm run migrate:roles` deja los datos coherentes. La app ya no se «autopromociona» de rol
al cargar la sesión. Módulos ocultos para todos salvo el propietario: `modulosOcultosApp`
(hoy `whatsapp`).

Datos que mandan sobre el rol en `usuarios/{uid}`: `rol`, `empresa_id`, `empresa_ids[]`
(multi-sede), `modulos_permitidos[]`, `es_plataforma_admin`, `activo`. Los claims
`nivel_jerarquico` y `departamento_id` (CF `actualizarClaimsEmpleado`, roles personalizados
`roles_empresa`) **ya no dan permisos** en las reglas: lo que antes daba el nivel ≤ 2 (ver
fichajes y nóminas del equipo) ahora es del rol `encargado` (fichajes sí, nóminas ajenas no).
`npm run migrate:tpv` lista a quién afecta. ⚠️ Los permisos marcados en `roles_empresa`
(`aprobar_vacaciones`, `ver_nominas_equipo`…) siguen sin aplicarse en ningún sitio.

La empresa propietaria de la plataforma se identifica con una constante en
`core/constantes/constantes_app.dart` (`empresaPropietariaId`).

### 4.2 Resolución de acceso a un módulo

`ResultadoAccesoModulo { permitido, upgradeRequerido, sinAcceso, suscripcionInactiva }`.
Un módulo se muestra si: (a) está en los módulos activos de la empresa (plan base + packs +
add-ons + `modulos_override`), (b) la suscripción es válida y (c) el rol/`modulos_permitidos`
lo permiten. Si falta el pack se ofrece `PantallaUpgradeModulo`.

### 4.3 Reglas de Firestore (`firestore.rules`, ~1.890 líneas)

* **Denegación por defecto** al final (`match /{document=**} { allow read, write: if false; }`).
* Helpers clave: `perteneceAEmpresa`, `esAdminOPropietario` (titular), `esEncargado`,
  `esEncargadoOSuperior`, `esStaffOSuperior`, `esPlataformaAdmin`, `staffTieneModulo`
  (nunca `MODULOS_VETADOS_STAFF`: clientes, tpv, whatsapp), `puedeVerModulo` (el encargado,
  con `MODULOS_ENCARGADO()`), `tpvContratado`. `esJefeOSuperior` se retiró.
* **Encargado en las reglas:** se cambió `esAdminOPropietario` por `esEncargadoOSuperior` solo
  en TPV (`mesas`, `comandas`, `contadores`, `tpvs_personalizados`, `aperturas_caja`,
  `cierres_caja`), `clientes`, `fichajes` (+`historial`, `audit_log`), `vacaciones`,
  `horarios_empleados`, `productos`/`catalogo`, `valoraciones` y VeriFactu (`registros_*`,
  `facturas_verifactu`, `cola_verifactu`, `eventos_verifactu`: leer y crear). En
  `facturas` el encargado lee y crea/actualiza solo `tipo == 'venta_directa'` si
  `tpvContratado`; en `configuracion` escribe solo `tpv_zonas`, `peluqueria_tema`, `tpv` y
  el contador `facturacion`. Lista `usuarios` solo filtrando por `empresa_id` de sus sedes.
  Tests: `tests/firestore_rules/encargado_tpv.test.js`.
* **TPV por pantallas:** `empresas/{id}/tpv_pantallas/*` lo escriben solo las CF; lo leen
  titular y encargado. `empresas/{id}/pines_tpv/{uid}` guarda el **hash** del PIN de cobro
  (lo fija el propio empleado o el titular/encargado; solo lo leen titular y encargado).
* **Planes en las reglas:** `accesoModuloPremium(empresaId, packId)` y
  `accesoAddonPremium(...)` consultan `empresas/{id}/suscripcion/actual`
  (`packs_activos`, `addons_activos`, `modulos_override`, `es_demo`, `estado ∈ {ACTIVA, PRUEBA}`).
  La plataforma y las cuentas demo pasan siempre.
* **Anti-escalada:** en `usuarios/{id}` un usuario **no puede cambiar** su `rol`,
  `empresa_id` ni `es_plataforma_admin`. (Por eso `PermisosService` intenta corregir el rol
  en cliente pero esa escritura se rechaza y se ignora.)
* **Sedes (`empresa_ids`):** nadie cambia las suyas. Un admin/propietario solo añade o quita
  a sus empleados sedes a las que **él** tiene acceso (`misSedes()`,
  `cambioDeSedesPermitidoParaAdmin`), y no puede modificar ni borrar al `propietario` ni a un
  admin de plataforma. El campo antiguo `empresas_acceso` está bloqueado y `authGuard` ya no lo
  acepta. La plataforma asigna cualquier sede. Tests: `tests/firestore_rules/usuarios_sedes.test.js`.
* **Alta de cuentas (fase 1, sección 19):**
  * `empresas/{id}` → `create` **solo la plataforma** (más la empresa demo, solo *debug*).
  * Auto-registro en `usuarios/{uid}` → **solo `rol: clienteFinal` con `empresa_id: ''`**.
    Se eliminaron las vías que dejaban entrar como `staff`/`empleado` en una empresa ajena y
    como `admin` por coincidencia (sin verificar) con el correo de la empresa.
  * El admin/propietario de una empresa **sí** puede crear usuarios de **su** empresa
    (alta de empleados desde el módulo Empleados), nunca con rol `propietario`.
  * `empresas/{id}/suscripcion/*` → la empresa **solo lee**; escriben la plataforma y las
    Cloud Functions (Admin SDK). Antes el admin de la empresa podía ponerse `ACTIVA` o `es_demo`.
  * Verificado en el emulador de Firestore: 14/14 casos; con las reglas anteriores 6 eran brechas.
* 31 reglas de lectura pública (`allow read: if true`) para contenido web: formularios de
  reserva, `configuracion/reservas`, `popup_web`, `pack_seleccion`, blog, catálogo web, etc.
* `empresas/{id}`: `get` público (necesario para el formulario de reservas), `list` solo plataforma.

### 4.4 Multi-empresa y multi-sede

* **Multi-tenant:** todo cuelga de `empresas/{empresaId}/...`. El aislamiento depende
  **solo de las reglas** (no hay backend intermedio para las lecturas).
* **Multi-sede** (`features/multisede`): un usuario con `empresa_ids` de 2+ empresas elige
  sede (`SelectorSedeScreen`); la sede activa se guarda en `SharedPreferences` y
  `MultisedeService.obtenerEmpresaActiva()` la devuelve. Se puede cambiar desde el dashboard.
* **Modelo de alta (decisión de negocio):** **solo la plataforma crea cuentas de empresa**
  (Gestión de cuentas). Quien se registra en la app es siempre **cliente final**
  (`form_registro_modal`, `rol: clienteFinal`, sin empresa → `PantallaExplorar`). La plataforma
  asocia a la persona con la empresa ya preparada. Los empleados los da de alta el admin de cada
  empresa desde el módulo Empleados (crea la cuenta con una app secundaria de Firebase y manda un
  correo para fijar la contraseña).
* **Código de registro de empresa no usado:** `pantalla_login_temp.dart`, `FormularioLogin`
  (`formulario_login.dart`), `PantallaRegistro`/`formulario_registro_simple`,
  `PantallaRegistrarEmpresaSocial` y el flujo de **invitación por enlace**
  (`invitaciones/{token}`, `InvitacionesService`, `PantallaRegistroInvitacion`): nadie crea
  invitaciones y las pantallas no son alcanzables desde el login real (`pantalla_login.dart`).
  ⚠️ `InvitacionesService._generarToken` genera tokens predecibles (basados en la hora).

---

## 5. Planes, packs y módulos

> **Modelo comercial actual (decisión de negocio, nov. 2026):** ya **no hay precios fijos**.
> Cada empresa paga según un **presupuesto a medida**. El acceso depende de que la empresa haya
> pagado, y eso lo marca **la plataforma a mano** desde **Gestión de cuentas**, igual que los
> **módulos por empresa** (`suscripcion/actual.modulos_override`, única fuente). Desde la fase 2 el
> panel ya no usa packs ni precios fijos (`estado`, `fecha_fin` = pagado hasta, `precio_acordado`,
> `periodicidad`, subcolección `pagos`; sección 19). Los packs y precios de esta sección son el
> **modelo antiguo**, que solo sigue en el código (`planes_config.dart`, `planesConfigV2.ts`, reglas
> con `packs_activos` para cuentas antiguas).

Definición en **dos sitios** que deben coincidir:
`lib/core/config/planes_config.dart` (Flutter) y `functions/src/planesConfigV2.ts` (backend).

| Elemento | Id | Precio/año | Módulos que desbloquea |
|---|---|---|---|
| Plan base (Core) | `basico` | 310 € | dashboard, reservas, clientes, servicios, empleados, valoraciones, estadisticas, contenido_web (web), plantillas_pdf |
| Pack Gestión | `gestion` | 370 € | facturacion, vacaciones, fichaje, operaciones (según la app). **El TPV ya no va en el pack** (ver abajo) |
| Pack Fiscal AI | `fiscal` | 430 € | fiscal, contabilidad, verifactu |
| Pack Tienda Online | `tienda` | 490 € | pedidos |
| Bundle Gestión + Fiscal | — | −100 € (total 700 €) | — |
| Add-on WhatsApp | `whatsapp` | 50 € | whatsapp |
| Add-on Nóminas | `nominas` | 310 € | nominas |
| Add-on Tareas | `tareas` | por definir | tareas |
| Add-on Comandas (TPV bar) | `comandas` | por definir | tpv |
| **TPV por pantallas** | `tpv_pantallas` (número) | **a medida** | tpv: N pantallas abiertas a la vez |

**TPV por pantallas (03/12/2026).** El TPV se vende por pantallas abiertas a la vez, con
presupuesto a medida por cliente. La plataforma fija el número en
`suscripcion/actual.tpv_pantallas` desde Gestión de cuentas → Presupuesto
(`CobroMedidaService.guardarPresupuesto`). La app no calcula precios. Al abrir el TPV la app
pide plaza (CF `abrirPantallaTpv`), manda un latido cada minuto (`latidoPantallaTpv`) y la
libera al salir (`cerrarPantallaTpv`); sin latido 3 min la plaza se libera sola. El titular o
encargado puede `cerrarOtrasPantallasTpv`. Lógica pura y tests en
`functions/src/tpv/pantallasLogica.ts` (`npm run test:tpv`). **Transición:** sin número fijado,
quien tenía el TPV por el Pack Gestión o `modulos_override` tiene 1 pantalla
(`npm run migrate:tpv -- --aplicar` lo deja escrito). Sin conexión la app deja trabajar
(control comercial, no candado: una app manipulada podría saltárselo).

**Cálculo:** `modulosActivos = base + packs + addons`. Estado en
`empresas/{id}/suscripcion/actual`. CFs: `actualizarPlanEmpresaV2`, `actualizarModulosSegunPlan`,
`migracionPlanesV2`, `crearCuentaConPlan` (alta desde plataforma). El cobro es con **Stripe**
(webhooks `stripeWebhook` → `checkout.session.completed`, `invoice.paid`,
`customer.subscription.updated/deleted`) y la CF programada `verificarSuscripciones`
(diaria) marca el vencimiento.

⚠️ **Incoherencias entre app y backend (verificadas):**

| Concepto | `planes_config.dart` (app) | `planesConfigV2.ts` (backend) |
|---|---|---|
| Nombre del plan base | «Core» | «Plan Base» |
| `citas` en plan base | no está | sí está |
| `plantillas_pdf` en plan base | sí | no |
| Módulos del Pack Gestión | facturacion, vacaciones, tpv, fichaje, operaciones | solo facturacion, vacaciones |
| Add-on `comandas` | existe | no existe |

Además las reglas de Firestore mapean `gestion → {vacaciones, fichaje, facturacion}` (el TPV salió del pack).
Hasta unificarlo, un cálculo hecho en el backend puede dar menos módulos que en la app.

---

## 6. Modelo de datos: Firestore y Storage

### 6.1 Colecciones de primer nivel

| Colección | Contenido |
|---|---|
| `usuarios/{uid}` | Perfil, rol, empresa(s), flags. Subcolecciones: `documentos`, `otps_firma`, `notificaciones`, `monedero/…/transacciones`, `trofeos`, `canjes`, `tarjetas_sellos`, `favoritos`, `actividad`, `embargos`, `bajas_laborales`, `historial_salarial`, `ausencias`, `renovaciones`, `datos_bancarios`, `prefs`, `configuracion` |
| `empresas/{empresaId}` | **Núcleo multi-tenant** (6.2) |
| `negocios_publicos/{id}` | Ficha pública B2C: `reservas`, `checkins`, `qr_canjes`, `flash_slots`, `valoraciones`, `servicios`… |
| `vacaciones/{empresaId}` | `solicitudes`, `saldos` |
| `invitaciones/{token}` | Invitaciones de alta |
| `notificaciones/{empresaId}/items` | Bandeja de notificaciones |
| `notificaciones_reservas`, `flash_slots_notificaciones` | Colas que disparan CFs |
| `contacto_soporte` | Mensajes de soporte |
| `auditoria/{empresaId}/accesos`, `intentos_fallidos` · `login_intentos/{email}` | Auditoría y fuerza bruta |
| `pdf_templates` (raíz) | Plantillas PDF activas (la subcolección es legado, solo lectura) |
| `platform`, `companies`, `users` | Colecciones menores/heredadas |

### 6.2 `empresas/{empresaId}` — subcolecciones principales

Las colecciones más usadas desde la app (nº de referencias en `lib/`): `configuracion` (134),
`reservas` (78), `pedidos` (68), `clientes` (62), `servicios` (54), `mesas` (44), `facturas` (43),
`catalogo` (41), `tareas` (40), `valoraciones` (38), `estadisticas` (36), `empleados` (31),
`comandas` (31), `contenido_web` (30), `suscripcion` (26), `nominas` (24).

| Dominio | Subcolecciones |
|---|---|
| Reservas/citas | `reservas` (modelo unificado), `citas`, `config_reservas`, `cabinas`, `profesionales`, `turnos_walkin`, `flash_slots` |
| Clientes | `clientes`, `interacciones`, `actividad`, `_fusion_snapshot` |
| Facturación | `facturas`, `facturas_recibidas`, `albaranes_recibidos`, `facturas_recurrentes`, `facturas_verifactu`, `registros_verifactu`, `eventos_verifactu`, `cola_verifactu`, `contadores`, `proveedores`, `gastos`, `remesas_sepa` |
| Fiscal | `fiscal_transactions`, `fiscal_documents`, `fiscal_extractions`, `fiscal_transaction_history`, `modelos_fiscales`, `modelos111/115/130/180/190/390`, `cache_contable`, `certificados_historial` |
| TPV | `mesas`, `comandas`, `aperturas_caja`, `cierres_caja`, `caja_diaria`, `tpvs_personalizados`, `zonas_tpv`, `categorias_tpv`, `documentos_tpv`, `resumenes_diarios_tpv`, `importacionesTpv`, `cupones`, `vales`, `devoluciones`, `menu_semanal`, `menu_plantillas` |
| Catálogo/pedidos | `catalogo`, `productos`, `categorias_catalogo`, `colecciones_catalogo`, `movimientos_stock`, `historial_precios`, `pedidos`, `pedidos_whatsapp`, `pedidos_web_nazari`, `descargas_ebook`, `chats_bot`, `bot_respuestas` |
| Personal | `empleados`, `empleados_fichaje`, `fichajes` (+`historial`, `audit_log`), `nominas`, `nominas_empleados`, `finiquitos`, `horarios_empleados`, `roles_empresa`, `departamentos`, `equipos`, `convenios`, `pluses`, `festivos` |
| Tareas | `tareas` (+`mensajes`, `adjuntos`), `registros_tiempo`, `equipos`, `sugerencias` |
| Web/CMS | `contenido_web`, `web_secciones`/`secciones_web`, `config_web`, `blog` (+`versiones`), `blog_categorias`, `autores`, `catalogo_web`, `galeria_web`, `eventos`, `carta_web`, `contacto_web`, `suscriptores_web`, `campanas_email`, `seleccion_nazari`, `libros` |
| Valoraciones/Google | `valoraciones`, `resenas`, `google_reviews`, `gmb_snapshots`, `gmb_respuestas`, `rating_historial`, `cuentas_google`, `pendientes_valorar` |
| Plataforma | `suscripcion/actual`, `estadisticas`, `historico_diario`, `analytics_visitas`, `dispositivos` (tokens FCM), `integraciones`, `backups`, `alertas_despacho`, `vehiculos_cad`, `pdf_config`, `pdf_templates` |

### 6.3 `empresas/{id}/configuracion/{doc}` — documentos de configuración

`modulos`, `fiscal`, `verifactu`, `certificado_verifactu`, `certificado_digital`,
`facturacion`, `facturacionTpv`, `tpv`, `tpv_cobro`, `tpv_zonas`, `pagos`, `reservas`,
`reservas_web`, `formulario_contacto`, `popup_web`, `web_avanzada`, `web_modulos`,
`web_version`, `seo_web`, `contenido_web`, `pack_seleccion`, `orden_autores`, `widgets`,
`vacaciones`, `vacaciones_carryover`, `ausencias_nomina`, `staff_config`, `general`,
`propietario`, `clientes`, `etiquetas_clientes`, `peluqueria_tema`, `pdf`, `gmb_config`,
`google_reviews`, `alertas_resenas`, `whatsapp_bot`, `whatsapp_templates`, `bot`,
`integraciones`, `api_keys`, `suscripcion`, `caja` (contador del Z-report).

⚠️ **Cualquier miembro de la empresa (incluido `staff`) puede leer TODA la colección
`configuracion`** (regla `perteneceAEmpresa`), y ahí se guardan credenciales (sección 16).

### 6.4 Firebase Storage (`storage.rules`, 301 líneas)

Rutas: `avatares/`, `usuarios/{uid}/`, `empleados/{empresaId}/{empleadoId}/`,
`empresas/{id}/` (zonas `public/`, `catalogo/`, `catalogo_web/`, `autores/`… con lectura
pública), `negocios_publicos/{id}/`, `cache/` (JS de caché de webs), `ebooks/`,
`manuscritos/`, `convenios/`, `templates/` (PDF oficiales AEAT), `plataforma/`.
Bucket: `planeaapp-4bea4.firebasestorage.app`.

---

## 7. Módulos de la aplicación (detalle)

Tamaños: nº de ficheros y líneas en `lib/features/<módulo>`. «Docs» = documentos que
genera o consume. «Plan» = qué pack lo desbloquea.

### 7.1 Autenticación (`autenticacion`, `registro`, `onboarding`) — 11 / 3.720 · 6 / 1.863 · 1 / 830
* **Qué hace:** login (correo/contraseña, **Google, Apple**, **biometría**, **2FA**),
  recuperación de contraseña (CF `sendResetPasswordEmail`, correo vía Resend) y **registro de
  cliente final** (el único registro alcanzable; ver 4.4).
* **Onboarding (tras la fase 1):** lo ve el **cliente** cuando la plataforma se lo activa.
  Las cuentas creadas desde Gestión de cuentas nacen con `onboarding_completado: true`; el botón
  **«Activar onboarding (entregar)»** de cada tarjeta lo pone a `false`. Los 4 pasos (negocio,
  primer servicio, horarios, web) se rellenan con los datos actuales; solo se guardan los campos
  con valor; **no escribe la suscripción ni `configuracion/modulos`**; la respuesta de «web» se
  guarda como dato informativo (`web_interes`). Al terminar: `onboarding_completado: true` y
  `onboarding_completado_en`.
* **Servicios:** `services/auth/` (`auditoria`, `biometria`, `dos_factores`, `fuerza_bruta`,
  `invitaciones`, `sesion`, `token_refresh`), `apple_auth_service`.
* **Backend:** CFs `verificarLoginIntento` (HTTP, anti fuerza bruta), `enviarOtpSms` /
  `verificarOtpSms` (Twilio), `inicializarEmpresa`, `onInvitacionCreada`,
  `actualizarClaimsEmpleado` (claims de jerarquía).
* **Datos:** `usuarios`, `empresas`, `invitaciones`, `contadores`, `login_intentos`, `auditoria`.
* ⚠️ `crearEmpresaHTTP` (HTTP sin autenticación) está **marcada como deshabilitada por
  seguridad** en el código; `inicializarEmpresa` (callable) la sustituye.

### 7.2 Dashboard (`dashboard`) — 69 / 65.109 (el mayor)
* **Qué hace:** hub de la app. KPIs, briefing diario (`briefing_service` + `ia_service`),
  alertas fiscales (vencimientos), widgets configurables (`widget_manager_service`,
  `configuracion/widgets`), buscador global, bandeja de notificaciones, tarjetas por módulo,
  próximos días, cobertura de equipo, estadísticas, gestión de negocios (plataforma), grafo
  de la app y **todo el CMS web** (ver 7.15) porque vive en esta carpeta.
* **Conexiones:** instancia todos los demás módulos (sección 3.3). Importa de
  `features/fichajes`. Llama CFs `auditarStripeCatalogo`, `publicarRespuestaGoogle`,
  `migrarDatosNazariDesdeWeb`.
* **Docs:** importación desde Excel/CSV, exportaciones puntuales, XML (pruebas VeriFactu
  en `verifactu_test_screen`).

### 7.3 Clientes (`clientes`) — 5 / 3.259
* Ficha, **importación CSV** (`importacion_clientes_service`), **detección y fusión de
  duplicados** (`fusion_clientes_service` con `_fusion_snapshot` para deshacer),
  **clientes silenciosos** (sin actividad > umbral, por defecto 90 días —
  `cliente_estado_service` calcula Contacto/Activo/Inactivo mirando facturas, reservas y
  pedidos), acciones masivas (`bulk_actions_service`), exportación CSV.
* **Backend:** triggers CRM `onNuevoClienteCRM`, `onReservaCRM`, `onFacturaCRM`,
  `onPedidoCRM`… (`automaciones_clientes.ts`) actualizan estadísticas y estado del cliente;
  CFs `enviarEmailBienvenidaCliente`, `recalcularStatsCliente`.
* **Plan:** base.

### 7.4 Reservas y citas (`reservas`, `reservas_cliente`, `reservas_publicas`, `flash_slots`)
* **Un único módulo Reservas** (`features/reservas`), fuera de Web: ve **todos los canales**
  (web, Explorar, WhatsApp, teléfono, manual, TPV) con filtro por canal y profesional, aviso
  de pendientes y Aceptar/Rechazar en la tarjeta. Web → «Reservas» solo enlaza aquí
  (`AccesoReservasWeb`) y a la configuración.
  * `modelo/reserva_vista.dart`: lee cualquier formato antiguo (estado en mayúsculas o
    minúsculas, `fecha_hora` Timestamp o texto, `nombre_cliente`/`cliente_nombre`…) y lo
    presenta en el **formato único** (estado en minúsculas). Espejo de
    `functions/src/reservas/modelo.ts`.
  * `servicios/reservas_service.dart`: lectura combinada (Timestamp + texto, hasta la
    migración), `cambiarEstado` (minúsculas) y `crearManual` vía la callable `crearReserva`.
  * La app ya **no** da de alta clientes ni escribe avisos: lo hace el backend.
* **Puerta única de entrada** (`functions/src/reservas/crearReserva.ts`): `crearReserva`
  (callable: Explorar y negocio) y `crearReservaWeb` (HTTP para webs sin cuenta, límite por IP).
  Explorar (`booking_sheet`, `formulario_reserva_factory`) reserva por `crearReserva`; las webs
  (`web/reservas_widget.js`, `web/reservas.js`, `web/fluix_script_universal.js`, el SDK generado
  `fluix-sdk.js` y la web Flutter `/reservar`) por `crearReservaWeb`.
  ⚠️ Los scripts **pegados** en webs de clientes (copias de `wordpress-integration/`,
  `public_web_visor/`) siguen escribiendo directamente en Firestore, por eso la regla de creación
  sin login sigue abierta. `notificarReserva` registra qué negocios reciben aún reservas así en
  `plataforma/reservas_legado/empresas/{empresaId}`; cuando esté vacío se puede cerrar la regla.
* **Explorar — «Mis reservas»** (`reservas_cliente/pantallas/mis_reservas_screen.dart`):
  próximas e historial con el estado que da el negocio (esperando confirmación, confirmada con
  su mensaje, rechazada con motivo), cancelación por el cliente (`cancelada_por: 'cliente'`,
  el negocio recibe «Cancelada por el cliente») y acceso desde el perfil, la bandeja y las push
  (marcadas `para: 'cliente'`). `vincularMisReservas` asigna a la cuenta las reservas web hechas
  con el mismo email **verificado**. Explorar arranca `NotificacionesService` para registrar el
  token del cliente (antes ninguna push llegaba al cliente).
* **Canal único de avisos** (`reservas/notificarReserva.ts`): un trigger decide qué avisar
  según el evento (nueva/confirmada/cancelada/completada). Negocio: bandeja + push (solo a
  quien tiene el módulo) + email (`configuracion/propietario.correo_reservas` o
  `negocios_publicos.emailNotificaciones`). Cliente: cuenta Explorar → app + push; sin cuenta →
  email. Recordatorio 24 h: `recordatoriosReservas`. CRM: `reservas/crm.ts` (por cuenta, email o
  teléfono; guarda `cliente_id`).
* **Confirmación automática o manual:** `config_reservas/config.requiere_confirmacion`
  (por defecto `false` = automática). Se edita en Reservas → Configuración → Web y en Ajustes
  del propietario; vale para todos los canales.
* **Migración pendiente:** `cd functions && npm run migrate:reservas -- --aplicar` tras publicar
  la app nueva (pasa estados a minúsculas y fechas a Timestamp).
* **Flash slots** (`flash_slots`): ofertas de última hora; `expirarFlashSlots` (cada 5 min),
  `onNuevoFlashSlot` notifica a clientes.
* **Integraciones:** Google Calendar (`google_calendar_service`, OAuth del usuario),
  sincronización de servicios B2B ↔ B2C (`sincronizacion_servicios_service`, bidireccional).
* **Docs:** emails HTML; Google Calendar. **Plan:** base.
* Los 12 triggers antiguos (`onNuevaReserva`, `onReservaCreatedCRM`, `onNuevaReservaEmail`,
  `onReservaConfirmada`…) se sustituyeron por `notificarReserva` (sin avisos duplicados).

### 7.5 Servicios (`servicios`) — 1 / 903
Catálogo de servicios del negocio; importación CSV; sincroniza con el negocio público.

### 7.6 Empleados (`empleados`) — 19 / 13.138
* Alta/gestión (`modulo_empleados_screen`), **portal del empleado**
  (`portal_empleado_screen`), **roles de empresa** y **departamentos** (jerarquía),
  configuración de módulos y acceso de `staff`, baja de empleado (`baja_empleado_service`:
  genera finiquito, saldo de vacaciones, notificaciones).
* **Servicios relacionados:** `antiguedad_calculator`, `it_service` (bajas laborales),
  `embargo_calculator`, `salario_service`, `alertas_contrato_service` (renovaciones),
  `documentos_empleado_service`, `certificado_firma_service`.
* **Backend:** CF `crearEmpleadoConCredenciales` (no tiene llamador en el cliente),
  `actualizarClaimsEmpleado`.
* **Docs:** PDF y CSV de listados. **Plan:** base.

### 7.7 Fichajes (`fichaje`, `fichajes`) — 2 / 1.069 · 17 / 8.133
* Registro de **entrada/salida** del empleado (`pantalla_fichaje`, `pantalla_fichaje_empleado`),
  gestión y corrección por el admin (`gestion_fichajes_screen`), **resumen mensual** por
  empleado, historial y `audit_log` de cambios.
* **Docs:** **PDF** del registro de jornada (3 puntos de generación); CF
  `enviarInformeFichajes` lo envía por correo.
* **Datos:** `fichajes` (+`historial`, `audit_log`), `empleados_fichaje`.
* **Conexión:** alimenta nóminas y `alertas_despacho` (módulo Operaciones).
* ⚠️ Hay dos carpetas casi homónimas (`fichaje` y `fichajes`). **Plan:** Gestión.

### 7.8 Vacaciones y ausencias (`vacaciones`) — 7 / 3.972
* Solicitudes (`vacaciones_screen`), aprobación y **saldos**; **festivos** locales y
  nacionales (`festivos_service` consulta `date.nager.at`; CF `importarFestivosEspana`);
  configuración por convenio; **cobertura de equipo** (conflicto si ≥ 50 % del equipo
  ausente y al menos 2 empleados — `cobertura_equipo_service`); ausencias que descuentan
  en nómina (`ausencias_nomina_service`).
* **Programadas:** `scheduledAlertaCobertura` (07:00), `scheduledExpiracionCarryover`
  (08:00), `scheduledCierreAnualVacaciones` (31/12 23:59). Trigger `onVacacionEstadoCambiado`.
* **Plan:** Gestión.

### 7.9 Nóminas, finiquitos y SEPA (`nominas`, `finiquitos`) — 10 / 4.622 · 5 / 2.650
* **Cálculo de nómina 2026** (`nominas_service`, 1.511 líneas): cotizaciones a la Seguridad
  Social (contingencias comunes 4,70 % trabajador, **MEI 2026**: 0,15 % trabajador + 0,75 %
  empresa), **IRPF progresivo** con tarifas autonómicas y reducciones (arts. 19/20 LIRPF),
  horas extra, **embargos**, pluses y categorías por **convenio colectivo**
  (`convenio_firestore_service`, 1.971 líneas), complementos, YTD del empleado, ausencias,
  regularización de IRPF, costes de empresa. Estados: borrador → aprobada → pagada.
* **Generación masiva** por mes, edición de borradores, notificación al **portal del
  empleado**, revisión por el empleado (`revision_nomina_empleado_screen`), firma
  (`firma_service`).
* **Finiquitos:** calculadora (`finiquito_calculator`), autorrelleno desde nóminas,
  carta de cese, certificado de empresa, firma del empleado; CF
  `enviarDocumentacionFiniquito`.
* **Docs:** **PDF de nómina** (`nomina_pdf_service`, 1.303 líneas), **PDF de finiquito**,
  **carta de cese**, **certificado de empresa**, **remesa SEPA** (XML `pain.001.001.03`,
  Cuaderno 34 — `sepa_xml_generator`), **fichero TC2/AFI** para Sistema RED/Siltra
  (`tc2_generator`), CSV mensual, **Modelo 111** (PDF y posicional AEAT) y **Modelo 190**.
* **Tests:** `nominas_service_test`, `finiquito_calculator_test`, `embargo_calculator_test`,
  `regularizacion_irpf_test`, `sepa_xml_test`, `modelo111/190_test`.
* **Plan:** add-on Nóminas (310 €/año).

### 7.10 Tareas (`tareas`) — 9 / 4.509
* Tareas con **tipos** (normal, checklist, incidencia, proyecto), **prioridades**
  (urgente→baja), **estados** (pendiente, en progreso, en revisión, completada, cancelada),
  roles (administrador, manager, empleado), **equipos**, comentarios, **adjuntos**,
  **recurrencia** (`recurrencia_service`), **registro de tiempo** (`tiempo_tarea_service`,
  reporte de tiempo) y convertir sugerencias en tareas.
* **Backend:** `onTareaAsignada` (push), `scheduledGenerarTareasRecurrentes` (06:00),
  `scheduledRecordatoriosTareas` (cada hora), `scheduledTareasVencenHoy` (09:00).
* **Plan:** add-on Tareas (precio por definir).

### 7.11 Pedidos, catálogo y WhatsApp (`pedidos`) — 19 / 11.175
* **Catálogo de productos** (`catalogo`, variantes y atributos, stock con
  `movimientos_stock`, historial de precios, importación CSV), **pedidos** (nuevo y legado),
  **pedidos de WhatsApp** y **chatbot de WhatsApp**.
* **Chatbot:** webhook CF `whatsappWebhook` (Meta WhatsApp Cloud API) → historial en
  `chats_bot` → **Claude** (`claude-sonnet-4-20250514`, con *tools*) responde y dispone de la herramienta `crear_pedido` para registrar el pedido cuando el cliente
  lo confirma; configuración en `configuracion/whatsapp_bot` (`phone_number_id`, `access_token`,
  `verify_token`). CFs `cambiarEstadoChatBot`, `enviarMensajeAdminWhatsApp`,
  `enviarPlantillaWhatsApp`.
* **Facturación:** `onNuevoPedidoGenerarFactura` crea la factura del pedido.
* **Docs:** PDF/factura, mensaje wa.me. **Plan:** pack Tienda (`pedidos`) y add-on WhatsApp.

### 7.12 TPV (`tpv`, `modulos/tpv_bar`, `widgets/tpv`) — 31 / 42.344 (48.117 con widgets)
* **Tres TPV** según `configuracion/tpv.tipo_tpv` (por defecto `bar`):

| Tipo | Pantalla | Líneas | Particularidades |
|---|---|---|---|
| `bar` / restaurante | `TpvRootScreen` | 8.567 | **Mesas** y plano (`plano_mesas_screen`, `floor_plan_widget`), **comandas**, **pantalla de cocina**, cobro dividido, fiados |
| `peluqueria_estetica` | `TpvPeluqueriaScreen` | 11.209 | Agenda con profesionales/cabinas, citas, turnos walk-in, fichas de cliente |
| `tienda` | `TpvTiendaScreen` | 6.021 | Venta rápida, catálogo, escáner de código de barras |

* **Comunes:** apertura de turno y **arqueo**, **cierre de caja** (`cierre_caja_service`;
  CF `cerrarCaja` con transacción: **número Z correlativo sin huecos** en
  `configuracion/caja`, desglose de IVA 4/10/21 %, `serverTimestamp`), devoluciones,
  cupones, descuentos por línea, retención de pedidos (*hold*), historial de tickets,
  importación de ventas CSV (`importar_ventas_csv_screen`) y de catálogo CSV, caja rápida,
  multi-TPV (`tpv_gestion_multi_screen`), selector de negocio (solo plataforma).
* **Facturación del TPV** (`configuracion/facturacionTpv`): `ModoFacturacionTpv` =
  `porVenta` | `resumenDiario` | `manual`; `TipoDocumentoTpv` = ticket | factura
  simplificada | factura completa. La CF `generarFacturasResumenTpv` (**23:30 Madrid**) crea
  una factura resumen diaria por empresa con modo `resumenDiario` a partir de los pedidos
  pagados sin facturar.
* **Impresión:** PDF/`printing` (`impresora_service`), **ESC/POS por Bluetooth** en móvil
  (`impresora_bluetooth_service`, `blue_thermal_printer`) y **COM/TCP (puerto 9100)** en
  Windows (`impresora_windows_service`). Render del documento en `tpv_document_renderer`.
* **Cobro con tarjeta:** `terminal_fisica_service` (SumUp). **Offline:** `offline_queue_service`.
* **Docs:** ticket, factura simplificada/completa (PDF), Z-report, CSV/Excel.
* El selector de todos los TPV es solo para la plataforma (`_esSuperAdminTpv` en
  `pantalla_dashboard.dart`: `esPropietario || esPropietarioPlatforma`).
* **Licencia y PIN:** todos los sitios que abren un TPV usan `envolverTpvConLicencia`
  (`widgets/puerta_pantalla_tpv.dart`): `PuertaPantallaTpv` (plaza de pantalla,
  `services/tpv/pantalla_tpv_service.dart`) + `BarraOperadorTpv` («Cobra: …», cambiar con PIN,
  `services/tpv/operador_tpv_service.dart`). Las ventas guardan en `camarero_uid` al empleado
  identificado con PIN (`OperadorTpvService.uidCobro`) o, si no hay, a la cuenta que abrió el
  TPV. El PIN se fija en el portal del empleado («PIN de cobro del TPV»). Los PIN del kiosko de
  fichaje (`empleados_fichaje.pin`) son otros y ⚠️ siguen en claro y legibles por toda la empresa.
* **Plan:** TPV por pantallas (`tpv_pantallas`, a medida). Ver sección 5.

### 7.13 Facturación y contabilidad (`facturacion`) — 22 / 16.211
Ver sección 8 (flujo completo) y 9 (fiscal). Pantallas: `modulo_facturacion_screen`,
`formulario_factura_screen`, `detalle_factura_screen`, `formulario_rectificativa_screen`,
`formulario_factura_recibida_screen`, `formulario_albaran_recibido_screen`,
`pantalla_contabilidad`, `resumen_fiscal_screen`, `upload_invoice_screen`,
`pantalla_configuracion_fiscal_empresa`.

### 7.14 Fiscal (`fiscal`) — 20 / 9.380
Ver sección 9. Pantallas de cada modelo (303, 115, 130, 190, 200, 202, 349, 390),
calendario fiscal, historial de presentaciones, exportación, subida del certificado.

### 7.15 Contenido web / CMS (dentro de `dashboard`, `web`, `negocio_publico`)
> Guía completa y verificada (2026-11-30): **[`docs/MODULO_WEB.md`](MODULO_WEB.md)**.

* **Para qué:** Fluix actúa de **CMS** de las webs de los clientes (WordPress/Hostinger).
  Edita **secciones**, **blog** (editor Quill y editor tipo Word, versiones, programación de
  publicación, autores, categorías), **galería**, **carta/menú semanal**, **catálogo web**,
  **eventos**, **configuración web**, **SEO**, **popup**, **formulario de contacto** y
  **mensajes de contacto**, **campañas de email**, analítica de visitas (CF `registrarVisita`).
* **Cómo llega a la web del cliente** (verificado contra las 4 webs reales, ver
  [`WEBS_CLIENTES.md`](WEBS_CLIENTES.md)): hay **tres** mecanismos y cada web usa uno distinto:
  (a) `fluix.js` propio con lectura pública de Firestore (Nazarí, Acentuarte); (b) el **Fluix Web
  SDK** que genera la app (`_fluixWebSdk`, desplegado en Storage `empresas/{id}/fluix-sdk.js`;
  Taberna Juanita); (c) solo Cloud Functions (`catapan*`, Catapan). Los scripts de `web/`,
  `public_web_visor/` y `wordpress-integration/` son la versión genérica/manual, **no** lo que usan
  hoy las webs de clientes.
  Además: (d) la app (`publicarCacheWeb`) y las CFs de caché (`nazariCache`) regeneran **JS
  estáticos** en Storage `cache/*.js` (solo **Nazarí** los consume; `acentuarteCache` genera
  `acentuarte-data.js` que ninguna página carga); (e) `cdnPurge` invalida la CDN; (f) `webPush`
  avisa a suscriptores; (g) de las funciones HTTP de SEO/blog, las webs solo llaman a `ogProxy`
  (`generarSitemap`, `getBlogEntry`, `getBlogLista` y `registrarVisita` no las usa ninguna web: la
  analítica se escribe directamente en `estadisticas/*`).
* **Programadas:** `publicarBlogsProgramados` (cada 10 min) **y** `publicarPostsProgramados`
  (cada 15 min) ⚠️ dos planificadores para el mismo fin; `desactivarPreventaPasada`.
* **Plan:** base (`contenido_web`).

### 7.16 Negocio público y app B2C (`negocio_publico`, `explorar_negocios`, `perfil_cliente`, `valoraciones`, `fidelizacion`, `tienda_monedas`)
* **`negocio_publico`** (18 / 9.750): ficha pública del negocio en el marketplace
  (`negocios_publicos`), personalización de la app, promociones, términos, reseñas.
* **`explorar_negocios`** (4 / 3.565): app del **cliente final** — mapa (`flutter_map`),
  favoritos, notificaciones, GPS.
* **`reservas_cliente`**: reservar desde esa app. **`perfil_cliente`**: monedero, trofeos.
* **`fidelizacion`** (6 / 1.480): **tarjeta de sellos** con QR; el negocio escanea el QR del
  cliente (check-in) y el cliente canjea recompensas con otro QR. CFs `onCheckinFidelizacion`,
  `onCanjeRecompensa`, `marcarQRsExpirados` (cada hora), `verificarCaducidadSellos` (03:00).
* **Gamificación** (`trofeos`, `tienda_monedas`): trofeos que dan monedas
  (`onCitaCompletadaTrofeos`, `onResenaCreadaTrofeos`, `fanNumero1Job` el día 1 de cada mes)
  y una **tienda de monedas**.
* **`valoraciones`** (3 / 899) + Google: ver 7.17.

### 7.17 Reseñas y Google Business (`dashboard/…google…`, `services/google_*`, CFs `gmb*`)
* Conexión OAuth con Google Business Profile (`conectar_google_business_screen`,
  `gmb_auth_service`); **tokens en Secret Manager** (`gmbTokens.ts`, nunca en Firestore en claro).
* **Sincronización** de reseñas cada 30 min (`scheduledSincronizarResenas`), **respuestas
  pendientes** cada 5 min (`procesarRespuestasPendientes`), `publicarRespuestaGoogle`
  (con botón «responder en Google»), **alerta de reseñas negativas acumuladas** (24 h),
  **resumen semanal** (lunes 09:00), histórico de rating (`rating_historial`), KPIs y gráficos.
* Google Places API **eliminada** (coste sin valor): `google_reviews_service` solo gestiona las reseñas ya guardadas en Firestore.

### 7.18 Perfil, cuentas y configuración (`perfil`, `propietario`, `suscripcion`, `soporte`)
* **`perfil`** (7 / 10.241): datos de empresa, **certificado digital** (`gestion_certificado_screen`),
  **pantalla de pagos**, **auditoría de accesos**, **integraciones y API keys**
  (`integraciones_apis_popup`), **gestionar cuentas** (plataforma: crear cuenta con plan,
  presupuesto a medida, registrar pagos y «pagado hasta», suspender/reactivar, módulos por empresa,
  asociar clientes registrados, cobros pendientes y estadísticas — CFs `crearCuentaConPlan`,
  `listarCuentasClientes`, `obtenerStatsPlataforma`, `vincularPropietarioAEmpresaExistente`,
  `buscarClientePorCorreo`, `asociarClienteAEmpresa`), borrado de datos.
* **`suscripcion`**: `PantallaSuscripcionVencida`, `PantallaUpgradeModulo`.
* **`soporte`**: formulario de soporte (CF `onNuevoContactoSoporte`), exportación Excel.

### 7.19 Plantillas PDF (`pdf_templates`, `pdf_config`) — 9 / 3.994 · 5 / 1.101
**Motor de documentos configurable:** editor de plantillas por bloques
(`services/pdf/blocks`: cabecera, cliente, tabla, totales, QR, sello, texto), registro de
bloques y renderizador (`pdf_renderer`); `pdf_config` guarda logo, colores, textos legales.
Hay **dos motores**: el de bloques (`services/pdf/`, `pdf_template_service`) y el clásico
(`services/pdf_service.dart`, **4.829 líneas**, facturas con QR VeriFactu).

### 7.20 Operaciones / despacho de emergencias (`operaciones`) — 6 / 2.877
Módulo **CAD** pensado para empresas de ambulancias/emergencias: alertas de despacho
(`alertas_despacho`), vehículos (`vehiculos_cad`), pantalla CAD. CFs `onNuevaAlertaDespacho`
(notifica) y `enviarAlertaPruebaDespacho`. **Plan:** Gestión (`operaciones`).

### 7.21 Estadísticas
`estadisticas_service`, `estadisticas_cache_service`, `estadisticas_trigger_service`,
`actualizador_metricas_web`, `analytics_web_service`; colecciones `estadisticas`,
`historico_diario`, `analytics_visitas`. Botón «recalcular estadísticas» (CF
`recalcularStatsCliente`). **Plan:** base.

### 7.22 Notificaciones
Canales: **FCM** (`notificaciones_service`, tokens en `dispositivos`), **notificaciones
locales** y **Windows** (`notificaciones_windows_service`), **web push** (`webPush.ts`),
**email** (Resend, remitente `noreply@fluixtech.com`), **SMS** (Twilio), **WhatsApp** (Meta).
Bandeja interna en `notificaciones/{empresaId}/items`; `badge_service` cuenta pendientes.

---

## 8. Facturación y VeriFactu (flujo completo)

### 8.1 Documentos y numeración
* `TipoFactura`: pedido, venta_directa, servicio, rectificativa, proforma, albaran.
* `SerieFactura`: `fac`, `rect`, `pro`, `tpv`, `alb`.
* `EstadoFactura`: pendiente, pagada, anulada, vencida, rectificada. Presupuestos
  (`pro`): borrador, enviado, aceptado, rechazado, expirado.
* **Numeración:** `<prefijo>-<año>-<contador de 4 dígitos>`. Prefijos: `fac`→`F`, `rect`→`R`,
  `pro`→`P`, `tpv`→`TPV`, `alb`→`A` (ej. `F-2026-0001`). El contador es **transaccional**
  (`runTransaction`) y vive en `empresas/{id}/configuracion/facturacion`, con los campos
  `ultimo_numero_<serie>` y `anio_ultimo_<serie>` (reinicia cada año). Lo genera
  `FacturacionService._generarNumeroFacturaSerie`.
* **Rectificativas** con motivos normalizados (art. 15 RD 1619/2012: error en datos del
  destinatario, devolución total/parcial, descuento posterior, error de importes, art. 80
  LIVA, otros). Conversión proforma→factura y albarán→factura, duplicar, **facturas
  recurrentes**, detección de vencidas, criterio de IVA (caja/devengo) configurable.
* **Recibidas:** facturas y albaranes recibidos, manualmente o por **OCR/IA** (sección 9).
* Integración con **Holded** (`holded_service`) y exportación CSV/Excel de clientes y facturas.

### 8.2 Flujo VeriFactu

```
 Factura emitida (app)
   │  xml_payload_verifactu_builder + modelos_verifactu  → XML sin firmar
   │  hash_chain_service  → huella encadenada (registros_verifactu)
   │  qr_generator_service → QR de cotejo AEAT en el PDF
   ▼
 VerifactuFlowService.enviarFactura()
   ├─ CF firmarXMLVerifactu  (XAdES-BES con node-forge, certificado PKCS#12 de la empresa)
   └─ CF remitirVerifactu    (SOAP + mTLS a la AEAT)
        entorno por empresa: configuracion/verifactu.entorno  (por defecto "pruebas")
        pruebas:    https://prewww2.aeat.es/wlpl/TIKE-CONT/ws/SuministroInformacion
        producción: https://www2.aeat.es/wlpl/TIKE-CONT/ws/SuministroInformacion
        respuesta → estado: enviada | aceptada | rechazada | error  (+ CSV de la AEAT)
   ▼
 Si falla → cola_verifactu (estado "pendiente")
   └─ CF procesarColaVerifactu (cada 15 min, máx. 20 por ciclo, máx. 3 intentos;
        tras el 3.º → "error" permanente)
```

* **Certificado:** se sube en `subir_certificado_verifactu_screen` y
  `gestion_certificado_screen`; se guarda como `p12Base64` + contraseña en
  `empresas/{id}/configuracion/certificado_verifactu` (⚠️ sección 16). La CF
  `scheduledAlertaCertificado` (08:00) avisa de caducidad; `certificados_historial`.
* **Otras piezas:** `tsaFirma` (sellado de tiempo de documentos firmados),
  `politica_verifactu_2027`, `lgt_201bis_riesgos`, `representacion_verifactu`,
  `validador_verifactu`, `firma_xades_minima_validator`. Existen **dos firmadores**:
  el del backend (CF) y uno en Dart (`firma_xades_pkcs12_service`, 905 líneas).
* ⚠️ La app llama a **`anularFacturaVerifactu` y `verificarIntegridadCadena`**
  (`verifactu_service.dart`), pero **esas funciones no existen en el backend** →
  fallarán en ejecución. Revisar si la anulación y la verificación de cadena funcionan.
* ⚠️ Hay **dos** `verifactu_service.dart` (`services/` y `services/verifactu/`).
* **Tests:** `verifactu_hash_chain_test`, `firma_xades_minima_validator_test`,
  `politica_verifactu_2027_test`, `representacion_verifactu_test`.

---

## 9. Módulo fiscal y modelos AEAT

### 9.1 Dos «generaciones» de datos fiscales (⚠️ conviven)

| | Legado | Nuevo |
|---|---|---|
| Colecciones | `facturas`, `facturas_recibidas` | `fiscal_transactions`, `fiscal_documents`, `fiscal_extractions` |
| Quién cálcula los modelos | Calculadoras **Dart** (`mod_303_service`, `mod115/130/180/200/202/390_calculator`…) | CF `calculateFiscalModel` (303, 111, 115, 202, 390, 190, 180, 347) |
| ¿La app lo usa? | **Sí** | **No** (la CF no tiene llamador; escribe en `fiscal_models/{modelo}_{periodo}`) |

`processInvoice` (la CF de OCR) escribe **en ambos lados** (`fiscal_transactions` y las
colecciones legado), por eso siguen sincronizadas.

### 9.2 Captura de facturas recibidas con IA (`processInvoice`)

```
app (upload_invoice_screen / fiscal_upload_service)
  └─ sube archivo a Storage + crea fiscal_documents (hash SHA-256 → detecta duplicados)
  └─ CF processInvoice
       1. descarga del bucket; pdf-parse / sharp (preproceso)
       2. Google Document AI (OCR + entidades con confianza)
       3. ocrPreprocessor + Claude (claude-sonnet-4-20250514, prompt V4 en español)
          → JSON: proveedor, NIF, nº factura, importes, IVA…
       4. validación (NIF, cuadre de importes, UE/divisa: tipo de cambio del BCE)
       5. confianza combinada  →  estado
            ≥ 92 %, sin errores, con NIF y nº de factura y total ≤ 3.000 €  → "posted" (auto)
            resto → "needs_review"
       6. escribe fiscal_extractions, fiscal_documents, fiscal_transactions
          y el registro legado en facturas / facturas_recibidas
```

La app trata la revisión en `invoice_result_screen`.

### 9.3 Modelos soportados

| Modelo | Cálculo (Dart) | Salida |
|---|---|---|
| 303 (IVA) | `mod_303_service`, `validador_fiscal_integral` | **Posicional AEAT** (`mod_303_exporter`, `dr303e26v101_exporter`), Texto de pre-declaración (`generarPreDec303`, función auxiliar del backend) |
| 111 / 190 (retenciones trabajo, resumen anual) | `modelo111_service`, `modelo190_service` (desde nóminas) | PDF (`modelo111_pdf_service`) y **posicional** (`modelo111_aeat_exporter`, DR111e16v18) |
| 115 (retenciones alquileres) | `mod115_calculator` | PDF (`mod115_exporter`) |
| 130 (pago fraccionado IRPF) | `mod130_calculator` | PDF (`mod130_exporter`) |
| 180 | `mod180_calculator` | — |
| 200 / 202 (Sociedades) | `mod200_calculator`, `mod202_calculator` | PDF (`mod202_exporter`) |
| 347 (operaciones con terceros) | `mod_347_service` | Posicional (`mod_347_exporter`; claves de operación A/B/C) |
| 349 (intracomunitarias) | `mod_349_service` | Posicional (`mod_349_exporter`) |
| 390 (resumen anual IVA) | `mod390_calculator`, `mod390_posicional_service` | PDF (`mod390_exporter`) |
| Libro registro IVA | `contabilidad_service` | Ficheros **LL0 (emitidas) / LL1 (recibidas)** |

* **PDF oficial relleno** (`generarModeloPdf`, función auxiliar del backend con `pdf-lib`,
  no es una Cloud Function expuesta): rellena el formulario oficial de
  la AEAT guardado en Storage `templates/` (hay que subir el PDF de cada año).
* **Calendario fiscal** (`calendario_fiscal_service`, `sede_aeat_urls`) y alertas
  (`alertasVencimientosFiscales`, 09:00); **copia de seguridad nocturna** de datos fiscales
  (`backupDatosFiscalesNocturno`, 02:00).
* **Contabilidad** (`contabilidad_service`, 980 líneas): gastos, proveedores, caché contable,
  conversión de divisa con el BCE.
* **Validaciones:** NIF/CIF/NIE (`validador_nif_cif_test`), VIES (`validacion_fiscal_service`
  → `ec.europa.eu`).
* **Plan:** pack Fiscal AI.

---

## 10. Cloud Functions: catálogo completo

**170 funciones** (medido con script sobre `functions/src`): **45 callable** (`onCall`),
**29 HTTP** (`onRequest`), **29 programadas**, **66 triggers de Firestore**, **1 trigger de
Storage**. La app llama a **26** callables distintos. Todo en `europe-west1` salvo
⚠️ `alertaStockBajo`, que no declara región y está en `us-central1` (moverla crea otra función).
`index.ts` (6.235 líneas) agrupa 90 exports.

### 10.1 Programadas (29)

| Función | Cuándo | Qué hace |
|---|---|---|
| `procesarColaVerifactu` | cada 15 min | Reintenta remisiones a la AEAT |
| `expirarFlashSlots` | cada 5 min | Caduca ofertas flash |
| `expirarReservasPublicas` | cada 5 min | Caduca reservas públicas sin respuesta |
| `procesarRespuestasPendientes` | cada 5 min | Publica respuestas a reseñas |
| `scheduledSincronizarResenas` | cada 30 min | Sincroniza reseñas de Google |
| `procesarSolicitudesValoracion` | cada 30 min | Envía solicitudes de valoración |
| `publicarBlogsProgramados` | cada 10 min | Publica blogs programados |
| `publicarPostsProgramados` | cada 15 min | Publica posts programados (⚠️ duplicado funcional) |
| `enviarRecordatoriosCitas` | cada hora | Recordatorios de cita |
| `recordatorioReservaCliente` | cada hora | Recordatorio al cliente B2C |
| `marcarQRsExpirados` | cada hora | Caduca QR de fidelización |
| `scheduledRecordatoriosTareas` | cada hora | Recordatorios de tareas |
| `verificarSuscripciones` | cada 24 h | Vencimientos de suscripción |
| `alertaResenasNegativasAcumuladas` | cada 24 h | Alerta de reseñas negativas |
| `desactivarPreventaPasada` | cada 24 h | Cierra preventas |
| `backupDatosFiscalesNocturno` | 02:00 | Copia de datos fiscales |
| `sincronizarPedidosNazari` | 02:00 | Sincroniza pedidos de la web Nazarí |
| `verificarCaducidadSellos` | 03:00 | Caduca sellos de fidelización |
| `scheduledGenerarTareasRecurrentes` | 06:00 | Crea tareas recurrentes |
| `scheduledAlertaCobertura` | 07:00 | Alerta de cobertura de equipo |
| `scheduledAlertaCertificado` | 08:00 | Caducidad del certificado digital |
| `scheduledExpiracionCarryover` | 08:00 | Caduca días de vacaciones arrastrados |
| `alertasVencimientosFiscales` | 09:00 | Vencimientos de modelos |
| `scheduledTareasVencenHoy` | 09:00 | Tareas que vencen hoy |
| `resumenSemanalResenas` | lunes 09:00 | Resumen semanal de reseñas |
| `generarFacturasResumenTpv` | 23:30 Madrid | Factura resumen diaria del TPV |
| `scheduledCierreAnualVacaciones` | 31/12 23:59 | Cierre anual de vacaciones |
| `scheduledAlertaPreciosAntiguos` | 15/01 09:00 | Aviso de precios antiguos |
| `fanNumero1Job` | día 1, 00:30 | Trofeo «fan n.º 1» |
| `informeSaludDiario` | 08:00 Madrid | Informe de fallos de las últimas 24 h (sección 10.7) |

### 10.2 Callables (47)

* **Cuentas y planes:** `crearCuentaConPlan`, `buscarClientePorCorreo`, `asociarClienteAEmpresa`,
  `migracionPlanesV2`, y **retiradas en la fase 2** (devuelven error): `actualizarPlanEmpresa`,
  `actualizarPlanEmpresaV2`, `actualizarModulosSegunPlan`; `listarCuentasClientes`,
  `obtenerStatsPlataforma`, `vincularPropietarioAEmpresaExistente`, `asignarAdminPlataforma`,
  `inicializarEmpresa`, `crearEmpleadoConCredenciales`, `sendResetPasswordEmail`.
* **Fiscal/VeriFactu:** `processInvoice`, `calculateFiscalModel`, `firmarXMLVerifactu`,
  `remitirVerifactu`, `cerrarCaja`, `auditarStripeCatalogo`.
* **Comunicación:** `enviarEmailConPdf`, `enviarEmailBienvenidaCliente` (⚠️ hasta el 02/12/2026 no se
  exportaba en `index.ts`: la app la llamaba y fallaba),
  `enviarEmailsContactoInteres`, `reenviarConfirmacionReserva`, `enviarInformeFichajes`,
  `enviarDocumentacionFiniquito`, `enviarOtpSms`, `verificarOtpSms`,
  `enviarAlertaPruebaDespacho`, `enviarMensajeAdminWhatsApp`, `enviarPlantillaWhatsApp`,
  `cambiarEstadoChatBot`.
* **Google Business:** `storeGmbToken`, `obtenerFichasNegocio`, `guardarFichaSeleccionada`,
  `desconectarGoogleBusiness`, `publicarRespuestaGoogle`.
* **Clientes y misc.:** `recalcularStatsCliente`, `importarFestivosEspana`,
  `eliminarValoracion`, `evaluarTrofeosFidelidad`.
* **Nazarí (cliente concreto):** `recuperarDireccionPedidoNazari`, `buscarArchivoNazari`,
  `importarContenidoNazari`, `migrarDatosNazariDesdeWeb`, `enviarMensajePedidoWebNazari`,
  `marcarPedidoWebNazariEnviado`.

### 10.3 HTTP (29)

* **Webhooks de pago** (cada uno con su secreto de firma; idempotentes por `event.id` en
  `stripe_processed_events`; 200 solo si se procesa, 500 para que Stripe reintente):
  `stripeWebhook` (cuenta de Fluix: suscripciones y ventas; los cobros con
  `metadata.tipo` `pedido_nazari`/`pack_nazari` van a Nazarí, `STRIPE_WEBHOOK_SECRET`),
  `stripeWebhookTienda` (tiendas de clientes, `STRIPE_WEBHOOK_SECRET_TIENDA`),
  `stripeWebhookNazari` (cuenta de Nazarí, `STRIPE_WEBHOOK_SECRET_NAZARI`). Código común en
  `stripe/webhookComun.ts`; los pedidos usan id determinista (`stripe_{session}`, `web_{orden}`).
  Solo se crean pedidos de sesiones cobradas (`payment_status`); los métodos diferidos se
  confirman con `checkout.session.async_payment_succeeded`, que debe estar suscrito en los
  tres destinos.
  `webhookPagoWeb` (la web de venta avisa de un pago con cabecera `X-Fluix-Secret`; notifica al propietario de la plataforma y, si se pide, crea la cuenta), `whatsappWebhook` (Meta).
* **Webhook de email:** `resendWebhook` (rebotes, quejas, retrasos y fallos de Resend; sección 10.7).
* **Checkout:** `crearCheckoutTienda`, `crearCheckoutNazari`, `crearLinkPackNazari`.
* **Reservas públicas:** `gestionarReservaPublica`, `confirmarReserva`, `rechazarReserva`.
* **Web/SEO:** `catalogoPublico`, `generarSitemap`, `ogProxy`, `getBlogEntry`, `getBlogLista`,
  `registrarVisita`, `recomendacionesNazari`.
* **Cachés:** `regenerarCacheNazari`, `regenerarCacheAcentuarte`.
* **Auth:** `verificarLoginIntento`.
* **Ebooks:** `verificarDescargaEbook`, `simularCompraEbook`.
* **Pruebas/migración (⚠️ conviene retirarlas de producción):** `testEmail`,
  `crearPedidoPruebaTest`, `sincronizarLibroStripeTest`, `migrarLibrosStripe`,
  `enviarResumenNazari` (exige `x-api-key` = `CACHE_REGEN_KEY`; destinatario fijo),
  `crearEmpresaHTTP` (deshabilitada).

### 10.4 Triggers de Firestore (66) — por colección

| Colección origen | Funciones |
|---|---|
| `empresas/*/reservas` | `onNuevaReserva`, `onReservaCreatedCRM`, `onNuevaReservaEmail`, `onReservaConfirmada`, `onReservaCancelada`, `onReservaCanceladaCliente`, `onReservaConfirmadaCliente`, `onReservaEstadoCambiadoEmail`, `onReservaCRM`, `onReservaCompletadaValoracion`, `onCitaCompletadaTrofeos`, `onJuanitaReservaEstadoCambiado` |
| `empresas/*/pedidos` | `onNuevoPedido`, `onNuevoPedidoGenerarFactura`, `onPedidoEstadoCambiado`, `onPedidoCRM` |
| `empresas/*/pedidos_whatsapp` | `onNuevoPedidoWhatsApp`, `onPedidoWhatsAppCRM` |
| `empresas/*/facturas` · `clientes` | `onFacturaCRM`, `onFacturaAnuladaCRM` · `onNuevoClienteCRM` |
| `empresas/*/blog` · `catalogo_web` · `eventos` · `autores` | cachés (`onBlogCambio`, `onCatalogoWebCambio`, `onEventosCambio`, `onAutoresCambio`, `onAcentuarte*`), CDN (`purgeBlogCdn`, `purgeCatalogoCdn`, `purgeEventoCdn`), push (`pushNuevoPost/Catalogo/Evento`), `sincronizarLibroStripe` |
| `empresas/*/configuracion/{orden_autores, pack_seleccion, pagos}` · `seleccion_nazari` | cachés de Nazarí |
| `empresas/*/pedidos_web_nazari` | `onNuevoPedidoWeb`, `onPedidoNazariPagado`, `onNuevoPedidoWebNazariEmail` |
| `empresas/*/contacto_web` · `valoraciones` · `catalogo` · `campanas_email` | `onNuevoMensajeContacto`, `onMensajeContactoRespondido`, `onNuevaValoracion`, `alertaStockBajo`, `enviarCampanaEmail` |
| `empresas/*/tareas` · `sugerencias` · `promociones` · `alertas_despacho` | `onTareaAsignada`, `onNuevaSugerencia`, `onPromocionClienteNotif`, `onNuevaAlertaDespacho` |
| `negocios_publicos/*` | `onReservaPublicaCreada`, `onCheckinFidelizacion`, `onSelloFidelizacionInApp`, `onCanjeRecompensa`, `onFlashSlotClienteNotif`, `onResenaCreadaTrofeos` |
| `usuarios/{uid}` (+`documentos`) | `actualizarClaimsEmpleado`, `onBienvenidaClienteNuevo`, `onPerfilActualizadoTrofeos`, `onDocumentoFirmado` |
| Otras | `onNuevaNotificacionReserva`, `onNuevoFlashSlot`, `onInvitacionCreada`, `onVacacionEstadoCambiado`, `onNuevoContactoSoporte` |
| Storage | `generarThumbnailCatalogo` |

⚠️ **Una escritura en `blog` activa hasta 4 funciones** (caché Nazarí, caché Acentuarte, purga
CDN, push). Y hay **código específico de clientes** (Nazarí, Acentuarte, «Juanita») dentro del
backend común, con IDs de empresa fijos en el código.

### 10.5 Utilidades compartidas
`utils/authGuard.ts` (`verificarAuthYEmpresa`), `utils/notificaciones.ts`, `resend_service.ts`
(22 exports de plantillas de email), `email_service.ts`, `auth/fuerzaBruta.ts`,
`catalogoFunciones.ts`, `fiscal/prompts/` (V1 y V4 del prompt de extracción), `templates/*.html`
(copiados a `lib/templates` en el build).

### 10.6 Desfases entre app y backend (verificados)

* ⚠️ **La app llama a 4 funciones que no existen:** `anularFacturaVerifactu`,
  `verificarIntegridadCadena`, `convertCurrencyBCE`, `testPushNotification`.
* **17 callables sin ningún llamador** en `lib/`, `web/`, `public_web_visor/`,
  `wordpress-integration/` ni `demo/`: `actualizarModulosSegunPlan`, `actualizarPlanEmpresa`,
  `crearCuentaConPlan`, `crearEmpleadoConCredenciales`, `desconectarGoogleBusiness`,
  `eliminarValoracion`, `enviarPlantillaWhatsApp`, `evaluarTrofeosFidelidad`,
  `guardarFichaSeleccionada`, `importarFestivosEspana`, `inicializarEmpresa`,
  `listarCuentasClientes`, `obtenerFichasNegocio`, `obtenerStatsPlataforma`, `storeGmbToken`,
  `vincularPropietarioAEmpresaExistente`, `calculateFiscalModel`. Pueden usarse desde scripts
  o la consola; no son necesariamente código muerto.
* ⚠️ **La web de Catapan llama a 3 funciones HTTP que no existen en este repo:**
  `catapanWebConfig`, `catapanGetCatalogo` y `catapanPedidoWeb` (sin ellas el pedido web falla).
  Ver [`WEBS_CLIENTES.md`](WEBS_CLIENTES.md) §3.3.
* **Funciones HTTP de web sin ningún llamador en las webs de clientes** (`webs-empresa`):
  `catalogoPublico`, `generarSitemap`, `getBlogEntry`, `getBlogLista`, `registrarVisita`,
  `recomendacionesNazari`, `enviarMensajePedidoWebNazari`, `gestionarReservaPublica` (esta última
  sí la usan los emails de reservas B2C, no las webs).

### 10.7 Emails, cobros y webhooks: inventario y control de fallos (02/12/2026)

**Problema que resuelve.** Durante semanas los clientes de Nazarí no recibieron emails y nadie
lo vio: errores de Resend ignorados, funciones sin el secreto `RESEND_API_KEY` declarado y el
webhook de Stripe de Nazarí respondiendo 400 a todo. Regla desde ahora: **ningún envío ni
webhook puede fallar sin dejar rastro**.

**Piezas** (`functions/src/`):

| Pieza | Qué hace |
|---|---|
| `utils/saludEnvios.ts` → `registrarEnvioEmail()` | Tras **cada** envío: `console.error` si falla; en el documento afectado `<campo>Enviado`, `<campo>Id`, `<campo>At`, `<campo>Error`; y una línea en `registro_emails` (también los correctos, para enlazar rebotes). |
| `utils/saludEnvios.ts` → `registrarIncidencia()` | Webhook rechazado, clave vacía, error procesando un pago o un checkout → `incidencias/{origen}_{tipo}_{AAAAMMDDHH}` con contador. |
| `resend_service.ts` | `enviarEmail()` genérico. Si el remitente no es de un dominio verificado (`fluixtech.com`, ampliable con `RESEND_DOMINIOS_VERIFICADOS`) envía desde `noreply@fluixtech.com` con `reply_to` al original: antes Resend lo rechazaba. |
| `resendWebhook` (HTTP) | Firma Svix con `RESEND_WEBHOOK_SECRET`. Guarda `email.bounced/complained/delivery_delayed/failed` en `eventos_resend` y marca el documento afectado (`<campo>Error: "Rebotado: …"`). |
| `informeSaludDiario` (08:00) | Revisa 24 h y envía el resumen a `info@fluixtech.com` y **solo al propietario de la plataforma** en la app: bandeja de la empresa propietaria (`37KyODVYpXYD04VwG3Vf`) y push únicamente a los dispositivos de los usuarios `es_plataforma_admin` de esa empresa. Nunca a clientes. Histórico en `informes_salud/{AAAA-MM-DD}`. Usa `notificarPropietarioPlataforma()` (`utils/notificaciones.ts`), que también usan los avisos de cobros (`verificarSuscripciones`), pagos web (`webhookPagoWeb`), sugerencias (`onNuevaSugerencia`) y soporte (`onNuevoContactoSoporte`). ⚠️ Hasta el 02/12/2026 esos avisos iban a la empresa de cada usuario `es_plataforma_admin` (bandeja y push a todos sus dispositivos): si ese usuario estaba vinculado a una empresa cliente, sus empleados veían datos de otros clientes. |

Colecciones nuevas (solo backend; la regla general de `firestore.rules` las cierra a la app):
`registro_emails`, `eventos_resend`, `incidencias`, `informes_salud`. Las tres primeras
llevan `expira_en` (90 días) para una política TTL opcional.

**Secretos.** `RESEND_API_KEY`, `STRIPE_SECRET_KEY_NAZARI`, `STRIPE_WEBHOOK_SECRET_NAZARI` y
`RESEND_WEBHOOK_SECRET` están en Secret Manager y se declaran en `secrets:`. ⚠️ Las claves
de Stripe de Fluix/tienda (`STRIPE_SECRET_KEY(_TEST)`, `STRIPE_WEBHOOK_SECRET(_TEST)`,
`STRIPE_TIENDA_WEBHOOK_SECRET`), `FLUIX_WEBHOOK_SECRET`, `JWT_SECRET`,
`RESERVAS_TOKEN_SECRET` y `STRIPE_SYNC_SECRET` se leen de `process.env` **sin declararse**:
solo existen si se despliega con `functions/.env` (no versionado). La acción
`deploy-functions.yml` **no tiene ese fichero**; desplegar desde ahí esas funciones las
deja sin clave. Las tres últimas tienen además un valor por defecto escrito en el código
(sección 16.1 n.º 3).

**Inventario** (✗→✓ = no declaraba `RESEND_API_KEY` y ahora sí; «registro» = `registrarEnvioEmail`):

| Función | Disparador | Secretos (`secrets:`) | `process.env` sin declarar | Si falla (ahora) |
|---|---|---|---|---|
| `stripeWebhookNazari` | HTTP Stripe (cuenta Nazarí) | RESEND, STRIPE_SECRET_KEY_NAZARI, STRIPE_WEBHOOK_SECRET_NAZARI | — | 400 + incidencia; error procesando → 200 + incidencia + `webhookError` en el pedido |
| `stripeWebhook` | HTTP Stripe (Fluix) | ✗→✓ | STRIPE_SECRET_KEY(_TEST), STRIPE_WEBHOOK_SECRET(_TEST) | 400/500 + incidencia; en 500 libera la marca de idempotencia (antes el reintento se descartaba) |
| `stripeWebhookTienda` | HTTP Stripe (tiendas) | ✗→✓ | STRIPE_SECRET_KEY(_TEST), STRIPE_TIENDA_WEBHOOK_SECRET, STRIPE_WEBHOOK_SECRET_TEST | Igual; confirmación al cliente → registro, `emailConfirmacion*` en `pedidos` |
| `webhookPagoWeb` | HTTP (web de venta) | ✗→✓ | FLUIX_WEBHOOK_SECRET | 401 + incidencia; bienvenida → `emailBienvenida*` en la empresa |
| `crearCheckoutNazari` | HTTP | STRIPE_SECRET_KEY_NAZARI | (respaldo STRIPE_SECRET_KEY) | 500 + incidencia |
| `crearCheckoutTienda` / `crearLinkPackNazari` | HTTP | — | STRIPE_SECRET_KEY(_TEST) | 500 + incidencia |
| `sincronizarPedidosNazari` | 02:00 | STRIPE_SECRET_KEY_NAZARI, RESEND | — | Por pedido; emails con registro |
| `recuperarDireccionPedidoNazari` | callable | STRIPE_SECRET_KEY_NAZARI | — | HttpsError |
| `sincronizarLibroStripe(Test)`, `migrarLibrosStripe`, `auditarStripeCatalogo` | trigger / HTTP / callable | — | STRIPE_SECRET_KEY(_TEST), STRIPE_SYNC_SECRET | Sin cambios (no cobran ni envían) |
| `onPedidoNazariPagado` | update `pedidos_web_nazari` | RESEND | — | Ebooks y confirmación con registro (`emailEbook*`, `emailConfirmacion*`) |
| `onNuevoPedidoWebNazariEmail` | update `pedidos_web_nazari` | RESEND | — | `emailNotificado` + `emailAvisoInterno*` |
| `reenviarConfirmacionPedidoNazari`, `marcarPedidoWebNazariEnviado` | callable | RESEND | — | Devuelven el error + `emailConfirmacion*` / `emailEnvio*` |
| `enviarMensajePedidoWebNazari` | callable | RESEND | — | HttpsError + `emailMensaje*` (antes `ok` siempre; ahora exige usuario de la empresa) |
| `simularCompraEbook`, `enviarResumenNazari`, `testEmail` | HTTP (pruebas) | RESEND (testEmail no) | testEmail: RESEND_API_KEY | Devuelven el resultado |
| `onPedidoEstadoCambiado` | update `pedidos` | RESEND | — | `emailEnvio*` + registro |
| `onReservaConfirmada` / `onReservaCancelada` | update `reservas` | RESEND | — | `emailConfirmacion*` / `emailCancelacion*` |
| `onReservaEstadoCambiadoEmail` | update `reservas` | RESEND | RESERVAS_TOKEN_SECRET | Igual; `email_cliente_notificado` solo si sale (antes siempre) |
| `onJuanitaReservaEstadoCambiado` | update `reservas` | ✗→✓ | — | Igual (antes no salía ninguno y se marcaba notificado) |
| `reenviarConfirmacionReserva` | callable | RESEND | — | HttpsError (antes `exito: true` siempre) |
| `onNuevaReservaEmail`, `onNuevaNotificacionReserva`, `confirmarReserva`, `rechazarReserva` | create / HTTP | RESEND | RESERVAS_TOKEN_SECRET | Registro (antes el error de Resend se ignoraba) |
| `onReservaPublicaCreada`, `gestionarReservaPublica`, `expirarReservasPublicas` | create / HTTP / 5 min | RESEND | JWT_SECRET | Registro, `emailAvisoNegocio*`, `emailConfirmacion*`, `emailCancelacion*` |
| `onNuevoMensajeContacto`, `onMensajeContactoRespondido` | `contacto_web` | RESEND | — | `emailAvisoEmpresa*`, `emailRespuesta*` |
| `enviarCampanaEmail` | update `campanas_email` | ✗→✓ | — | `estado: fallida` si no sale ninguno, `total_fallidos`, `error_mensaje` |
| `alertaStockBajo` (us-central1) | update `catalogo` | ✗→✓ | — | `emailAlertaStock*` |
| `enviarEmailConPdf`, `enviarInformeFichajes`, `enviarDocumentacionFiniquito`, `enviarEmailsContactoInteres` | callable | ✗→✓ | — | HttpsError / flags + registro (`enviarInformeFichajes` ahora exige usuario de la empresa) |
| `crearCuentaConPlan`, `vincularPropietarioAEmpresaExistente` | callable | ✗→✓ | — | `emailBienvenida*` en la empresa; `crearCuentaConPlan` devuelve `emailBienvenidaEnviado` |
| `crearEmpleadoConCredenciales` | callable | RESEND | — | Devuelve `emailEnviado`; `emailBienvenida*` en el usuario |
| `onInvitacionCreada`, `sendResetPasswordEmail`, `onNuevoContactoSoporte` | create / callable | ✗→✓ | — | Registro (+ `email_error`, HttpsError, `emailSoporte*`) |
| `enviarEmailBienvenidaCliente` | callable (⚠️ no se exportaba) | ✗→✓ | — | HttpsError + `emailBienvenida*`; ahora exige usuario de la empresa |
| `resendWebhook` | HTTP Resend | RESEND_WEBHOOK_SECRET | — | 401 + incidencia; 500 si falta la clave (Resend reintenta) |
| `informeSaludDiario` | 08:00 | RESEND | — | Si no sale el email queda en `registro_emails` (y en el informe siguiente) |

⚠️ **Emails de reserva duplicados (no corregido):** un cambio de `estado` a confirmada/cancelada
dispara a la vez `onReservaConfirmada`/`onReservaCancelada` (index.ts), `onReservaEstadoCambiadoEmail`
y, en Juanita, `onJuanitaReservaEstadoCambiado`; y `confirmarReserva`/`rechazarReserva` envían
además el suyo. El cliente puede recibir el mismo email 2–3 veces. Conviene dejar un único
disparador.

---

## 11. Documentos que genera la aplicación

| Documento | Formato | Se genera en | Destino / notas |
|---|---|---|---|
| Factura, rectificativa, proforma, albarán | **PDF** (+QR VeriFactu) | `pdf_service.dart` (4.829 l.) o motor de bloques | Descarga, email (CF `enviarEmailConPdf`), Storage |
| Registro VeriFactu | **XML firmado XAdES-BES** | `xml_payload_verifactu_builder` + CF `firmarXMLVerifactu` | Se envía a la AEAT (SOAP) |
| QR VeriFactu | Imagen/PDF | `qr_generator_service`, `generador_qr_verifactu` | Impreso en la factura |
| Ticket / factura simplificada / completa del TPV | PDF y **ESC/POS** | `tpv_document_renderer`, `impresora_*` | Impresora térmica (BT, COM, TCP) o PDF |
| Z-report / cierre de caja | Documento en Firestore + vista/PDF | CF `cerrarCaja`, `pantalla_cierre_caja` | `cierres_caja` |
| Factura resumen diaria TPV | Documento + PDF | CF `generarFacturasResumenTpv` | `facturas`, `resumenes_diarios_tpv` |
| Nómina | **PDF** | `nomina_pdf_service` | Portal del empleado, email |
| Remesa de nóminas | **XML SEPA pain.001.001.03** | `sepa_xml_generator`, `remesa_sepa_service` | Banco (Cuaderno 34) |
| Fichero afiliación TC2 | Fichero RED/Siltra | `tc2_generator` | Seguridad Social |
| Finiquito, carta de cese, certificado de empresa | **PDF** | `finiquito_pdf_service`, `carta_cese_service`, `certificado_empresa_service` | Firma del empleado, email |
| Documentos firmados por el empleado | PDF + OTP por SMS + sello TSA | `documento_firma_service`, `certificado_firma_service`, CF `onDocumentoFirmado` | `usuarios/{uid}/documentos` |
| Modelos 111/115/130/202/390 | **PDF** | `modelo*_pdf_service`, `mod*_exporter` | Presentación en sede AEAT |
| Modelos 303/347/349/111 | **Fichero posicional AEAT** | `exportadores_aeat/*` | Importación en la sede |
| Libro registro IVA | **LL0 / LL1** | `libro_registro_iva_exporter` | AEAT |
| PDF oficial del modelo relleno | **PDF** (formulario oficial) | `generarModeloPdf` (backend, `pdf-lib`) | Requiere plantilla en Storage |
| Informe de fichajes | **PDF** | `features/fichajes` + CF `enviarInformeFichajes` | Email |
| Listados | **CSV / Excel** | Clientes, servicios, empleados, contabilidad, soporte | Compartir/descargar |
| Plantillas PDF configurables | JSON de bloques | `pdf_template_service` | `pdf_templates` |
| Emails transaccionales | **HTML** (Resend) | `resend_service.ts`, `functions/src/templates` | Reservas, pedidos, bienvenida, alertas… |
| Caché web | **JS estático** | `nazariCache`, `acentuarteCache` | Storage `cache/*.js` |
| Sitemap, OG, blog | XML/HTML/JSON | CFs `generarSitemap`, `ogProxy`, `getBlog*` | Web pública |
| Ebooks | Archivo + URL firmada | `nazariEbooks` | Descarga con token |

---

## 12. Integraciones externas

| Servicio | Para qué | Dónde |
|---|---|---|
| **Firebase** (Auth, Firestore, Storage, FCM, Analytics, Crashlytics, Performance, App Check, Functions) | Base de la plataforma | App y backend |
| **AEAT VeriFactu** (SOAP + mTLS) | Remisión de facturas | CF `remitirVerifactu`; `prewww2` / `www2.aeat.es` |
| **Stripe** | Suscripciones de Fluix, tiendas de clientes, ebooks Nazarí | `stripeWebhook*`, `stripe_service`, `stripe` v16 |
| **Resend** | Emails transaccionales y campañas | `resend_service.ts`: todo sale de `noreply@fluixtech.com` (único dominio verificado) con el nombre de la empresa y `reply_to` al correo de la empresa (`perfil.correo`/`correo`); lo de Fluix, `reply_to` = parámetro `CORREO_CONTACTO_FLUIX`. El mensaje lo construye `payloadResend` con el tipo del SDK (Resend 4.x usa `replyTo`; `reply_to` se ignoraría) |
| **Twilio** | SMS (OTP de firma, avisos) | `smsOtp.ts`, `twilio_sms_service` |
| **Meta WhatsApp Cloud API** | Chatbot y plantillas | `whatsappBot.ts` |
| **Anthropic Claude** | OCR de facturas (`claude-sonnet-4-20250514`), chatbot de WhatsApp, y `ia_service` (`claude-haiku-4-5-20251001`) | Backend y app |
| **OpenAI** | Alternativa en `ia_service` (`gpt-4o-mini`) con clave del propio usuario | App |
| **Google Document AI** | OCR de facturas | `processInvoice` |
| **Google Business Profile** | Reseñas y respuestas (Places API eliminada) | `gmb*` |
| **Google Calendar** | Sincronizar agenda | `google_calendar_service` |
| **Google Secret Manager** | Claves de API y firmas de webhooks (declaradas por función con `defineSecret`), tokens de Google Business, certificados VeriFactu y tokens de WhatsApp | `functions/src/config/secretos.ts`, `gmbTokens.ts` |
| **Google/Apple Sign-In** | Login | `google_sign_in`, `sign_in_with_apple` |
| **SumUp** | Cobro con terminal físico | `terminal_fisica_service` |
| **Holded** | Sincronizar clientes y facturas con Holded | `holded_service` |
| **WordPress / Hostinger** | Webs de clientes que consumen Fluix | `wordpress-integration/`, `public_web_visor/` |
| **BCE** (SDMX) | Tipo de cambio | `processInvoice`, `contabilidad_service` |
| **VIES** (UE) | Validar NIF intracomunitario | `validacion_fiscal_service` |
| **date.nager.at** | Festivos | `festivos_service` |
| **Unsplash** | Imágenes de biblioteca/demo | `biblioteca_imagenes_service` |
| **Redsys / PSD2** | Cobros bancarios (solo `billing_service`) | No conectado |

---

## 13. Flujos de extremo a extremo

**A. Alta de cliente nuevo (SaaS).** Registro de empresa → `inicializarEmpresa` crea
`empresas/{id}` y `suscripcion/actual` → onboarding → `PantallaDashboard`. Desde plataforma
también `crearCuentaConPlan`. El plan se cobra por Stripe y `stripeWebhook` actualiza
`packs_activos/addons_activos`.

**B. Reserva pública.** Cliente abre `/reservar/{empresaId}` (o formulario embebido) →
escribe en `empresas/{id}/reservas` (`estado: PENDIENTE`, `origen: web`, sin login) →
`onNuevaReserva` crea el aviso en la bandeja y envía push a los dispositivos de la empresa
(⚠️ sin email al negocio: `onNuevaReservaEmail` solo actúa con `origen` B2C) → el negocio
confirma o cancela en la app → `onReservaConfirmada`/`onReservaCancelada` +
`onReservaEstadoCambiadoEmail` avisan al cliente (⚠️ email duplicado) → `onReservaCRM` da de
alta o actualiza el cliente. El flujo con JWT (`onReservaPublicaCreada`/`gestionarReservaPublica`/
`expirarReservasPublicas`) sobre `negocios_publicos/{id}/reservas` está inactivo (sin regla de creación).

**C. Venta en el TPV con factura.** Pedido en TPV → cobro (efectivo/tarjeta/SumUp) → ticket
(impresora) → según `ModoFacturacionTpv` se factura por venta o al cierre del día
(`generarFacturasResumenTpv`) → numeración `TPV-AAAA-NNNN` → VeriFactu (sección 8) →
fin de turno: `cerrarCaja` genera el Z correlativo.

**D. Factura recibida con IA.** Subir PDF/foto → `processInvoice` (Document AI + Claude)
→ `posted` o `needs_review` → aparece en `facturas_recibidas` y alimenta modelos 303/130/115.

**E. Nómina del mes.** `generarNominasMasivas` (calcula con los datos de nómina del empleado,
convenio, embargos y ausencias configuradas) → borrador → aprobación → portal del empleado y firma → pago → remesa SEPA → modelos 111/190
y fichero TC2.

**F. Web de cliente con CMS.** El negocio edita blog/catálogo en Fluix → Firestore →
triggers regeneran `cache/*.js` en Storage, purgan CDN y envían push → la web WordPress
carga el JS de caché sin consultar Firestore en cada visita.

**G. Reseñas de Google.** OAuth → tokens en Secret Manager → sincronización cada 30 min →
alerta si hay reseñas negativas → respuesta publicada desde Fluix → resumen semanal.

**H. Fidelización.** El cliente enseña su QR → el negocio lo escanea (`check-in`) →
`onCheckinFidelizacion` suma sello → al completar la tarjeta el cliente genera un QR de canje →
`onCanjeRecompensa` lo valida → trofeos y monedas.

---

## 14. Componentes fuera de la app Flutter

### 14.1 `billing_service/` — microservicio de facturación automática
* **Qué es:** servidor Dart (`shelf`, `shelf_router`) con **PostgreSQL**, multi-tenant,
  idempotencia atómica (`ON CONFLICT DO NOTHING`), cola de reintentos, firma de webhooks
  (HMAC-SHA256), JWT, cifrado de credenciales por tenant.
* **Proveedores de pago:** **Stripe**, **Redsys**, **PSD2** (Berlin Group, consentimientos).
* **Migraciones:** `001`–`005` (log de procesamiento, facturas, cola, tablas PSD2, multi-tenant).
* **Estado:** su propio `BUILD_STATUS.md` (30/03/2026) dice «8/8 módulos, tests 0/0, falta validar credenciales reales».
* ⚠️ **Sin Dockerfile y sin ninguna referencia** desde la app, las CFs o los workflows:
  según el repositorio **no está desplegado ni integrado**. Además rompe `flutter analyze`
  de la raíz (sus dependencias no se instalan con el `pub get` principal).

### 14.2 Webs de clientes (`web/`, `public_web_visor/`, `wordpress-integration/` y el repo `webs-empresa`)
Detalle completo y comparación en **[`WEBS_CLIENTES.md`](WEBS_CLIENTES.md)**; guía del módulo Web
de la app en **[`MODULO_WEB.md`](MODULO_WEB.md)**. Resumen:

* **Genéricos (en este repo):** `web/fluix-embed.js`, `fluix_script_universal.js`,
  `fluix-setup-hostinger.js`, `reservas*.js` y `public_web_visor/` (HTML para pegar en Hostinger),
  más un plugin PHP. Hay variantes de Dama Juana (reservas/carta). **Hosting:** `firebase.json`
  publica la carpeta `web/` tal cual.
* **Webs reales (en el repo `webs-empresa`)**, todas **HTML/JS estático en Hostinger** (no WordPress):

| Web | Cliente (`empresaId`) | Conexión con Fluix |
|---|---|---|
| **Nazarí** (referencia) | `0PoomHY…URF3` | `fluix.js` + caché JS en Storage + Firestore + CFs Stripe/ebooks/`ogProxy` |
| Acentuarte | `pU4wGaE…YNO` | `fluix.js` + Firestore en vivo (sin caché) |
| Taberna Juanita (Dama Juana) | `AP6JV9b…vWM2` | Fluix Web SDK (copia antigua) + auth anónima + reservas en Firestore |
| Catapan | — (sin Firestore) | Solo CFs `catapan*` ⚠️ inexistentes en este repo |

* ⚠️ Los IDs de empresa están **hardcodeados en el código de cada web**, y hay **tres scripts
  genéricos distintos** (`fluix.js`, SDK de la app, `fluix-embed.js`) en vez de uno.

### 14.3 `scripts/`
Utilidades puntuales: activar admin de plataforma, crear cuenta demo, importar negocios de
Guadalajara, importar *payment links* y arreglar inventario de Nazarí, generar nóminas y
fichas, calcular nóminas, borrar facturas de prueba, auditoría de plantillas PDF, migración
de fase 1 (`functions/scripts/migrate_fase1.ts`).

### 14.4 Cuentas demo y datos de prueba
`demo_cuenta_service`, `datos_prueba_*`, `seed_peluqueria_demo_service`, `fichaje_demo_data`.
Una cuenta cuyo correo contiene «demo» se degrada a `admin` en `PermisosService`, y las
reglas tienen una excepción para una cuenta demo concreta.

---

## 15. CI/CD, despliegue y vista previa web

| Workflow | Disparador | Qué hace | Flutter |
|---|---|---|---|
| `flutter_tests.yml` (Flutter Tests CI) | push/PR a `main`, `develop` | pub get, **analyze**, tests con cobertura | 3.41.9 |
| `android-build-check.yml` | manual | Compila APK/AAB de comprobación | 3.41.3 |
| `android-firebase-distribution.yml` | manual | Distribuye a testers «Granada» (App Distribution) | 3.41.3 |
| `android-firebase-nazari.yml` | manual | Distribuye a 3 testers Nazarí | 3.41.3 |
| `android-play-closed-testing.yml` | manual | Sube a Google Play pruebas cerradas | no verificado |
| `ios-firebase-distribution.yml` | manual | Distribuye iOS a testers | no verificado |
| **`web-preview.yml`** | manual (`workflow_dispatch`) | Compila web y la publica en un **canal de vista previa** de Firebase Hosting (`planeaapp-4bea4`), caduca a los 7 días | 3.41.9 |

* **Secretos usados:** `FIREBASE_TOKEN`, `CM_KEYSTORE`, `CM_KEYSTORE_PASSWORD`,
  `CM_KEY_ALIAS`, `CM_KEY_PASSWORD`, `GCLOUD_SERVICE_ACCOUNT_CREDENTIALS`.
* **Vista previa web (sesión del 30/11/2026):** URL del canal `preview`:
  `https://planeaapp-4bea4--preview-xaw2ndg0.web.app` (caduca el 07/12/2026). No toca el
  sitio live. Si el login falla, añadir ese dominio en *Authentication → Authorized domains*.
* **Compilar web en local/entorno restringido:** `flutter build web --release
  --no-wasm-dry-run --no-web-resources-cdn` (incluye CanvasKit para no depender de `gstatic.com`).
* ⚠️ **El CI de tests está en rojo:** (1) fallaba al instalar dependencias porque usaba
  Flutter 3.24 (Dart < 3.11) — corregido; (2) tenía un paso de formato que fallaba porque
  700 de 724 archivos de `lib/` y `test/` no están formateados — retirado; (3) **sigue
  fallando en `flutter analyze`** por los errores de `billing_service/`. Solución propuesta:
  ejecutar `flutter analyze lib test`.
* **Configuración del backend:** los secretos están en Secret Manager y cada función los
  declara (`functions/src/config/secretos.ts`). Los valores no secretos (`IBAN_TRANSFERENCIA`,
  `TITULAR_CUENTA`, `BIZUM_NUMERO`, `TWILIO_FROM_NUMBER`, `CORREO_CONTACTO_FLUIX`) son parámetros
  `defineString`, con su valor por defecto en el código. `functions/.env` ya no hace falta para
  desplegar y **no** debe tener nombres que ahora son secretos, porque el despliegue falla por
  conflicto. `deploy-functions.yml` ejecuta antes `check:secretos` (cada función declara los
  secretos que usa) y los tests `test:reservas`, `test:stripe` y `test:email`.
* **Tests de reglas:** `firestore-rules-tests.yml` (en PR que toquen las reglas) ejecuta
  `tests/firestore_rules/*.test.js` en el emulador.
* **Versionado:** `1.0.30+31`. **Desplegar backend:** `cd functions && npm run build &&
  firebase deploy --only functions`; reglas con `firebase deploy --only firestore:rules,storage`.

---

## 16. Seguridad y deuda técnica detectada

### 16.1 Seguridad (ordenado por gravedad estimada)

> Estado a 2026-12-02 en la rama `ccr-ac7ed1b8-egj5kf` (incluye `ccr-a849ac7e-2hms63` + `main`). ✅ = corregido en el código y
> probado con el emulador (`tests/firestore_rules/`); **se aplica al desplegar**.

| # | Hallazgo | Estado |
|---|---|---|
| 1 | Certificado VeriFactu (`p12Base64` + `password`) en Firestore, legible por `staff` | ✅ En Secret Manager (`verifactu-cert-{empresaId}`) vía `guardarCertificadoVerifactu`; en Firestore solo metadatos, legibles por admin. Migración: `npm run migrate:secretos` |
| 2 | Token de WhatsApp en `configuracion/whatsapp_bot`, legible por `staff` | ✅ Secret Manager + hash del `verify_token`; índice `whatsapp_numeros/{phoneNumberId}`. Las reglas impiden guardar campos secretos en `configuracion`. (`api_keys`/`integraciones` cuelgan de `usuarios/{uid}`: solo las lee su usuario) |
| 3 | Cualquier usuario podía asignarse empresa, sedes (`empresa_ids`) o módulos en `usuarios` | ✅ Reglas; el alta de empleado exige invitación válida. Ver también fila 19 |
| 4 | El negocio podía escribir su `suscripcion` (packs gratis) | ✅ Solo la escriben la plataforma y las CFs (fase 1, fila 17) |
| 5 | Datos de nómina (`datos_nomina`: IBAN, salario, DNI) en `usuarios`, legibles por **cualquier** autenticado; `empleados` con lectura pública | ✅ Solo la propia empresa. Explorar lee `profesionales_publicos` (nombre/cargo/foto, sincronizado por CF). Relleno: `npm run migrate:profesionales` |
| 6 | Storage: nóminas, contratos, DNI y facturas legibles por cualquier autenticado; `cache/*.js` y `fluix-sdk.js` (JS de las webs) sobrescribibles; manuscritos listables | ✅ Reglas con pertenencia real a la empresa (consulta a Firestore) |
| 7 | `integraciones/stripe` escribible **sin autenticar** (cambiar la cuenta de cobro) | ✅ Eliminado |
| 8 | Callables sin comprobar empresa (`inicializarEmpresa`, `recalcularStatsCliente`, `enviarEmailBienvenidaCliente`, `reenviarConfirmacionReserva`, `enviarPlantillaWhatsApp`, `enviarMensajeAdminWhatsApp`, `cambiarEstadoChatBot`) | ✅ `verificarAuthYEmpresa` |
| 9 | Secretos con valor por defecto (`JWT_SECRET`, `RESERVAS_TOKEN_SECRET`, `STRIPE_SYNC_SECRET`, `fluix-migrate-2026`) | ✅ Eliminados (secreto `RESERVAS_TOKEN_SECRET` obligatorio) |
| 10 | Endpoints de prueba: `testEmail` (relay de email abierto), `crearPedidoPruebaTest`, `sincronizarLibroStripeTest`, `migrarLibrosStripe` | ✅ Eliminados. `simularCompraEbook` se mantiene (exige admin de plataforma) |
| 11 | ⚠️ Anti fuerza bruta (`verificarLoginIntento`) inútil y permite bloquear cuentas ajenas; 2FA solo en cliente | Pendiente |
| 12 | Webhook de WhatsApp sin verificar la firma de Meta (`X-Hub-Signature-256`): cualquiera puede inyectar mensajes (y gastar IA) | Mitigado: WhatsApp **apagado** (parámetro `WHATSAPP_ACTIVO=false`; el webhook no procesa nada y los envíos se niegan) y oculto en la app. Antes de encenderlo: verificar la firma (*App Secret* de cada app de Meta) |
| 13 | ⚠️ Claves `AIza…` en el repo (4 además de Firebase) y la de Google Reviews en Firestore | Comprobar en Google Cloud que están restringidas por app/referrer y API |
| 14 | ⚠️ Cuentas personales/demo escritas en el código (`pantalla_dashboard.dart`, `firestore.rules`, `index.ts`, `resend_service.ts`, `tareasFunciones.ts`…) | Pendiente: mover a configuración |
| 15 | ⚠️ Los compañeros de empresa (incluido `staff`) pueden leer los `datos_nomina` de otros | Pendiente: mover `datos_nomina` a una subcolección solo admin |
| 16 | Buen estado | Denegación por defecto; anti-escalada de rol; App Check en móvil release; webhooks de Stripe con firma; `crearEmpresaHTTP` deshabilitada |
| 17 | ✅ **Corregido en fase 1** (pendiente de desplegar reglas) | (a) cualquiera podía crearse como `staff` de una empresa ajena; (b) `admin` por coincidencia de correo sin verificar; (c) cualquier usuario podía crear empresas; (d) el admin de una empresa podía editar su suscripción (`estado`, `fecha_fin`, `es_demo`) y saltarse el pago. Detalle en 4.3 y 19. |
| 19 | Un admin podía dar a sus empleados (o quitarles) acceso a **cualquier** empresa vía `empresa_ids`, y `empresas_acceso` no estaba protegido (y `authGuard` lo aceptaba) | ✅ Ver 4.3. 7 tests nuevos; con las reglas anteriores fallan 5 |
| 20 | Callables sin comprobar empresa: `crearEmpleadoConCredenciales` (**cualquiera creaba un admin en cualquier empresa**), `remitirVerifactu` (enviar a la AEAT con el certificado ajeno), `publicarRespuestaGoogle`, `obtenerFichasNegocio`, `recuperarDireccionPedidoNazari`, `marcarPedidoWebNazariEnviado`, `enviarMensajePedidoWebNazari`, `enviarInformeFichajes`, `auditarStripeCatalogo` | ✅ `verificarAuthYEmpresa` / `verificarAdminEmpresa` |
| 21 | Relays de correo y SMS abiertos: `enviarEmailsContactoInteres` (a cualquier dirección), `enviarResumenNazari` (pedidos con datos personales a cualquier correo, sin autenticar), `enviarOtpSms` (SMS de Twilio para cualquiera) | ✅ Lead recién creado + una vez; clave + destinatario fijo; solo el propio empleado |
| 22 | 🔴 **`users.json` en el repo público:** exportación de Firebase Auth (≈3.070 usuarios: correo, nombre, `passwordHash`, `salt`), añadida el 20/10/2026 | Borrado en la rama `ccr-ac7ed1b8-egj5kf` e ignorado en `.gitignore`. Pendiente: purgarlo del historial de las 16 ramas y valorar notificación RGPD (AEPD, 72 h) |
| 23 | Varios clientes tenían `rol: propietario` (lo ponía `crearCuentaConPlan`) y veían el «Panel de Plataforma»; la app se autopromocionaba de rol | ✅ `propietario` = solo el dueño de Fluix; los clientes son `admin` (app y reglas ya lo aplican). Datos: `npm run migrate:roles -- --aplicar` |
| 18 | ⚠️ **El bloqueo por falta de pago es solo visual** | Las reglas solo exigen suscripción válida en Gestión, Fiscal y Nóminas; el resto de colecciones de la empresa no se comprueban. Y si no existe `suscripcion/actual`, la app da acceso (`estado ?? 'ACTIVA'`). Se resuelve en la fase 3. |

### 16.2 Deuda técnica

* **Ficheros gigantes:** `pantalla_dashboard.dart` (9.752 l.), `tpv_peluqueria_screen` (11.209),
  `tpv_root_screen` (8.567), `pantalla_contenido_web` (2.713), `pdf_service` (4.829),
  `contenido_web_service` (3.566), `index.ts` (6.235). Dificultan los cambios y las revisiones.
* **Duplicidades:** dos `cierre_caja_service`, dos `verifactu_service`, dos `pdf_block_builder`,
  `core/constants` y `core/constantes`, `fichaje` y `fichajes`, `models/` y `domain/modelos/`,
  dos motores de PDF, dos firmadores XAdES, dos planificadores de blog, dos generaciones fiscales.
* **Arquitectura declarada ≠ real:** `domain/`, `data/`, `get_it` y `go_router` casi no se usan.
* **Planes duplicados** entre app y backend con discrepancias (sección 5).
* **Backend con clientes hardcodeados** (Nazarí, Acentuarte, Juanita) y funciones de prueba.
* **Webs de clientes:** IDs hardcodeados, código muerto y ficheros duplicados, herramientas de admin
  publicadas en la propia web y dependencia de funciones inexistentes (Catapan). Ver
  [`WEBS_CLIENTES.md`](WEBS_CLIENTES.md) §6.
* **Llamadas a funciones inexistentes** (sección 10.6) y 17 callables sin llamador.
* **Higiene del repo:** `node_modules` trackeado (≈ 19.600 ficheros), 217 ficheros basura, 226 `.md`
  sueltos en la raíz, `docs/` con miles de ficheros de dependencias.
* **Tests:** 42 archivos, centrados en cálculo fiscal/laboral; no hay tests de UI ni de reglas
  de Firestore. CI de tests en rojo (sección 15).
* **Comentarios que no coinciden con el código** (p. ej. timeout de sesión 30 min vs 4 h).

---

## 17. Cómo revalidar este documento

Comandos para comprobar que los datos siguen siendo ciertos (desde la raíz del repo):

```bash
# Tamaño de la app y de cada módulo
find lib -name '*.dart' | wc -l; find lib -name '*.dart' -print0 | xargs -0 cat | wc -l
for d in lib/features/*/; do echo "$(find $d -name '*.dart' | wc -l) $d"; done

# Colecciones de Firestore que usa la app (frecuencia)
grep -rhoE "\.collection\(\s*['\"][A-Za-z0-9_]+['\"]" lib | sed -E "s/.*['\"]([A-Za-z0-9_]+)['\"]/\1/" | sort | uniq -c | sort -rn

# Cloud Functions por tipo de disparador (aprox.)
grep -rhoE "(onCall|onRequest|onSchedule|onDocument(Created|Updated|Written|Deleted)|onObjectFinalized)\(" functions/src | sort | uniq -c

# Funciones que la app llama (revisar que existan en functions/src)
grep -rhoE "httpsCallable\(\s*['\"][A-Za-z0-9_]+['\"]" lib | sort -u

# Planes y packs (comparar app vs backend)
grep -n "modulosAdicionales\|modulosIncluidos" lib/core/config/planes_config.dart functions/src/planesConfigV2.ts

# Webs de clientes (repo webs-empresa): ver comandos en WEBS_CLIENTES.md §7

# Reglas: lecturas públicas y escrituras solo-autenticado
grep -nE "allow (read|write)[^:]*: *if true" firestore.rules storage.rules | wc -l
grep -n "request.auth != null" storage.rules | wc -l
```

Compilar y probar: Flutter **3.41.x**; `flutter pub get`, `flutter analyze lib test`,
`flutter test`, `flutter build web --release --no-wasm-dry-run`; backend: `cd functions && npm run build`.

---

## 18. Documentación previa y su fiabilidad

* **`funcionamiento/00…17`** (18 `.md`, ~2.900 líneas): útiles como **guía de contexto de
  negocio**, pero **no fiables en detalles técnicos**. Contrastado con el código: dice versión
  `1.0.15` (real `1.0.30+31`), «Go Router» para navegación (no se usa), `get_it` como DI
  (desactivado por flag), «26+ módulos» (hay 38 carpetas en `features/`) y confunde la versión
  de Dart con la de Flutter.
* **Raíz del repo** (`AUDITORIA_*`, `ANALISIS_*`, `CAMBIOS_*`, `CHECKLIST_*`…): fotografías
  fechadas de cada momento (abril–mayo de 2026). **No son estado actual.** Útiles solo como histórico.
* **Webs de clientes:** esta sección 14.2 y [`WEBS_CLIENTES.md`](WEBS_CLIENTES.md) se revisaron el
  2026-12-01 contra el código real de las 4 webs; versiones anteriores hablaban de «WordPress» y
  omitían Catapan.
* **`billing_service/docs/`**: describen un servicio que no está integrado (sección 14.1).
* **Este documento** debe prevalecer sobre los anteriores; si se detecta una discrepancia con
  el código, **manda el código** y se corrige aquí.

---

## 19. Hoja de ruta: acceso de empresas y cobro (tareas por fases)

**Objetivo de negocio.** Fluix para empresas solo es accesible si la empresa ha pagado.
No hay precios fijos: cada empresa tiene un presupuesto a medida. Solo la plataforma crea
cuentas de empresa, asocia personas a empresas, marca los pagos y decide los módulos, todo desde
**Gestión de cuentas** (perfil) y el **módulo Propietario**. Quien se registra en la app es cliente
final. El administrador de cada empresa da de alta a sus empleados desde el módulo Empleados.

**Reglas para trabajar estas fases:** una fase (o una tarea grande) = una sesión = una rama
`claude/...` = un PR. Al terminar, marcar aquí las tareas (`[x]`) y actualizar las secciones
afectadas. Probar las reglas en el emulador de Firestore antes de entregarlas.

### Fase 1 — Cerrar las puertas y onboarding bajo control ✅ terminada

Rama `claude/acceso-empresas-fase1`.

- [x] Onboarding: rellena los pasos con los datos actuales de la empresa y solo guarda campos
      con valor (antes los dejaba vacíos y borraba lo preparado). `pantalla_onboarding.dart`.
- [x] Onboarding: deja de escribir `suscripcion/actual` (antes la **reemplazaba** por una prueba
      de 30 días, borrando módulos, precio y fecha) y `configuracion/modulos` (antes apagaba
      facturación, pedidos, WhatsApp, tareas y citas).
- [x] Onboarding: la pregunta «¿tienes web?» se guarda como dato informativo (`web_interes`) y ya
      no toca módulos; ya no sobrescribe `fecha_creacion` (usa `onboarding_completado_en`).
- [x] Gestión de cuentas: las cuentas nuevas nacen con `onboarding_completado: true` (la
      plataforma las prepara sin ver el onboarding).
- [x] Gestión de cuentas: botón por empresa **«Activar onboarding (entregar)»** / «Onboarding
      activado para el cliente», con confirmación. `gestionar_cuentas_screen.dart`.
- [x] Reglas: `empresas` → `create` solo plataforma (más la empresa demo, solo *debug*).
- [x] Reglas: auto-registro solo como `clienteFinal` sin empresa; eliminada la vía `admin` por
      correo de la empresa.
- [x] Reglas: `suscripcion` solo la escribe la plataforma; la empresa solo la lee.
- [x] Pruebas en el emulador de Firestore: 14/14 con las reglas nuevas (6 brechas con las
      anteriores). Casos: registro de cliente ✔; `staff`/`clienteFinal` con empresa ajena ✘;
      `admin` por correo ✘; crear empresa (usuario) ✘ / (plataforma) ✔; suscripción `ACTIVA` o
      `es_demo` por el admin ✘ / por la plataforma ✔; leer suscripción (staff) ✔; alta de empleado
      en su empresa ✔ / en otra ✘; onboarding del admin ✔; plataforma activa onboarding ✔.
- [x] Comprobado que no afecta a cuentas en uso (Nazarí, Juanita Taberna, Acentuarte): sus
      usuarios ya existen, sus webs entran anónimas y solo escriben reservas/contacto/estadísticas,
      y el backend usa Admin SDK.

**Despliegue de la fase 1 (lo hace el propietario):**

- [ ] Fusionar el PR de la fase 1.
- [ ] Publicar una versión nueva de la app (Android / iOS / web).
- [ ] **Después** de publicar, desplegar las reglas: `firebase deploy --only firestore:rules`.
- [ ] En Gestión de cuentas, **desactivar** «Onboarding activado para el cliente» en las cuentas
      ya entregadas que no tengan el campo (aparecen así porque les falta `onboarding_completado`).
- [ ] Comprobar tras desplegar: una reserva de prueba en la web de Juanita y entrar en la app con
      una cuenta de Nazarí.

### Fase 2 — Cobro a medida y asociación de clientes desde Gestión de cuentas ✅ terminada

Rama `claude/cobro-a-medida-fase2` (parte de la rama de la fase 1; fusionar primero ese PR).

- [x] **Modelo de suscripción a medida** en `empresas/{id}/suscripcion/actual`:
      `estado` (`PENDIENTE` | `ACTIVA` | `SUSPENDIDA` | `VENCIDA`), `fecha_fin` (= **pagado hasta**),
      `precio_acordado`, `periodicidad` (`mensual` | `trimestral` | `semestral` | `anual` | `puntual`),
      `notas_presupuesto`; `modulos_override` como **única** fuente de módulos.
      Lógica en `lib/services/cobro_medida_service.dart`; diálogos en
      `lib/features/perfil/widgets/dialogos_cobro.dart`.
- [x] **Registrar pago y extender** (fecha, importe, método, concepto) → subcolección
      `empresas/{id}/pagos` (historial) y actualiza `fecha_fin`/`estado` (extiende desde la fecha
      actual si no ha vencido, o desde hoy). Reglas: `pagos` solo la escribe la plataforma; la lee
      también el admin/propietario de la empresa. Botones «Registrar pago» y «Pagos» en la tarjeta.
- [x] **Suspender / reactivar** a mano (`SUSPENDIDA`; un pago no la levanta, hay que reactivar);
      la tarjeta muestra «Pagado hasta» y el estado (`PENDIENTE`, `ACTIVA`, `SUSPENDIDA`, `VENCIDA`).
- [x] **Estado inicial:** una empresa nueva nace **`PENDIENTE`** (sin `fecha_fin`) hasta el primer
      pago. En la fase 2 `PENDIENTE` **no bloquea** el acceso (el bloqueo real es la fase 3).
      Aplicado en el alta del panel (`gestionar_cuentas_screen.dart`) y en `crearCuentaConPlan`.
      `webhookPagoWeb` sigue creando cuentas con el modelo antiguo (deuda pendiente).
- [x] **Asociar un cliente ya registrado a una empresa:** botón «Asociar cliente» → CFs
      `buscarClientePorCorreo` y `asociarClienteAEmpresa` (`functions/src/cobroMedida.ts`, solo
      plataforma). Solo asocia perfiles `clienteFinal` sin empresa; pone `empresa_id`, `rol`
      (`admin` | `staff`) y añade la empresa a `empresa_ids`.
- [x] **Retirado el modelo de packs y precios fijos del panel:** fuera el formulario de upgrade, los
      badges de packs y la «adopción de packs». Las CFs `actualizarPlanEmpresaV2`,
      `actualizarPlanEmpresa` y `actualizarModulosSegunPlan` (pisaban `configuracion/modulos` y
      forzaban `ACTIVA`) ahora devuelven `failed-precondition`. `planes_config.dart`, `PACKS`/`ADDONS`
      y `migracionPlanesV2` siguen en el código, sin uso desde el panel.
- [x] **Módulos unificados:** el panel solo lee/escribe `modulos_override`. `configuracion/modulos`
      es la preferencia de cada empresa (qué módulos de los permitidos muestra) y
      `empresas.modulos_activos` una copia solo para el selector del TPV. Una cuenta antigua sin
      `modulos_override` ve en el selector lo que le daban sus packs y, al guardar, pasa a override.
- [x] **Avisos:** `verificarSuscripciones` ignora `PENDIENTE`/`SUSPENDIDA`, mantiene los avisos
      7/3/1 días y 7 de gracia a la empresa y manda **a la plataforma un resumen diario** (push +
      notificación) con las que vencen o vencieron.
- [x] **Cobros pendientes y vencimientos** en la pestaña Estadísticas (módulo Propietario): sin
      primer pago, vencidas y las que vencen en 30 días, con presupuesto. El MRR se calcula con
      `precio_acordado` mensualizado según la periodicidad.
- [x] Actualizado este documento (secciones 5, 7.18, 10.2 y 19).
- [x] Pruebas: reglas de `pagos` y `suscripcion` en el emulador de Firestore (8/8: la plataforma
      crea pagos y suscripción `PENDIENTE`; admin/staff no crean ni editan pagos; el admin lee pagos y
      suscripción y no la escribe; el staff no lee pagos). Test de Dart del cálculo de fechas en
      `test/cobro_medida_service_test.dart` (escrito, **no ejecutado**).

⚠️ **Sin verificar:** esta rama se escribió sin Flutter instalado, así que `flutter analyze`,
`flutter test` y la compilación de las pantallas **no se han ejecutado**; tampoco las CFs nuevas en
el emulador (`tsc` solo falla por el paquete `resend`, que ya faltaba). Hacerlo antes de fusionar.

**Despliegue de la fase 2 (lo hace el propietario):**

- [ ] Fusionar el PR de la fase 1 y después el de la fase 2.
- [ ] `flutter analyze` y `flutter test` con Flutter 3.41.x; probar en la app: fijar presupuesto,
      registrar pago, suspender/reactivar, asociar cliente.
- [ ] Desplegar las CFs: `firebase deploy --only functions:buscarClientePorCorreo,functions:asociarClienteAEmpresa,functions:verificarSuscripciones,functions:crearCuentaConPlan,functions:actualizarPlanEmpresaV2,functions:actualizarPlanEmpresa,functions:actualizarModulosSegunPlan`
- [ ] **Antes de publicar la app:** `firebase deploy --only firestore:rules` (nueva regla `pagos`).
- [ ] Cuentas que ya pagan (Nazarí, Juanita Taberna, Acentuarte…): registrar su presupuesto y su
      «pagado hasta» (si no, el panel las muestra sin presupuesto y sin MRR).

### Fase 3 — Bloqueo real en el servidor

- [ ] **Inventario previo:** listar todas las empresas con su `estado` y `fecha_fin` y marcar las
      que pagan (Nazarí, Juanita Taberna, Acentuarte, demo…) para no dejar a nadie fuera.
- [ ] Reglas: exigir suscripción válida (`estado == 'ACTIVA'` y `fecha_fin` futura) para leer y
      escribir **todas** las colecciones de la empresa, no solo Gestión/Fiscal/Nóminas. Excepción:
      leer el documento de la empresa y su suscripción (para mostrar la pantalla de vencida).
      La plataforma pasa siempre.
- [ ] Reglas: comprobar los módulos contra `modulos_override` en servidor (hoy el admin puede
      editar `configuracion/modulos`).
- [ ] App: tratar una suscripción inexistente como **no válida** (hoy `estado ?? 'ACTIVA'` da
      acceso) en `splash_router.dart` y `main.dart`.
- [ ] Evaluar el coste: cada `get()` en reglas cuenta como lectura; alternativa con custom claims
      (`pagado_hasta` en el JWT, como ya se hace con `nivel_jerarquico`).
- [ ] Añadir al repositorio los tests de reglas del emulador (los de la fase 1 + los nuevos).
- [ ] Desplegar por pasos y actualizar este documento.

### Cómo pedir la siguiente fase en un chat nuevo

Abrir la sesión con el entorno **«fluix»** (trae Flutter 3.41.9) y escribir:

> Lee la sección 19 de `docs/ARQUITECTURA_FLUIX.md` y haz la **Fase 2** en una rama nueva.
> Al terminar, marca sus tareas en el documento y abre un PR.
