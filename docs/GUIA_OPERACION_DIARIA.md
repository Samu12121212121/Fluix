# Guía de operación diaria (Fluix en producción)

Corta a propósito. Detalle técnico en `ARQUITECTURA_FLUIX.md` (§10.7 avisos, §14.2.1 cachés).

## Qué revisar cada día (5 minutos, por la mañana)

1. **Informe de salud** (llega a `info@fluixtech.com` y a la bandeja/push del propietario de la
   plataforma a las 08:00; histórico en Firestore `informes_salud/<AAAA-MM-DD>`).
   - «✅ Fluix <fecha>: todo en orden» → nada más que hacer en este punto.
   - «⚠️ … N problemas» → leer cada sección y seguir la tabla de abajo.
   - **Si no ha llegado** a las 08:30: eso ya es un fallo (ver «No llega el informe»).
2. **Stripe** (dashboard de cada cuenta: Fluix y Nazarí) → Developers → Webhooks:
   - `stripeWebhookNazari`, `stripeWebhook`, `stripeWebhookTienda`: último evento con **200**
     y 0 % de errores en 24 h.
   - Payments: pagos «Succeeded» de ayer = pedidos pagados en Fluix (Nazarí → Pedidos web).
3. **Resend** → Emails: los de las últimas 24 h en «Delivered». Mirar «Bounced», «Complained»
   o «Failed» (también salen en el informe, pero aquí se ve el motivo).

## Qué hacer si falla X

| Síntoma | Dónde mirar | Qué hacer |
|---|---|---|
| No llega el informe de salud | Firebase → Functions → `informeSaludDiario` → Registros; Resend → Emails | Si la función falló: leer el error. Si se ejecutó pero no hay email: problema de Resend (fila siguiente). |
| Emails «Failed»/no salen | Resend → Emails (motivo); Firestore `registro_emails` | Clave inválida → rotar `RESEND_API_KEY` en Secret Manager y redesplegar las funciones con «deploy-functions». Dominio no verificado → todo debe salir de `noreply@fluixtech.com`. Si un cliente no recibe: reenviar desde la app (Pedidos web → Reenviar confirmación). |
| Email «Bounced» | Resend (dirección rebotada) | Corregir el email del cliente en el pedido/reserva y reenviar. |
| Webhook de Stripe con 400 | Stripe → Webhooks → evento → respuesta | Casi siempre secreto equivocado: cada endpoint tiene el suyo (`STRIPE_WEBHOOK_SECRET`, `_TIENDA`, `_NAZARI`). Copiar el «Signing secret» del endpoint a Secret Manager y redesplegar esa función. Luego «Resend» el evento desde Stripe. |
| Webhook con 500 | Firebase → Functions → registros de la función | Error de código o de datos; Stripe reintenta solo durante 3 días. Avisar a desarrollo con el id del evento. |
| Pago cobrado pero pedido sin pagar en Fluix | Stripe (pago) + `pedidos_web_nazari` | Reenviar el evento del webhook desde Stripe. Si sigue: `sincronizarPedidosNazari` (02:00) lo recoge la noche siguiente. |
| La web no muestra un cambio hecho en Fluix | Abrir en el navegador el fichero de caché de esa web (ver abajo) y mirar la fecha «generado …» | Si la fecha es vieja: Functions → registros de `onCatalogoWebCambio` (Nazarí) / `onAcentuarteCatalogoCambio` (Acentuarte). Regenerar a mano: `regenerarCacheNazari?key=…` o `regenerarCacheAcentuarte?key=…` (clave `CACHE_REGEN_KEY`). Si la fecha es nueva: es caché del navegador → Ctrl+F5. |
| La caché de Acentuarte empieza por `var LIBROS` o `_NAZ_` | — | Es el fallo del 03/12: no debería repetirse (las reglas lo impiden). Regenerar con `regenerarCacheAcentuarte` y avisar a desarrollo. |
| Un empleado no puede cambiar de empresa | App → Cambiar negocio | La lista se carga aunque falle una empresa (1.0.35+). Si falta una: revisar `empresa_ids` del usuario en `usuarios/<uid>`. |
| La app de Windows de Granada no arranca / no sube imágenes | Versión instalada | Instalar el último zip del workflow «Windows — Build». |
| Reserva de Juanita no llega | Firestore `empresas/<Juanita>/reservas` + `incidencias` | Si no se creó: la web llama a `crearReservaWeb`; mirar sus registros. Si se creó pero no hay email: Resend. |

Ficheros de caché (deben llevar la hora de la última edición):
- Acentuarte: `https://firebasestorage.googleapis.com/v0/b/planeaapp-4bea4.firebasestorage.app/o/cache%2FpU4wGaElcyoDR5dA0YNO%2Fcatalogo-data.js?alt=media`
- Nazarí: `https://firebasestorage.googleapis.com/v0/b/planeaapp-4bea4.firebasestorage.app/o/cache%2Fcatalogo-data.js?alt=media`

Regla de oro: nada se despliega sin pasar por los workflows (`deploy-functions`, «Windows — Build»…)
desde `main`, y en Hostinger siempre **borrar antes de subir** (si no, crea «fichero (1)»).
