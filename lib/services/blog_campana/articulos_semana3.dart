import 'articulo_campana.dart';

// Semana 3 del calendario de blog: del 21 al 23 de diciembre.
// El 38 (texto personal) no se incluye: lo tiene que escribir su autor.
// Normativa revisada el 9/12/2026; confirmar antes de cada publicación.

final List<ArticuloCampana> articulosSemana3 = [
  ArticuloCampana(
    numero: 29, anio: 2026, mes: 12, dia: 21, hora: 9,
    titulo: 'Modelos 303, 390 y 130 de enero: qué tener listo ya',
    slug: 'modelos-303-390-130-enero',
    resumen: 'En enero se presentan el IVA del cuarto trimestre, el resumen anual de IVA y el pago fraccionado del IRPF. Qué es cada uno, qué papeles hacen falta y los plazos.',
    keywords: ['modelo 303 enero', 'modelo 390', 'modelo 130', 'impuestos enero autónomos'],
    etiquetas: ['Normativa', 'Impuestos'],
    imagen: '1554224155-6726b3ff858f',
    html: r'''<p><strong>Enero es el mes más cargado del año en impuestos.</strong> Además de lo de cada trimestre, toca presentar los resúmenes anuales. Si tienes los papeles listos antes de Navidad, enero será mucho más tranquilo.</p>
<h2>Los modelos de enero</h2>
<ul>
<li><strong>Modelo 303</strong>: el IVA del cuarto trimestre (octubre a diciembre). El IVA que has cobrado menos el que has pagado.</li>
<li><strong>Modelo 390</strong>: el resumen anual de IVA de todo el año. Tiene que cuadrar con los cuatro 303.</li>
<li><strong>Modelo 130</strong>: el pago fraccionado del IRPF del cuarto trimestre, para autónomos en estimación directa.</li>
<li><strong>Modelo 111</strong>: las retenciones de tus trabajadores y de los profesionales a los que pagas. Y el <strong>190</strong>, su resumen anual.</li>
<li><strong>Modelo 115</strong>: las retenciones del alquiler del local. Y el <strong>180</strong>, su resumen anual.</li>
</ul>
<h2>Los plazos</h2>
<p>Como referencia, el 111 y el 115 suelen presentarse hasta el 20 de enero, y el 303, el 390 y el 130 hasta el 30 de enero. En 2027 el 30 de enero cae en sábado: cuando el último día no es hábil, el plazo suele pasar al siguiente día hábil, pero <strong>confírmalo en el calendario oficial de la Agencia Tributaria</strong>. Si domicilias el pago, el plazo acaba unos días antes.</p>
<h2>Qué papeles hacen falta</h2>
<ol>
<li>Todas las facturas emitidas del trimestre, sin saltos de numeración.</li>
<li>Todas las facturas recibidas, a tu nombre y con tu NIF.</li>
<li>Las nóminas del trimestre y las facturas de profesionales con retención.</li>
<li>Los recibos del alquiler del local.</li>
<li>Para el 130, ingresos y gastos acumulados del año.</li>
</ol>
<h2>Consejo</h2>
<p>Pásale todo a tu gestoría antes del 10 de enero. En la última semana del mes todas van desbordadas y los errores aparecen con las prisas.</p>
'''
        + cierreFluix(
          'Con el plan Negocio + Fiscal, Fluix prepara los borradores de tus modelos trimestrales y anuales con tus facturas y nóminas, y te avisa de cada plazo en el panel.',
          '/unete-guadalajara#planes',
          'Ver el plan Negocio + Fiscal',
        )
        + '<p><small>Plazos orientativos. Consulta el calendario del contribuyente de la AEAT para 2027. Revisado el 9 de diciembre de 2026.</small></p>',
  ),

  ArticuloCampana(
    numero: 30, anio: 2026, mes: 12, dia: 21, hora: 16, minuto: 30,
    titulo: 'Rebajas de enero: prepara stock y precios en una tarde',
    slug: 'rebajas-enero-preparar-precios',
    resumen: 'Qué rebajar, cómo marcar el precio anterior como pide la ley y cómo controlar lo que queda para no quedarte sin lo que más se vende.',
    keywords: ['rebajas enero', 'precio anterior rebajas ley', 'preparar rebajas tienda', 'stock rebajas'],
    etiquetas: ['Comercio', 'Sectores'],
    html: r'''<p><strong>Las rebajas empiezan el 7 de enero en muchas tiendas, pero se preparan antes de Nochebuena.</strong> Una tarde con el inventario delante te ahorra improvisar con la tienda llena.</p>
<h2>1. Qué rebajar</h2>
<ul>
<li><strong>Temporada</strong>: lo que no se va a vender en primavera.</li>
<li><strong>Tallas o colores sueltos</strong> que se quedan colgados.</li>
<li><strong>Lo que lleva meses sin moverse</strong>: mejor recuperar algo que tenerlo ocupando espacio.</li>
</ul>
<p>Y lo que no: los productos que se venden bien todo el año a su precio.</p>
<h2>2. El precio anterior, como dice la ley</h2>
<p>Desde 2022, cuando anuncias una rebaja, el precio anterior que muestras tiene que ser <strong>el más bajo que hayas aplicado en los 30 días anteriores</strong>. No vale subir el precio en diciembre para «rebajarlo» en enero. Las rebajas, además, tienen que estar en un lugar visible y separadas de lo que no está rebajado, si se mezclan.</p>
<h2>3. Cuánto rebajar</h2>
<p>Haz dos o tres escalones (por ejemplo, 20 %, 30 % y 50 %) en lugar de un precio distinto para cada cosa. Es más fácil de entender para el cliente y de cambiar para ti. Calcula que en ningún escalón vendes por debajo de lo que te costó, salvo lo que quieras liquidar del todo.</p>
<h2>4. Controla lo que queda</h2>
<p>En rebajas se vende rápido. Si no sabes lo que te queda, acabas diciendo «creo que hay en el almacén». Ten el stock al día y revisa cada noche lo que se ha vendido.</p>
<h2>5. Avisa a tus clientes</h2>
<p>Un mensaje a tus clientes habituales el día antes, si te han dado permiso, y un cartel en el escaparate con la fecha de inicio.</p>
'''
        + cierreFluix(
          'El TPV de Fluix lleva el stock de cada producto: cambias el precio una vez y se aplica en la caja y en el catálogo de tu web, y cada noche ves lo que se ha vendido.',
          '/tu-web-catalogo',
          'Ver el catálogo conectado',
        )
        + '<p><small>Fuente: artículo 20 de la Ley 7/1996 de Ordenación del Comercio Minorista, en su redacción vigente. Revisado el 9 de diciembre de 2026.</small></p>',
  ),

  ArticuloCampana(
    numero: 31, anio: 2026, mes: 12, dia: 21, hora: 22,
    titulo: 'Tarjeta de sellos digital: fidelizar sin cartulinas',
    slug: 'tarjeta-sellos-digital-fidelizar',
    resumen: 'La tarjeta de cartón se pierde, se moja y se olvida en otra cartera. Cuántos sellos poner, qué premio funciona y por qué la digital te dice más de tus clientes.',
    keywords: ['tarjeta de sellos', 'fidelizar clientes cafetería', 'programa de puntos', 'tarjeta fidelización digital'],
    etiquetas: ['Clientes y ventas'],
    html: r'''<p><strong>La tarjeta de «el décimo café gratis» funciona. El problema es la cartulina:</strong> se pierde, se queda en otra cartera, se moja. Y tú no sabes cuántos clientes la usan ni quién ha dejado de venir.</p>
<h2>Cuántos sellos</h2>
<p>Lo bastante cerca para que el cliente lo vea alcanzable. Algunas referencias:</p>
<ul>
<li><strong>Cafetería</strong>: 8 a 10 cafés.</li>
<li><strong>Peluquería</strong>: 5 a 6 servicios.</li>
<li><strong>Panadería o tienda</strong>: por importe, por ejemplo un sello cada 10 €.</li>
</ul>
<p>Un truco que funciona: regalar el primer sello al darse de alta. Quien empieza con uno siente que ya ha avanzado.</p>
<h2>Qué premio</h2>
<p>Algo que el cliente valore y a ti no te cueste mucho: un café, un tratamiento corto, un postre. El premio no tiene que ser caro, tiene que apetecer.</p>
<h2>Ventajas de la tarjeta digital</h2>
<ul>
<li><strong>No se pierde</strong>: va en el móvil del cliente.</li>
<li><strong>Sabes quién viene</strong>: cuántas veces, cada cuánto y quién ha dejado de venir.</li>
<li><strong>Puedes avisar</strong>: «te falta un sello para tu café gratis».</li>
<li><strong>No hay trampas</strong> con sellos copiados.</li>
</ul>
<h2>Cómo lanzarla</h2>
<p>Un cartel en la caja con un QR, y que el equipo lo ofrezca al cobrar: «¿quieres que te apunte el sello?». En un mes tendrás a la mayoría de tus habituales dentro.</p>
'''
        + cierreFluix(
          'En Fluix tus clientes acumulan sellos en la app, ven cuánto les falta para el premio y tú ves quién viene y quién ha dejado de venir. Sin cartulinas.',
          '/unete-guadalajara#planes',
          'Ver los planes de Fluix',
        ),
  ),

  ArticuloCampana(
    numero: 32, anio: 2026, mes: 12, dia: 22, hora: 8, minuto: 30,
    titulo: 'Lotería de Navidad: si has vendido participaciones y toca, qué hacer',
    slug: 'loteria-navidad-participaciones-premio',
    resumen: 'Muchos bares y comercios venden participaciones. Si toca, quién cobra, cómo se reparte y qué parte paga impuestos. Léelo antes del sorteo.',
    keywords: ['participaciones lotería navidad', 'premio lotería impuestos', 'cobrar participación lotería', 'bar vende lotería'],
    etiquetas: ['Normativa', 'Barrio y comunidad'],
    html: r'''<p><strong>Si tu bar o tu comercio vende participaciones de Lotería de Navidad, este artículo es para hoy.</strong> Si toca, conviene saber qué hacer antes de que llegue la gente con sus papeletas.</p>
<h2>Quién es el dueño del décimo</h2>
<p>Las participaciones son una parte de un décimo que tiene <strong>quien las emite</strong>: tu negocio. Es decir, tú guardas el décimo y respondes ante los que tienen participaciones. Si alguna participación no se vendió, esa parte del premio es tuya.</p>
<h2>Cómo se cobra</h2>
<ol>
<li><strong>Guarda el décimo</strong> en un lugar seguro y haz una foto por las dos caras.</li>
<li>Para premios grandes, el décimo se cobra en una entidad bancaria colaboradora. Lo más práctico es abrir una cuenta específica para el premio.</li>
<li>Haz una <strong>lista de los participantes</strong> que vayan llegando, con su nombre, DNI y número de participación, y cuánto les corresponde.</li>
<li>Paga a cada uno contra la entrega de su participación original.</li>
</ol>
<h2>Los impuestos</h2>
<p>Los premios de loterías del Estado tienen un gravamen especial del 20 % sobre lo que pasa de <strong>40.000 € por décimo</strong>, y el banco lo retiene al pagar. Con participaciones, esa parte exenta se reparte en proporción a lo que juega cada uno. Para que Hacienda no te considere a ti ganador de todo el premio, el banco o tu gestoría te pedirán identificar a todos los participantes: por eso la lista del paso 3 es tan importante.</p>
<h2>El recargo</h2>
<p>Si vendes participaciones con un pequeño recargo (por ejemplo, 5 € por 4 € jugados), tiene que estar indicado en la papeleta. El recargo no juega.</p>
<h2>Antes del sorteo</h2>
<p>Comprueba que cada participación lleva el número, la cantidad jugada, el recargo si lo hay, tus datos y tu sello. Y guarda la matriz de las que has vendido.</p>
<p>Si toca un premio grande, habla con tu gestoría antes de cobrar. ¡Y que toque!</p>
'''
        + cierreFluix(
          'En el blog de Fluix publicamos cada semana guías como esta para negocios: impuestos, papeleo y clientes, explicados en claro.',
          '/blog',
          'Leer más artículos del blog',
        )
        + '<p><small>Información general. Para premios importantes, consulta a tu gestoría o a tu entidad bancaria. Revisado el 9 de diciembre de 2026.</small></p>',
  ),

  ArticuloCampana(
    numero: 33, anio: 2026, mes: 12, dia: 22, hora: 16, minuto: 30,
    titulo: 'Ticket medio: la cifra que más dice de tu negocio y cómo subirla',
    slug: 'ticket-medio-como-subirlo',
    resumen: 'Cómo se calcula el ticket medio, por qué importa más que las ventas totales y seis formas de subirlo sin subir los precios.',
    keywords: ['ticket medio', 'cómo aumentar ticket medio', 'ventas restaurante', 'venta cruzada'],
    etiquetas: ['Dinero y gestión'],
    html: r'''<p><strong>El ticket medio es lo que gasta de media cada cliente.</strong> Se calcula dividiendo las ventas entre el número de tickets (o de comensales, en un restaurante). Es la cifra que mejor dice si vendes bien a la gente que ya tienes.</p>
<h2>Por qué importa</h2>
<p>Conseguir clientes nuevos cuesta. Subir un poco lo que gasta cada uno de los que ya entran, no tanto. Con un ejemplo <strong>ilustrativo</strong>: una cafetería con 150 tickets al día y un ticket medio de 4,20 € factura 630 € diarios. Si sube a 4,70 €, son 75 € más al día, más de 2.000 € al mes, con los mismos clientes.</p>
<h2>6 formas de subirlo sin subir precios</h2>
<ol>
<li><strong>Sugerir</strong>: «¿Te pongo un cruasán con el café?». La pregunta que más vende es la que no se hace.</li>
<li><strong>Combinados</strong>: desayuno o menú con precio cerrado, un poco más barato que por separado.</li>
<li><strong>Tamaños</strong>: ofrecer el grande primero.</li>
<li><strong>Servicios añadidos</strong> en peluquería: tratamiento, mascarilla, peinado.</li>
<li><strong>Productos para casa</strong>: el champú que has usado, el pan para mañana.</li>
<li><strong>Carta ordenada</strong>: los platos con más margen, en el lugar donde más se mira.</li>
</ol>
<h2>Míralo cada semana</h2>
<p>Por días, por franjas y, si puedes, por persona del equipo. Verás quién vende mejor y qué hace distinto, y podrás contárselo al resto.</p>
'''
        + cierreFluix(
          'El panel de Fluix te enseña el ticket medio de cada día y cada semana, y qué productos y servicios lo suben, sin hacer cuentas.',
          '/unete-guadalajara#planes',
          'Ver los planes de Fluix',
        ),
  ),

  ArticuloCampana(
    numero: 34, anio: 2026, mes: 12, dia: 22, hora: 22,
    titulo: 'WhatsApp con clientes: qué puedes enviar y qué no',
    slug: 'whatsapp-clientes-que-puedes-enviar',
    resumen: 'Un recordatorio de cita no es lo mismo que una oferta. Qué mensajes puedes mandar sin pedir permiso, cuáles necesitan consentimiento y cómo guardarlo.',
    keywords: ['whatsapp clientes ley', 'enviar publicidad whatsapp', 'consentimiento comunicaciones comerciales', 'rgpd whatsapp negocio'],
    etiquetas: ['Normativa', 'Clientes y ventas'],
    html: r'''<p><strong>No todos los mensajes son iguales para la ley.</strong> Un recordatorio de la cita de mañana es parte del servicio. Una oferta de rebajas es publicidad, y para eso necesitas permiso.</p>
<h2>Lo que puedes enviar</h2>
<p>Mensajes que tienen que ver con el servicio que el cliente ha pedido:</p>
<ul>
<li>Confirmación y recordatorio de una reserva o una cita.</li>
<li>Aviso de que su pedido está listo.</li>
<li>Cambios de hora o cancelaciones.</li>
</ul>
<h2>Lo que necesita permiso</h2>
<p>Ofertas, promociones, novedades y felicitaciones con publicidad. Según la ley de servicios de la sociedad de la información (LSSI), necesitas que el cliente lo haya aceptado antes. Hay una excepción: si ya es cliente y le ofreces productos parecidos a los que te compró, puedes enviarle publicidad siempre que le hayas dado la opción de decir que no, al recoger sus datos y en cada mensaje.</p>
<h2>Cómo pedir y guardar el permiso</h2>
<ul>
<li>Una casilla sin marcar al reservar o al darse de alta: «Quiero recibir ofertas y novedades».</li>
<li>Guarda cuándo y cómo lo aceptó.</li>
<li>Que darse de baja sea igual de fácil: un «responde BAJA» basta.</li>
</ul>
<h2>Cuidado con</h2>
<ul>
<li><strong>Los grupos de WhatsApp con clientes</strong>: todos ven el número de todos. Mejor listas de difusión o un canal.</li>
<li><strong>El móvil personal del dueño</strong>: si se pierde o cambias de número, pierdes los datos y el historial.</li>
<li><strong>Mandar demasiado</strong>: aunque sea legal, cansa.</li>
</ul>
'''
        + cierreFluix(
          'Fluix manda los recordatorios de cita y reserva por ti y guarda qué clientes han aceptado recibir ofertas, para que sepas a quién puedes escribir.',
          '/tu-web-reservas',
          'Ver las reservas con recordatorio',
        )
        + '<p><small>Fuente: artículo 21 de la Ley 34/2002 (LSSI) y RGPD. Información general; consulta tu caso. Revisado el 9 de diciembre de 2026.</small></p>',
  ),

  ArticuloCampana(
    numero: 35, anio: 2026, mes: 12, dia: 23, hora: 9,
    titulo: '¿Ticket o factura? Cuándo te pueden pedir factura completa',
    slug: 'ticket-o-factura-completa',
    resumen: 'El ticket de caja es una factura simplificada. Límites, cuándo un cliente puede exigir factura completa, qué datos pedirle y cómo hacerla desde la caja.',
    keywords: ['factura simplificada', 'ticket o factura', 'factura completa cliente', 'límite factura simplificada'],
    etiquetas: ['Normativa', 'Facturación'],
    html: r'''<p><strong>El ticket que das en caja es, legalmente, una factura simplificada.</strong> Vale para la mayoría de las ventas, pero tiene límites, y hay clientes que te pueden pedir una factura completa.</p>
<h2>Cuándo vale el ticket</h2>
<p>Con carácter general, puedes emitir factura simplificada cuando la venta no pasa de <strong>400 €</strong> con IVA. En algunos sectores, como comercio minorista, hostelería y restauración, peluquería o servicios de lavandería, el límite sube a <strong>3.000 €</strong>.</p>
<h2>Cuándo te piden factura completa</h2>
<p>Cuando el cliente es una empresa o un autónomo y quiere deducirse el IVA. Si te la pide, tienes que hacérsela. Pasa mucho con comidas de trabajo, cenas de empresa, compras de material y servicios para su negocio.</p>
<h2>Qué datos pedir</h2>
<ul>
<li>Nombre o razón social.</li>
<li>NIF.</li>
<li>Domicilio.</li>
</ul>
<p>Con esos datos, la factura completa lleva además el IVA desglosado: base, tipo y cuota.</p>
<h2>Si el cliente la pide después</h2>
<p>Puedes hacerle la factura completa a partir del ticket, indicando el número del ticket original. Lo más cómodo es que se pueda hacer en la misma caja, en el momento.</p>
<h2>Errores comunes</h2>
<ul>
<li>Hacer factura completa en un programa distinto al de la caja y que no cuadre la numeración.</li>
<li>No guardar la relación entre el ticket y la factura.</li>
<li>Poner los datos del cliente a mano en el ticket.</li>
</ul>
'''
        + cierreFluix(
          'Con el TPV de Fluix conviertes un ticket en factura completa en la misma caja: buscas al cliente o metes su NIF y listo, con VeriFactu y la numeración en orden.',
          '/unete-guadalajara#planes',
          'Ver el TPV de Fluix',
        )
        + '<p><small>Fuente: artículo 4 del Reglamento de facturación (Real Decreto 1619/2012). Revisado el 9 de diciembre de 2026.</small></p>',
  ),

  ArticuloCampana(
    numero: 36, anio: 2026, mes: 12, dia: 23, hora: 16, minuto: 30,
    titulo: 'Cómo contestar a una mala reseña (con ejemplos)',
    slug: 'como-contestar-mala-resena',
    resumen: 'Una mala reseña bien contestada puede darte más clientes que una buena. Tres respuestas modelo: cuando te has equivocado, cuando el cliente es injusto y cuando es falsa.',
    keywords: ['responder mala reseña', 'contestar reseña negativa', 'ejemplos respuesta reseña', 'reseña falsa google'],
    etiquetas: ['Clientes y ventas'],
    html: r'''<p><strong>Quien lee una mala reseña lee también tu respuesta.</strong> Y muchas veces decide por la respuesta. Antes de contestar, espera unas horas: nunca respondas en caliente.</p>
<h2>Las reglas</h2>
<ul>
<li>Agradece, aunque cueste.</li>
<li>No discutas en público ni des datos del cliente.</li>
<li>Explica lo que vas a hacer, no excusas.</li>
<li>Ofrece seguir la conversación en privado.</li>
</ul>
<h2>Caso 1: te has equivocado</h2>
<p><em>«Gracias, Marta, por contarlo. Tienes razón: el sábado nos desbordamos y la espera fue demasiado larga. Ya hemos reforzado el equipo los fines de semana. Nos encantaría que nos dieras otra oportunidad; escríbenos y te invitamos al café.»</em></p>
<h2>Caso 2: el cliente es injusto</h2>
<p><em>«Gracias por tu opinión. Sentimos que el corte no fuera lo que esperabas. Antes de empezar lo hablamos y te enseñamos la foto de referencia, pero entendemos que el resultado no te convenciera. Si quieres, pásate y lo ajustamos sin coste.»</em></p>
<p>Sin decir «miente»: los hechos, con calma. El lector saca sus conclusiones.</p>
<h2>Caso 3: la reseña es falsa</h2>
<p><em>«Hola. No encontramos ninguna reserva ni visita con tu nombre en la fecha que indicas. Si has estado con nosotros, escríbenos y lo revisamos encantados.»</em></p>
<p>Y, además, denúnciala a Google desde tu perfil de empresa como contenido que no cumple sus políticas.</p>
<h2>Después</h2>
<p>Si la queja tenía razón, arréglalo de verdad. Y pide reseñas a tus clientes contentos: una mala entre muchas buenas pesa poco.</p>
'''
        + cierreFluix(
          'Fluix te avisa de cada valoración nueva y te deja contestarla desde el móvil, para que ninguna se quede sin respuesta.',
          '/tu-web-resenas',
          'Ver las reseñas en la web',
        ),
  ),

  ArticuloCampana(
    numero: 37, anio: 2026, mes: 12, dia: 23, hora: 22,
    titulo: 'Pedidos para recoger: móntalo en tu web sin comisiones',
    slug: 'pedidos-para-recoger-web-sin-comisiones',
    resumen: 'Roscones, encargos, comida para llevar: con un catálogo en tu web y pedidos para recoger, el cliente compra contigo directamente, sin plataformas de reparto.',
    keywords: ['pedidos online sin comisión', 'pedidos para recoger', 'click and collect', 'encargos online panadería'],
    etiquetas: ['Clientes y ventas'],
    imagen: '1504674900247-0877df9cc836',
    html: r'''<p><strong>No todo el mundo quiere reparto a domicilio.</strong> Muchos clientes prefieren encargar y pasar a recoger: el roscón de Reyes, la bandeja de canapés, el pollo asado del domingo, un regalo. Y para eso no necesitas una plataforma que se lleve comisión.</p>
<h2>Cómo funciona</h2>
<ol>
<li>El cliente entra en tu web, elige productos de tu catálogo y la hora de recogida.</li>
<li>Paga online o al recoger, como tú decidas.</li>
<li>Te llega el pedido al momento, con su nombre y su teléfono.</li>
<li>Le avisas cuando esté listo y viene a por él.</li>
</ol>
<h2>Qué poner en el catálogo</h2>
<ul>
<li>Lo que más se encarga, con foto y precio.</li>
<li>Opciones claras: tamaño, relleno, raciones.</li>
<li>Cuánto tiempo hace falta para preparar cada cosa.</li>
</ul>
<h2>Para no volverte loco</h2>
<ul>
<li><strong>Franjas de recogida</strong> con un número máximo de pedidos por franja.</li>
<li><strong>Fecha límite</strong> para los encargos especiales: «los roscones del 6, hasta el día 4».</li>
<li><strong>Pago por adelantado</strong> en los encargos grandes.</li>
</ul>
<h2>Las cuentas</h2>
<p>Con un ejemplo <strong>ilustrativo</strong>: 40 pedidos al mes de 25 € con una comisión del 25 % son 250 € al mes para la plataforma. Con pedidos para recoger desde tu web, ese dinero se queda en tu negocio.</p>
'''
        + cierreFluix(
          'Con Fluix publicas tu catálogo en la web, recibes pedidos para recoger sin comisión por pedido y los gestionas desde el móvil.',
          '/tu-web-catalogo',
          'Ver el catálogo y los pedidos',
        ),
  ),
];
