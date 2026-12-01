# Plan de correcciones — Fluix (análisis de módulos 7.5 → 9)

> **Para el agente que retome esto:** este documento es autosuficiente. Lee primero
> `CLAUDE.md` y `docs/ARQUITECTURA_FLUIX.md`. Trabaja en la rama
> `claude/inspiring-noether-sqyyfr`. Marca cada tarea al terminarla (`[x]`) en el mismo commit
> que el cambio y añade una línea en «Registro» al final. No cambies el orden de las fases
> sin motivo: la fase 0 cierra agujeros explotables hoy.

## Reglas de trabajo

* Flutter **3.41.x** (con 3.50 no compila `flutter_quill`). En el contenedor de Claude **no hay
  Flutter**: los cambios Dart no se pueden compilar aquí; sé conservador y explícito.
* Backend en `functions/` (TypeScript, región `europe-west1`). Compila con
  `cd functions && npm run build` antes de cada commit que toque funciones.
* Reglas: `firestore.rules` y `storage.rules`. Hay tests de reglas en la rama
  `origin/claude/bloqueo-servidor-fase3` (`tests/firestore_rules/`), reutilizables con el
  emulador (`npx firebase-tools emulators:exec --only firestore …`; hay Java en el contenedor).
* Cada cambio de reglas debe revisar quién usa esa colección en `lib/` (grep) para no romper
  pantallas. Si una tarea exige migrar datos o desplegar, **no desplegar**: dejarlo anotado.
* No se despliega nada desde aquí. El usuario despliega reglas y funciones.
* Commits pequeños, uno por tarea o grupo coherente.
* **Tests de reglas:** `cd tests/firestore_rules && npm install && npm run test:seguridad`
  (emulador; probado en el contenedor). Añade casos a `seguridad.test.mjs` con cada cambio.
* `functions/lib` y `functions/node_modules` están versionados: tras compilar, **no** los
  subas (`git checkout -- functions/lib functions/node_modules/.package-lock.json`). Si
  `tsc` se queja de `resend`, `npm install --no-save resend@^4.0.0` en `functions/`.

## Leyenda
`[ ]` pendiente · `[~]` en curso · `[x]` hecho · `[!]` bloqueado (ver nota)

---

## FASE 0 — Agujeros explotables hoy (prioridad máxima)

- [x] **T01 · Stripe de la tienda escribible por cualquiera.** `firestore.rules` (match
  `empresas/{id}/integraciones/{integracionId}`): eliminar
  `allow write: if !isAuth() && integracionId == 'stripe'`. Las CF usan Admin SDK y no la
  necesitan. *Aceptación:* sin sesión no se puede escribir `integraciones/stripe`.
- [x] **T02 · Cloud Functions sin control de acceso.** Añadir comprobación de sesión y de
  pertenencia/rol a la empresa (usar los helpers existentes `verificarAuthYEmpresa` /
  `verificarPropietarioPlataforma` de `functions/src`):
  - `enviarInformeFichajes` (`index.ts`): admin/propietario de `empresaId`; escapar `asunto`.
  - `crearEmpleadoConCredenciales` (`crearEmpleado.ts`): admin/propietario de `empresaId`;
    un admin no puede crear otro admin si no es propietario (decisión: solo propietario crea admin);
    no devolver la contraseña si el email se envió bien; usar `crypto.randomInt`.
  - `remitirVerifactu` y `firmarXMLVerifactu`: solo admin/propietario de `empresaId`.
  - `publicarRespuestaGoogle` (`gmbRespuestas.ts`): admin/propietario de `empresaId`.
  - `enviarOtpSms` / `verificarOtpSms` (`smsOtp.ts`): exigir sesión y que el que llama sea el
    propio `empleadoId` o admin de su empresa.
  - `testEmail` (`index.ts`): eliminar la función (filtra parte de la API key).
  - `enviarEmailsContactoInteres`: exigir App Check o sesión + límite por IP/correo (mínimo:
    validar formato y longitud de campos).
  *Aceptación:* `npm run build` OK; cada función rechaza llamadas sin sesión o de otra empresa.
- [x] **T03 · `serverTimestamp()` dentro de arrays (las funciones fallan siempre).** Sustituir
  por `admin.firestore.Timestamp.now()` en `historial[]` de:
  `generarFacturasResumenTpv` (`index.ts` ~l.243), `onNuevoPedidoGenerarFactura` (~l.1370),
  `scheduledGenerarTareasRecurrentes` (`tareasFunciones.ts` ~l.184). Además crear la factura
  dentro de la misma transacción que incrementa el contador, para no dejar huecos.
