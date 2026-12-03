# Tarea: corregir cobro y entrega de ebooks en la web de Nazarí

Estado: **pendiente de aprobación** (no implementado, no desplegado). Rama: `claude/nice-gates-9icjy1`.
Detectado el 03/12/2026 en la auditoría de fallos silenciosos (reproducido en el emulador).

## Fallos

| # | Fallo | Qué pasa | Pierde |
|---|---|---|---|
| A | Libro en papel con fichero de ebook se cobra como ebook (72 libros) | Carrito muestra precio papel (p. ej. 15 €), Stripe cobra el digital (8,99 €), sin envío; el pedido queda como ebook y se envía la descarga | Nazarí cobra de menos; el cliente pidió papel |
| B | El botón «Comprar ebook» no entrega nada | La web manda `ebook_<slug>`; `_entregarEbooks` busca ese id literal, no existe y lo omite sin avisar | El cliente paga y no recibe nada |
| C | 5 libros con precio digital y sin fichero | Se venden como ebook y no hay nada que entregar, sin aviso | El cliente |
| D | Errores que solo van a la consola | Espejo del pedido, aviso a Nazarí, recuperar dirección, vigilante nocturno | Nadie se entera |

Código: `functions/src/nazariEbooks.ts` → `_resolverPrecioNazari` (≈l. 284, único uso l. 494),
`_entregarEbooks` (l. 58; usos l. 874, 1029, 1196). Web: `webs-empresa/nazari/libro.html`
(botón ebook según `precio_digital`, l. 1157) y `cart.js` (no envía `es_ebook`).

## Cambios propuestos

1. `_resolverPrecioNazari`: es ebook **solo** si el cliente lo pide (`es_ebook` o prefijo `ebook_`),
   no por tener fichero. Papel → precio papel, envío y dirección. Devolver el id real del libro y
   guardarlo en los artículos del pedido.
2. `_entregarEbooks`: quitar prefijo `ebook_`, buscar por id y luego por slug; entregar solo
   artículos ebook (`es_ebook === true` o prefijo). Arregla también pedidos en curso.
3. Ebook sin fichero: rechazar en el checkout (400, «Este ebook no está disponible»); en la
   entrega, contarlo como fallo + `registrarIncidencia`.
4. D: `registrarIncidencia` en cada `catch` que hoy solo hace `console.*`.
5. (Opcional, webs-empresa) `libro.html`: botón de ebook solo si hay fichero. Subir a Hostinger
   borrando antes.

Cada cambio con su prueba en el emulador.

## Impacto

- Solo la tienda web de Nazarí. Desplegar solo `crearCheckoutNazari`, `stripeWebhookNazari`,
  `onPedidoNazariPagado`, `sincronizarPedidosNazari`, `simularCompraEbook` (no «TODAS»).
- Las compras en papel de los 72 libros pasan a cobrarse bien (más envío).
- Los 5 libros de C dejan de venderse como ebook hasta subir fichero o quitar precio digital.
- Pedidos ya cobrados: no se corrigen solos; revisión manual (abajo).
- Marcha atrás: redesplegar el código anterior de esas funciones con `deploy-functions`.
- Pruebas sin tarjetas reales: emulador con Stripe simulado; tras desplegar, abrir el Checkout
  sin pagar (precio, envío, dirección); «Simular compra» desde Fluix (escribe un pedido de 0 € en
  producción → pedir confirmación). Pago completo requiere modo test de Stripe en Nazarí (hoy no existe).

## Pedidos afectados (dinero de por medio)

Desde la sesión de Claude no hay acceso: sin credenciales de Google/Firebase, pedidos protegidos
por reglas (403, correcto), `FIREBASE_TOKEN` solo en secretos de GitHub Actions, claves de Stripe
y Resend en Secret Manager. Opciones de solo lectura:

1. (Recomendada) Workflow manual de diagnóstico con `FIREBASE_TOKEN` que devuelva solo nº de
   pedido, fecha, importe y tipo de fallo (A/B/C), sin datos personales.
2. Clave de Stripe restringida de solo lectura (vía formulario seguro, nunca por chat).
3. Revisión manual: Stripe → Payments (cobros de 8,99/9,99/10,99 € en libros más caros en papel);
   Fluix → Pedidos web (pagados con ebook sin email de descarga; «ebook» sin dirección).

Qué hacer con cada caso (enviar ebook/libro, devolver diferencia, avisar) lo decide el propietario.

## ¿Lo ha notado Nazarí?

Sin evidencia en el repositorio. Hasta el 02/12 tampoco salían los emails, así que una queja se
habría confundido con eso. Preguntar a Nazarí por: «pedí papel y me llegó ebook», «pagué el ebook
y no llega», pedidos en papel no enviados, disputas o devoluciones en Stripe.

## Decisiones pendientes

1. Los 5 libros con fichero y sin precio digital (`como-pudiste-hacerme-esto-a-mi`,
   `el-mecanismo`, `el-ruido-que-haces-al-vivir`, …): ¿solo digitales?
2. Vía de acceso a los pedidos (1, 2 o 3).
3. Visto bueno para implementar (sin desplegar) y, aparte, para desplegar.