- [x] **T04 · Reglas de `usuarios` (auto-edición).** `firestore.rules` match `usuarios/{userId}`,
  regla de auto-update: impedir que el propio usuario cambie
  `empresa_ids, nivel_jerarquico, departamento_id, rol_empresa_id, datos_nomina, activo, estado,
  acceso_bloqueado, modulos_permitidos, permisos, monedas, es_solo_ficha, fecha_baja,
  causa_baja, finiquito_id, claims_actualizados_at`. Regla de admin: no puede modificar ni borrar
  un documento cuyo `rol` actual sea `propietario`, y `empresa_ids` solo puede contener empresas
  del propio admin (mínimo: no puede tocar `empresa_ids`; lo hará una CF en fase 1).
- [x] **T05 · `configuracion/*` legible por cualquier miembro.** Restringir a admin/propietario
  los documentos sensibles: `certificado_verifactu`, `whatsapp_bot`, `verifactu`, `fiscal`,
  `facturacion`, `caja`, `gmb_config`, `staff_config` (lectura staff sí si la usa el sidebar —
  comprobar con grep). Mantener públicas las ya públicas.
- [x] **T06 · Lectura pública de `usuarios`.** La regla
  `allow read: if isAuth() && activo == true && empresa_id is string` expone DNI, IBAN, nómina…
  Plan: (1) grep de lecturas B2C de `usuarios` (selección de profesional); (2) que esas
  pantallas lean `empresas/{id}/empleados` (ya pública) o un doc público mínimo
  `empresas/{id}/profesionales_publicos/{uid}` mantenido por CF; (3) quitar la regla.
  *Requiere cambios Dart; hacerlo con cuidado.*
- [x] **T07 · Storage de documentos de empleados abierto.** `storage.rules`:
  `empresas/{id}/empleados/**`, `empresas/{id}/private/documentos_usuarios/**`,
  `empleados/{empresaId}/{empleadoId}/**`: usar
  `firestore.get(/databases/(default)/documents/usuarios/$(request.auth.uid))` para exigir
  pertenencia a la empresa (admin) o ser el propio empleado. Añadir regla para
  `fichajes/{empresaId}/**` (fotos de entrada; hoy deniega y rompe el fichaje con fotos).

## FASE 1 — Seguridad e integridad de datos

- [x] **T08 · Baja real del empleado.** CF `onUsuarioBaja` (trigger `usuarios/{uid}` cuando
  `activo` pasa a false o `acceso_bloqueado` a true): `auth.updateUser(uid,{disabled:true})`,
  `revokeRefreshTokens`, desactivar `empleados_fichaje/{uid}` (`activo:false`). En reglas,
  `perteneceAEmpresa` debe exigir `activo != false`. `baja_empleado_service.dart`: un solo
  batch atómico.
- [x] **T09 · Fichajes inmutables (RDL 8/2019).** Reglas `fichajes`: en create del empleado
  `request.resource.data.entrada == request.time`; en update `salida == request.time` y
  `pausas` solo añade al final. Admin: no puede `update` documentos originales (solo crear
  correcciones). `audit_log`: permitir `create` al admin con
  `corregido_por_uid == request.auth.uid` (hoy `corregirFichaje` falla) o moverlo a CF.
- [x] **T10 · PIN del kiosco.** Guardar hash (SHA-256 + sal por empresa) en vez del PIN;
  verificar en una CF con límite de intentos. `empleados_fichaje` legible solo por admin.
- [x] **T11 · Vacaciones: solicitudes del empleado.** Regla create: `estado == 'solicitado'`.
  Permitir al empleado borrar su solicitud en `solicitado`.
- [~] **T12 · Fidelización y monedas.** Mover check-in y canje a CF (callable) que validen
  QR, tiempos y saldo; el cliente solo lee `tarjetas_sellos`. Saldo único en `monedero/main`
  (escritura solo CF); `usuarios.monedas` deja de usarse.
- [x] **T13 · Estadísticas y CAD.** `estadisticas/*`: escritura anónima solo a docs
  `visitas_*` con `hasOnly` de los campos de tracking. `vehiculos_cad`: `hasAny` → `hasOnly`.
- [x] **T14 · Notificaciones de vacaciones/bandeja.** No publicar avisos personales en
  `notificaciones/{empresaId}/items` (visible por todos): usar
  `usuarios/{uid}/notificaciones`. Leer `notas` además de `motivo_rechazo` en
  `onVacacionEstadoCambiado`.
- [~] **T15 · Tareas.** Regla de creación anónima de leads (empresa fija): limitar campos y
  tamaño con `hasOnly`. Staff: solo editar/borrar tareas asignadas a él.
- [~] **T16 · Facturas inmutables.** `facturas`: `delete` denegado; `update` solo de campos de
  estado/cobro (`estado`, `fecha_pago`, `metodo_pago`, `verifactu.*`, `pdf_url`…).
  `cierres_caja`: create solo por CF `cerrarCaja`. Pedidos pagados: staff no puede cambiar
  `total`, `lineas`, `estado_pago`.
- [x] **T17 · WhatsApp webhook.** Verificar `X-Hub-Signature-256` con el app secret de Meta.

## FASE 2 — Errores funcionales (la app hace algo mal)

- [x] **T20 · Vacaciones (portal empleado se cae).** `vacaciones_screen.dart:~188`: ordenar
  usando `SolicitudVacaciones.fechaInicio`, no `as String`.
- [x] **T21 · Configuración de arrastre.** Las CF leen `configuracion/vacaciones.carryover`; la
  app escribe `configuracion/vacaciones_carryover`. Unificar: CF lee
  `vacaciones_carryover` (con fallback al antiguo).
- [x] **T22 · Saldo de vacaciones.** `calcularSaldo` no debe escribir `dias_arrastre*`
  (merge que pisa lo de la CF); no escribir desde el portal del empleado; contar solo días del
  año en curso en solicitudes que cruzan de año.
- [x] **T23 · Datos de nómina se pierden.** `formulario_datos_nomina_form.dart:~384`: guardar con
  rutas de campo (`datos_nomina.x`) o merge del mapa, para no borrar `fecha_fin_contrato`,
  `fecha_inicio_contrato`, `sector_empresa`.
- [x] **T24 · Nómina: prorrata duplicada.** `nominas_service.dart:~530`: con pagas
  prorrateadas `salarioBase = anual/numPagas` y `prorrata = anual/12 − anual/numPagas`.
  Añadir test que compruebe `totalDevengos`.
- [~] **T25 · Nómina: base de cotización e IRPF.** Base = salario mensual + prorrata de extras
  (sin la paga del mes ni horas extra para CC); proyección anual de IRPF sin multiplicar la
  paga extra. Revisar tipos de cuota de solidaridad 2026 con fuente oficial.
- [x] **T26 · Finiquito.** Vacaciones devengadas desde el 1 de enero (o inicio si es posterior);
  exención IRPF también para objetivo/ERE/fin de contrato hasta el mínimo legal; límite exento
  con tramo pre-2012 a 45 días.
- [x] **T27 · Descuentos por ausencias.** Una sola fórmula (salario/30 × días naturales o
  salario/días hábiles × días hábiles, pero coherente); tope en el salario del mes.
- [x] **T28 · Embargos.** Aplicar `min(maxLEC, topeJudicial)`.
- [x] **T29 · SEPA.** Escapar `Ustrd`; truncar antes de escapar; `CtrlSum` como suma de
  importes redondeados.
- [x] **T30 · Servicios.** Editar no debe forzar `activo:true` ni `imagenes:[]`; aceptar coma
  decimal en precio; CSV con `;`, lotes de 450, compatible web (`bytes` de FilePicker).
- [~] **T31 · Fichajes.** Turnos nocturnos (buscar jornada abierta sin filtrar por fecha);
  varias jornadas por día; horas de jornadas abiertas no cuentan hasta «ahora» en informes;
  horas extra según `jornada_diaria`; CSV con comillas.
- [x] **T32 · IVA en TPV.** `cerrarCaja`, `generarFacturasResumenTpv` y
  `onNuevoPedidoGenerarFactura`: si `precio_con_iva` (por defecto en TPV) desglosar la base
  (`precio / (1+iva)`), usar el IVA real de cada línea (no 10 % fijo, no `|| 21`).
- [ ] **T33 · Numeración única de facturas.** Las CF deben usar el mismo contador que la app
  (`ultimo_numero_<serie>` + `anio_ultimo_<serie>`, prefijo `F`), con reinicio anual.
- [ ] **T34 · Ventas TPV en modelos.** Decidir con el usuario: generar factura simplificada por
  venta (y registro VeriFactu) o resumen diario automático por defecto.
- [x] **T35 · Fidelización: `confirmarCanje`.** Leer antes de escribir en la transacción (se
  resuelve con T12).
- [~] **T36 · Recurrencia de tareas y horas en UTC.** Calcular «hoy» y las 08:00 en
  `Europe/Madrid` en `tareasFunciones.ts` y en `cerrarCaja`.

## FASE 3 — Fiscal y VeriFactu (requiere contrastar con documentación AEAT)

- [!] **T40 · Huella VeriFactu.** Verificar con la especificación oficial (formato
  `Campo=valor&…`, mayúsculas) y unificar en **una** implementación; borrar las otras dos.
- [!] **T41 · Cadena transaccional.** Obtener huella anterior y guardar el registro en una
  transacción sobre un doc `configuracion/verifactu_cadena`; incluir anulaciones.
- [!] **T42 · Envío AEAT.** Revisar endpoint/operación (`RegFactuSistemaFacturacion`), no
  anidar `<?xml?>` dentro del SOAP; crear `anularFacturaVerifactu` y
  `verificarIntegridadCadena` o quitar sus llamadas.
- [~] **T43 · 303.** Criterio de caja sin ventana de 120 días; intracomunitarias en sus
  casillas; quitar `GB`; tipos 0 %/exentas/recargo; cuotas a compensar.
- [ ] **T44 · 130.** Gastos deducibles completos (nóminas, SS, gastos sin IVA); casilla 05.
- [x] **T45 · processInvoice.** Duplicados por NIF+número+fecha; cantidades decimales; estado
  válido; revisar auto-publicación (al menos solo admin).

- [ ] **T06b · Datos sensibles visibles entre compañeros.** Tras T06, los miembros de una
  empresa siguen leyendo `usuarios/{uid}` de sus compañeros (DNI, IBAN, `datos_nomina`).
  Mover esos campos a `usuarios/{uid}/privado/rrhh` (lectura: el propio empleado y admin) y
  adaptar formularios de empleado/nómina, nóminas, finiquitos, SEPA y alertas de contrato.
- [ ] **T46 · `test/nominas_service_test.dart` no compila (desde el commit inicial).**
  Tiene bloques de líneas mezcladas (p. ej. ~l.508-560 «Grupo de cotización»/«MEI» y
  ~l.768-790 «Prorrata 15 pagas»/«Tramos CLM»). Rehacerlo por grupos; mientras tanto los casos
  de prorrata viven en `test/nominas_prorrata_test.dart`. Comprobar balanceo con un script
  (no hay Flutter en el contenedor de Claude).

## Pendiente de análisis (no son tareas aún)
§10 (66 triggers y 29 programadas), §11–16, `billing_service/`, webs de clientes, `scripts/`,
CI/CD. Verificaciones con emulador (listado anónimo de `usuarios`).

---

## Registro
<!-- Una línea por avance: fecha · tarea · commit · nota -->
- 2026-12-01 · plan creado.
- 2026-12-01 · T01 · d2acd3cb · regla stripe quitada; tests de reglas creados.
- 2026-12-01 · T04 · d55a25d2 · campos protegidos en usuarios; monedas solo bajan; admin no toca al propietario.
- 2026-12-01 · T05 · 1d87aebb · configuracionSensible(): certificado_verifactu, whatsapp_bot, gmb_config, verifactu.
- 2026-12-01 · T02 · 896956d8 · helper verificarAdminEmpresa en utils/authGuard.ts; testEmail eliminada.
  Pendiente de T02: nada. Ojo: enviarEmailsContactoInteres exige lead con mismo correo < 15 min.
- 2026-12-01 · T03 (+T33 parcial) · 46ee9930 · facturas automáticas en transacción, serie F- de la app.
  Pendiente T33: la app (facturacion_service) ya usaba F-; revisar facturas antiguas FAC- (solo informar).
- 2026-12-01 · T09 · 21b9db6e · fichajes: request.time en entrada/salida, pausas ±2 min (ojo: slices vacíos
  `lista[0:0]` dan error en reglas → se usan ternarios), audit_log creable por admin. 34 tests OK.
- 2026-12-01 · T11/T20/T21/T22 + motivo de T14 · 127b3d22 · falta de T14: avisos personales fuera de la bandeja común.
- 2026-12-01 · T23/T30 · 9f7712df · nómina campo a campo; servicios.
- 2026-12-01 · T24 · (este commit) · base anual/numPagas + prorrata; test nuevo nominas_prorrata_test.dart;
  ConvenioFirestoreService._db pasa a getter para poder instanciar NominasService en tests. Sin ejecutar (no hay Flutter).
- 2026-12-01 · T28/T29 · (este commit) · tope judicial aplicado; SEPA escapa concepto, trunca antes de escapar, CtrlSum en céntimos.
  Nota: test/embargo_calculator_test.dart ya esperaba el tope (los tests no se ejecutan en CI).
- 2026-12-01 · T13 · (este commit) · quitadas reglas `allow write: if true` sobre estadisticas (sin sesión se
  escribía/borraba cualquier estadística); 'resumen' anónimo solo campos de visitas (camposWebResumen);
  vehiculos_cad hasOnly. Pendiente: la regla «VISITAS DIARIAS» deja LEER cualquier estadística a cualquier
  sesión (anónima incluida); los scripts web leen resumen/trafico_web, así que restringirla exige revisar scripts.
- 2026-12-01 · T07 · (este commit) · storage.rules con firestore.get (admin de la empresa o el propio empleado);
  regla nueva fichajes/{empresaId}/**. Tests: `npm run test:storage` (10 OK).
  ⚠️ Al desplegar, Firebase pide autorizar que Storage lea Firestore (aceptar en la consola/CLI).
- 2026-12-01 · T06 · (este commit) · usuarios legible solo por miembros de la misma empresa; colección
  pública empresas/{id}/profesionales_publicos (CF sincronizarPerfilPublico) y tab_reservas_screen la usa.
  ⚠️ ORDEN DE DESPLIEGUE: 1) funciones, 2) `node scripts/backfill_profesionales_publicos.js --escribir`,
  3) reglas. Si se despliegan antes las reglas, la app de clientes verá solo «Cualquier profesional».
- 2026-12-01 · T08 · (este commit) · CF aplicarBajaEmpleado (Auth disabled + revokeRefreshTokens + PIN inactivo,
  y al revés si se revierte); perteneceAEmpresa exige activo != false y acceso_bloqueado != true; baja en un batch.
- 2026-12-01 · T16 (parcial) · (este commit) · facturas con verifactu.hash_registro: sin delete y sin cambios en
  campos fiscales (camposFiscalesFactura); editarFactura avisa. PENDIENTE (decisión del usuario):
  · `cierres_caja`: la CF `cerrarCaja` (Z correlativo) NO la llama nadie; los TPV escriben el cierre desde la app
    (cierre_caja_service, tpv_peluqueria_screen, tpv_tienda_screen). Pasar los TPV a la CF antes de cerrar la regla.
  · Pedidos pagados editables por staff; «deshacer factura» en tab_pedidos_web_nazari borra facturas sin registro.
- 2026-12-01 · T17 · (este commit) · firma X-Hub-Signature-256 verificada si existe WHATSAPP_APP_SECRET.
  ⚠️ El usuario debe añadir el App Secret de Meta (functions/.env o secreto) para activarla.
- 2026-12-01 · T15 (parcial) · (este commit) · lead anónimo acotado (sin asignar, no recurrente, tamaño).
  PENDIENTE: staff solo edita sus tareas (revisar UI de tareas antes; no hecho).
- 2026-12-01 · T32 · (este commit) · CORRECCIÓN DEL ANÁLISIS: los TPV guardan precio_unitario como BASE (sin IVA) e
  iva_porcentaje; cerrarCaja estaba bien. Arreglado: resumen diario usaba IVA 10 % fijo y sin descuentos;
  onNuevoPedidoGenerarFactura no leía iva_porcentaje y convertía 0 % en 21 % (`||`).
- 2026-12-01 · T26 · (este commit) · vacaciones del finiquito desde el 1/1 del año de baja; indemnización
  obligatoria (improcedente, objetivo, ERE, fin de contrato) exenta hasta 180.000 €. Tests de finiquito
  actualizados (antes fijaban el comportamiento erróneo). Sin ejecutar (no hay Flutter).
- 2026-12-01 · T27 · (este commit) · ausencias: salario/30 × días naturales con tope en el salario; festivos_service
  itera por día de calendario (antes el cambio de hora hacía perder los festivos). Quedan otras dos fórmulas
  (VacacionesService.calcularDescuentoMes y nueva_solicitud_form) que ya usaban días naturales/30.
- 2026-12-01 · T31 (parcial) · (este commit) · turno nocturno (si hoy no hay jornada se usa la de ayer abierta, en
  obtenerFichajeHoy y fichajeHoyStream); jornada sin salida > 16 h no suma horas; CSV con comillas y anti-fórmulas.
  PENDIENTE: varias jornadas por día (los informes agrupan por fecha); horas extra según jornada_diaria;
  portal_empleado_screen lee fichajes sin distinguir originales/correcciones.
- 2026-12-01 · T14 · (este commit) · avisos de vacaciones y de arrastre a usuarios/{uid}/notificaciones.
- 2026-12-01 · T10 · (este commit) · pin_hash = sha256('fluix-pin:empresa:uid:PIN'); PIN en claro antiguo se migra al
  verificarlo; kiosco bloquea 60 s tras 5 fallos; empleados_fichaje solo admin/jefes. Sin CF (el kiosco es sesión admin).
  Dialogo de PIN: vacío = mantener. fichaje_demo_data sigue sembrando PIN en claro (se migra al usarse).
- 2026-12-01 · T12 (parcial) + T35 · (este commit) · CFs registrarCheckinFidelizacion y confirmarCanjeFidelizacion
  (lecturas antes que escrituras; personal del negocio puede confirmar); reglas: tarjetas_sellos y checkins solo CF,
  qr_canjes del propio cliente y pendientes. PENDIENTE de T12: monedas/trofeos (trofeos_service escribe monedero, que
  las reglas deniegan → conceder trofeos falla; pasar otorgarTrofeo a CF y unificar saldo en monedero/main).
  ⚠️ Desplegar funciones ANTES que reglas (si no, el check-in deja de funcionar entre medias).
- 2026-12-01 · T36 (parcial) · (este commit) · utils/fechasMadrid.ts (diaMadrid, horaMadrid; probado con cambios de hora)
  aplicado a generarFacturasResumenTpv, cerrarCaja y scheduledTareasVencenHoy. PENDIENTE: setHours(8) de
  calcularProximaFecha (tareas recurrentes) sigue en UTC.
- 2026-12-01 · T25 (parcial) · (este commit) · base CC = remuneración + prorrata de extras, sin paga del mes ni HE;
  base AT/desempleo/FP/FOGASA con HE; solidaridad sobre remuneración cotizable; IRPF proyecta devengo ordinario +
  pagas extra pendientes. PENDIENTE: tipos de la cuota de solidaridad 2026 (código usa 0,10/0,82 · 0,10/0,90 ·
  0,12/1,05; contrastar con la Orden de cotización 2026); tipo AT por defecto 1,75 % (ambulancias) para todos;
  el PDF calcula el «tipo AT» dividiendo por la base CC (con HE sale algo alto). Sin ejecutar tests (no hay Flutter).
- 2026-12-01 · T43 (parcial) · (este commit) · 303 con criterio de caja busca por fecha_pago; 'GB' fuera de la lista UE
  (303, facturación y 349). PENDIENTE: casillas de intracomunitarias, 0 %/exentas/recargo, cuotas a compensar,
  devengo forzoso del criterio de caja a 31/12 del año siguiente.
- 2026-12-01 · T45 · (este commit) · processInvoice: posible duplicado o subida de no-admin → needs_review;
  cantidades decimales; estado 'pendiente' (no 'emitida'); acepta empresa_ids y rechaza bajas.
- 2026-12-01 · T40-T42 BLOQUEADAS · la red de la sesión no resuelve www.agenciatributaria.es ni
  sede.agenciatributaria.gob.es; hace falta la especificación de la huella y el WSDL de VERI*FACTU
  (Veri-Factu_especificaciones_huella_hash_registros.pdf, SistemaFacturacion.wsdl). Permitir esos hosts o
  pegar los documentos. No cambiar la huella sin la especificación delante.

### Estado al cierre de esta sesión de trabajo
Hecho: T01-T11, T13, T14, T17, T20-T24, T26-T30, T32, T35, T45 · Parcial: T12, T15, T16, T25, T31, T33, T36, T43
Pendiente sin bloqueo: T06b, T44, T46 · Necesitan decisión del usuario: T16 (cierres de caja / pedidos), T34
Bloqueadas: T40-T42 (documentación AEAT)
Despliegue: funciones → `node scripts/backfill_profesionales_publicos.js --escribir` → reglas (firestore y storage).
