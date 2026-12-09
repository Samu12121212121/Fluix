import 'articulo_campana.dart';

// Semana 2 del calendario de blog (segunda parte): del 17 al 20 de diciembre.
// Normativa revisada el 9/12/2026; confirmar antes de cada publicación.

final List<ArticuloCampana> articulosSemana2b = [
  ArticuloCampana(
    numero: 21, anio: 2026, mes: 12, dia: 17, hora: 9,
    titulo: 'Cotizaciones 2027: el MEI sube al 1 % y qué notarás',
    slug: 'cotizaciones-2027-mei-autonomos',
    resumen: 'En 2027 el Mecanismo de Equidad Intergeneracional pasa del 0,9 % al 1 %. Qué es, cuánto se nota en una nómina y qué se sabe de la cuota de autónomos.',
    keywords: ['cotizaciones 2027', 'mei 2027', 'cuota autónomos 2027', 'mecanismo equidad intergeneracional'],
    etiquetas: ['Normativa', 'Nóminas'],
    html: r'''<p><strong>Desde el 1 de enero de 2027 el MEI pasa del 0,9 % al 1 % de la base de cotización.</strong> Es una subida pequeña, pero se nota en cada nómina y la pagan empresa y trabajador.</p>
<h2>Qué es el MEI</h2>
<p>El Mecanismo de Equidad Intergeneracional es una cotización añadida para reforzar el fondo de reserva de las pensiones. Empezó en 2023 con un 0,6 % y sube cada año una décima hasta llegar al 1,2 % en 2029.</p>
<h2>Quién lo paga</h2>
<p>En las nóminas se reparte: la mayor parte la paga la empresa (en torno a cinco sextas partes) y el resto el trabajador. Los autónomos también lo pagan, incluido dentro de su cuota.</p>
<h2>Cuánto se nota</h2>
<p>Con un ejemplo <strong>aproximado</strong>: para una base de cotización de 1.500 € al mes, una décima más son 1,50 € al mes en total, unos 1,25 € para la empresa y 0,25 € para el trabajador. Por persona es poco; en una plantilla de diez, son 150 € más al año para la empresa. Súmalo a la subida del salario mínimo y a los convenios.</p>
<h2>¿Y la cuota de autónomos?</h2>
<p>Las cuotas por tramos de ingresos tenían que revisarse para 2027. A principios de diciembre se ha publicado que el Gobierno las prorrogará, como ya pasó en 2026, pero a la hora de escribir esto no hay texto definitivo en el BOE. Lo actualizaremos cuando salga. Mientras tanto, revisa en qué tramo estás: si tus rendimientos de 2026 han cambiado mucho, puede que te toque cambiar de tramo.</p>
<h2>Qué revisar en enero</h2>
<ol>
<li>Que la primera nómina de 2027 aplica los tipos nuevos.</li>
<li>Que las bases mínimas suben con el nuevo SMI.</li>
<li>Tu tramo de autónomo y, si hace falta, pedir el cambio en Import@ss.</li>
</ol>
'''
        + cierreFluix(
          'Las nóminas de Fluix aplican los tipos de cotización de cada año sin que tengas que tocar nada, por 7 € por persona al mes. Ves el coste de empresa de cada trabajador antes de pagar.',
          '/unete-guadalajara#planes',
          'Ver los planes con nóminas',
        )
        + '<p><small>Revisado el 9 de diciembre de 2026. La cuota de autónomos de 2027 está pendiente de publicación en el BOE.</small></p>',
  ),

  ArticuloCampana(
    numero: 22, anio: 2026, mes: 12, dia: 17, hora: 16, minuto: 30,
    titulo: 'Señal en las reservas: cuándo pedirla y cuánto',
    slug: 'senal-reservas-cuando-cuanto',
    resumen: 'Pedir una señal reduce los plantones, pero mal planteada espanta clientes. Para qué servicios tiene sentido, qué importe y cómo escribir la política.',
    keywords: ['señal reserva', 'depósito reserva restaurante', 'pago por adelantado cita', 'política cancelación'],
    etiquetas: ['Clientes y ventas', 'Reservas'],
    imagen: '1517248135467-4c7edcad34c4',
    html: r'''<p><strong>Una señal no es para ganar dinero con quien no viene: es para que venga.</strong> Quien ha pagado algo por adelantado avisa si no puede ir. Pero pedirla en todo y por mucho dinero espanta a los clientes de siempre.</p>
<h2>Cuándo tiene sentido</h2>
<ul>
<li><strong>Grupos</strong>: mesas de 8 o más, cenas de empresa, celebraciones.</li>
<li><strong>Días fuertes</strong>: Nochebuena, Nochevieja, San Valentín, el puente.</li>
<li><strong>Servicios largos</strong>: color, mechas, tratamientos de más de una hora.</li>
<li><strong>Clientes nuevos</strong> que reservan online por primera vez.</li>
</ul>
<p>Para el cliente de toda la vida que reserva un martes, normalmente no hace falta.</p>
<h2>Cuánto</h2>
<p>Lo suficiente para que importe, no tanto como para que asuste. Algunas referencias habituales:</p>
<ul>
<li>Restaurantes: entre 5 y 20 € por persona en días especiales, o el 20-30 % del menú cerrado.</li>
<li>Peluquería y estética: entre 10 y 20 €, o un porcentaje del servicio largo.</li>
</ul>
<h2>La política, por escrito</h2>
<p>Que se vea antes de pagar, en la web y en el mensaje de confirmación. Por ejemplo:</p>
<p><em>«Para reservar pedimos una señal de 10 € por persona, que se descuenta de la cuenta. Si cancelas con más de 24 horas, te la devolvemos entera. Si cancelas después o no vienes, la señal no se devuelve.»</em></p>
<h2>Lo que no hay que hacer</h2>
<ul>
<li>Cambiar las condiciones después de pagar.</li>
<li>Poner plazos imposibles (cancelar con una semana).</li>
<li>Pedirla por Bizum a un número personal sin justificante: da mala imagen y complica la caja.</li>
</ul>
'''
        + cierreFluix(
          'En Fluix decides en qué servicios o en qué días se pide señal. El cliente paga al reservar, se descuenta al cobrar y la comisión es del 2 % + 0,25 € por cobro, sin cuotas extra.',
          '/tu-web-reservas',
          'Ver las reservas con señal',
        ),
  ),

  ArticuloCampana(
    numero: 23, anio: 2026, mes: 12, dia: 17, hora: 22,
    titulo: 'Cenas de empresa: cómo vender grupos y cobrar por adelantado',
    slug: 'cenas-empresa-grupos-navidad',
    resumen: 'Los grupos llenan el comedor, pero también traen cambios de última hora y mesas a medias. Menú cerrado, mínimo de comensales, señal y una página para el evento.',
    keywords: ['cena de empresa', 'menú para grupos', 'reservas grupos restaurante', 'comida de navidad empresa'],
    etiquetas: ['Hostelería', 'Sectores'],
    imagen: '1414235077428-338989a2e8c0',
    html: r'''<p><strong>Una cena de empresa de 30 personas puede ser la mejor noche de la semana o un quebradero de cabeza.</strong> La diferencia está en lo que dejas claro antes.</p>
<h2>1. Menú cerrado, con dos o tres opciones</h2>
<p>Ofrece uno o dos menús cerrados con precio por persona, y como mucho dos opciones de principal. Pide que te digan la elección de cada comensal unos días antes: la cocina lo agradecerá.</p>
<h2>2. Mínimo de comensales y fecha límite</h2>
<p>Pon un mínimo para el reservado o para el menú de grupo, y una fecha a partir de la cual el número de comensales no puede bajar (por ejemplo, 72 horas antes). Lo que se cancele después se cobra.</p>
<h2>3. Señal al reservar</h2>
<p>Una parte por adelantado (el 20-30 % es habitual) asegura que la empresa va en serio. Si la paga la empresa, haz factura completa a su nombre: te la van a pedir.</p>
<h2>4. Una persona de contacto</h2>
<p>Que haya un único interlocutor del grupo, con teléfono. Todos los cambios pasan por él. Evita los diez mensajes de diez personas distintas.</p>
<h2>5. Bebida y extras, por escrito</h2>
<p>Qué entra en el precio (vino, agua, café, una copa) y qué se cobra aparte. Es lo que más discusiones genera al final de la noche.</p>
<h2>6. Una página para tus menús de grupo</h2>
<p>Muchas empresas eligen restaurante comparando menús en internet. Una página con el menú, el precio, la capacidad y un botón de reservar convierte más que un «llámanos y te informamos».</p>
'''
        + cierreFluix(
          'Con Fluix publicas tus menús de grupo y tus eventos en la web, con reserva y señal, y haces la factura a la empresa desde el TPV al terminar la cena.',
          '/tu-web-agenda',
          'Ver la agenda de eventos',
        ),
  ),

  ArticuloCampana(
    numero: 24, anio: 2026, mes: 12, dia: 18, hora: 9,
    titulo: 'Cierre del año: 10 cosas que revisar antes del 31 de diciembre',
    slug: 'cierre-del-ano-revisar-negocio',
    resumen: 'Una lista para autónomos y pequeñas empresas: facturas pendientes, caja, inventario, gastos deducibles y los papeles que te pedirá la gestoría en enero.',
    keywords: ['cierre del año autónomo', 'cierre contable', 'qué revisar fin de año negocio', 'gastos deducibles autónomo'],
    etiquetas: ['Dinero y gestión'],
    html: r'''<p><strong>Lo que no revises antes del 31 de diciembre lo vas a revisar con prisas en enero, con los plazos de Hacienda encima.</strong> Una tarde basta para esta lista.</p>
<h2>Las 10 cosas</h2>
<ol>
<li><strong>Facturas emitidas</strong>: que estén todas, numeradas sin saltos, y que no falte ninguna de las ventas a empresas.</li>
<li><strong>Facturas por cobrar</strong>: reclama las vencidas antes de que acabe el año. Las que den por perdidas, coméntalas con la gestoría.</li>
<li><strong>Facturas recibidas</strong>: que tengas todas las de tus gastos, a tu nombre y con tu NIF. Un ticket sin datos no siempre sirve para deducir.</li>
<li><strong>Caja</strong>: que el efectivo cuadre con lo registrado.</li>
<li><strong>Banco</strong>: que cada movimiento tenga su factura o su explicación.</li>
<li><strong>Inventario</strong>: cuenta lo que tienes en el almacén a 31 de diciembre. Te lo pedirán.</li>
<li><strong>Compras de equipos</strong> (ordenador, cafetera, mobiliario): guarda la factura. Se amortizan en varios años.</li>
<li><strong>Gastos del último trimestre</strong>: si vas a hacer una compra necesaria, valora con la gestoría si te conviene hacerla antes o después del 31.</li>
<li><strong>Nóminas y seguros sociales</strong>: que estén todos pagados y el registro de jornada al día.</li>
<li><strong>Contratos y suscripciones</strong>: revisa qué se renueva en enero y si lo sigues necesitando.</li>
</ol>
<h2>Qué llevar a la gestoría</h2>
<p>Libro de facturas emitidas y recibidas, extractos bancarios, inventario, nóminas y cualquier subvención o préstamo del año. Cuanto antes, mejor: en enero todas las gestorías van a tope.</p>
'''
        + cierreFluix(
          'Fluix guarda tus facturas emitidas y recibidas, la caja y las nóminas en un solo sitio, y sacas los informes del año para la gestoría con un botón.',
          '/unete-guadalajara#planes',
          'Ver los planes de Fluix',
        ),
  ),

  ArticuloCampana(
    numero: 25, anio: 2026, mes: 12, dia: 18, hora: 16, minuto: 30,
    titulo: 'Clínica veterinaria: recordatorios de vacunas que se envían solos',
    slug: 'veterinaria-recordatorios-vacunas',
    resumen: 'La mayoría de las vacunas y revisiones que se pierden no es por dejadez, es por olvido. Cómo organizar recordatorios por mascota y recuperar citas.',
    keywords: ['recordatorio vacunas mascota', 'clínica veterinaria citas', 'software veterinaria', 'fidelizar clientes veterinaria'],
    etiquetas: ['Veterinaria', 'Sectores'],
    html: r'''<p><strong>En una clínica veterinaria, buena parte del trabajo del año viene de citas que se repiten: vacunas, desparasitaciones, revisiones.</strong> Y la mayoría de las que se pierden no se pierden por dejadez: el dueño simplemente no se acuerda de que tocaba.</p>
<h2>Qué conviene recordar</h2>
<ul>
<li><strong>Vacunas anuales</strong> y sus refuerzos.</li>
<li><strong>Desparasitaciones</strong>, que se repiten cada pocos meses.</li>
<li><strong>Revisiones</strong> de animales mayores o con tratamientos crónicos.</li>
<li><strong>Seguimientos</strong> después de una cirugía.</li>
</ul>
<h2>Cómo organizarlo</h2>
<ol>
<li><strong>Una ficha por mascota</strong>, no solo por dueño. Una familia con dos perros y un gato tiene tres calendarios distintos.</li>
<li><strong>Al terminar cada cita, deja programada la siguiente</strong>, aunque sea dentro de un año. Es el momento en que el cliente está delante y dice que sí.</li>
<li><strong>Un aviso unos días antes</strong>, con el nombre de la mascota y un enlace para elegir hora.</li>
<li><strong>Un segundo aviso</strong> si no ha reservado, una o dos semanas después.</li>
</ol>
<h2>Lo que se gana</h2>
<p>Con un ejemplo <strong>ilustrativo</strong>: una clínica con 800 mascotas activas que recupera un 10 % de vacunas que se habrían perdido son 80 citas más al año, cada una con su consulta, su vacuna y, muchas veces, alguna compra en el mostrador.</p>
<h2>El tono</h2>
<p>Cercano y con el nombre de la mascota: «Hola, Laura: a Toby le toca la vacuna anual este mes». Funciona mejor que un aviso genérico.</p>
'''
        + cierreFluix(
          'En Fluix tus clientes reservan la siguiente cita desde la web o la app y reciben el recordatorio antes de cada visita, sin que tengas que llamar uno por uno.',
          '/tu-web-reservas',
          'Ver las reservas online',
        ),
  ),

  ArticuloCampana(
    numero: 26, anio: 2026, mes: 12, dia: 18, hora: 22,
    titulo: 'El correo falso de Hacienda y 5 hábitos de seguridad para tu negocio',
    slug: 'correo-falso-hacienda-seguridad',
    resumen: 'En diciembre y enero se disparan los correos y SMS que se hacen pasar por Hacienda o por tu banco. Cómo reconocerlos y cinco hábitos que protegen tu negocio.',
    keywords: ['correo falso hacienda', 'phishing hacienda', 'sms falso agencia tributaria', 'seguridad negocio'],
    etiquetas: ['Dinero y gestión', 'Seguridad'],
    html: r'''<p><strong>«Tiene un reembolso pendiente», «Su declaración tiene errores», «Su cuenta será bloqueada».</strong> Son los mensajes falsos más habituales en estas fechas. Buscan que pinches en un enlace y metas tus datos o los de tu tarjeta.</p>
<h2>Cómo reconocer un aviso falso</h2>
<ul>
<li><strong>La Agencia Tributaria no pide datos de tu tarjeta</strong> por correo ni por SMS para devolverte dinero.</li>
<li><strong>El remitente o el enlace no son de la AEAT.</strong> Las direcciones oficiales terminan en agenciatributaria.gob.es o agenciatributaria.es. Fíjate bien: los falsos se parecen mucho.</li>
<li><strong>Prisa y amenaza</strong>: «hoy», «inmediatamente», «multa».</li>
<li><strong>Archivos adjuntos</strong> inesperados, sobre todo comprimidos.</li>
</ul>
<p>Ante la duda, no pinches: entra tú en la sede electrónica escribiendo la dirección o llama al teléfono oficial.</p>
<h2>5 hábitos que protegen tu negocio</h2>
<ol>
<li><strong>Una contraseña distinta para cada cosa importante</strong>: banco, correo, programa de facturas. Un gestor de contraseñas ayuda.</li>
<li><strong>Doble factor de verificación</strong> en el correo, el banco y tus programas: aunque roben la contraseña, no pueden entrar.</li>
<li><strong>Cada persona con su usuario</strong>. Nada de un usuario compartido para todo el equipo: si alguien se va, le quitas el acceso y listo.</li>
<li><strong>Copias de seguridad</strong> automáticas de tus datos, fuera del ordenador de la tienda.</li>
<li><strong>Actualiza</strong> el móvil y el ordenador. Muchas actualizaciones cierran agujeros de seguridad.</li>
</ol>
<h2>Si ya has pinchado</h2>
<p>Cambia la contraseña de inmediato, llama a tu banco si diste datos de tarjeta y avisa a tu gestoría. Puedes informar del intento a INCIBE en el 017, su línea gratuita de ayuda en ciberseguridad.</p>
'''
        + cierreFluix(
          'En Fluix cada persona de tu equipo entra con su propio usuario y solo ve lo que le toca, puedes activar la verificación en dos pasos y tus datos se guardan en la nube con copia automática.',
          '/unete-guadalajara#planes',
          'Ver los planes de Fluix',
        ),
  ),

  ArticuloCampana(
    numero: 27, anio: 2026, mes: 12, dia: 19, hora: 11,
    titulo: 'Por qué los negocios de barrio sostienen el empleo de tu ciudad',
    slug: 'negocios-de-barrio-empleo-ciudad',
    resumen: 'El bar de la esquina, la peluquería y la ferretería dan trabajo a tus vecinos, pagan impuestos aquí y mantienen las calles vivas. Lo que perdemos cuando cierran.',
    keywords: ['comercio local empleo', 'pequeño comercio', 'negocios de barrio', 'economía local guadalajara'],
    etiquetas: ['Barrio y comunidad'],
    imagen: '1504674900247-0877df9cc836',
    html: r'''<p><strong>Las pymes y los autónomos dan trabajo a la mayoría de las personas que trabajan en el sector privado en España.</strong> No son las grandes empresas las que sostienen el empleo de una ciudad como Guadalajara: es el bar, la peluquería, la tienda, el taller.</p>
<h2>Empleo que está cerca</h2>
<p>Un negocio de barrio contrata a gente de la zona. Es muchas veces el primer trabajo de un chaval, la vuelta al trabajo de alguien después de unos años en casa o el empleo que permite no coger el coche cada día.</p>
<h2>Dinero que se queda</h2>
<p>El negocio local compra al proveedor de la zona, contrata a la gestoría de la calle de al lado y llama al electricista del barrio. Cada uno de ellos, a su vez, gasta aquí. Así funciona la economía de una ciudad.</p>
<h2>Calles con vida</h2>
<p>Una calle con persianas bajadas es una calle por la que da miedo pasar de noche. Los negocios abiertos dan luz, gente, seguridad y ganas de pasear. Y cuando cierran, es muy difícil que vuelvan.</p>
<h2>Lo que puedes hacer tú</h2>
<ul>
<li>Comprar o reservar directamente con ellos, no a través de plataformas que les cobran comisión.</li>
<li>Dejar una reseña cuando te traten bien: es gratis y les ayuda muchísimo.</li>
<li>Recomendarlos. El boca a boca sigue siendo su mejor publicidad.</li>
</ul>
<h2>Y si tienes un negocio</h2>
<p>No estás solo. Hay muchos negocios en tu misma ciudad con los mismos problemas: papeleo, plataformas que se llevan comisión, poco tiempo. Juntos se negocia mejor y se aprende más.</p>
'''
        + cierreFluix(
          'Fluix es una herramienta hecha en Guadalajara para que los negocios de aquí tengan lo mismo que las grandes cadenas, sin comisiones que se vayan fuera. Los primeros 1.000 negocios tienen un 30 % de descuento para siempre.',
          '/unete-guadalajara',
          'Conoce Únete a Guadalajara',
        ),
  ),

  ArticuloCampana(
    numero: 28, anio: 2026, mes: 12, dia: 20, hora: 11,
    titulo: 'Tu ciudad en la app de Fluix: se abre con 15 negocios',
    slug: 'tu-ciudad-app-fluix-15-negocios',
    resumen: 'Si tu negocio no está en Guadalajara también puedes usar Fluix desde el primer día. Cómo funciona tu ficha en la app y cuándo se abre la sección de tu ciudad.',
    keywords: ['app negocios locales', 'fluix ciudad', 'app reservas negocio', 'directorio negocios locales'],
    etiquetas: ['Barrio y comunidad'],
    html: r'''<p><strong>Fluix nace en Guadalajara, pero no hace falta estar aquí para usarlo.</strong> Cualquier negocio de España puede darse de alta y tener su ficha en la app de clientes desde el primer día. Lo que cambia es cómo te encuentran.</p>
<h2>Desde el primer día: tu ficha</h2>
<p>Tu negocio tiene su ficha en la app de clientes de Fluix, con tus servicios, tu horario, tus reseñas y el botón de reservar. Tus clientes llegan a ella con tu enlace o tu código QR: en el mostrador, en tu Instagram, en tu ficha de Google o en el ticket.</p>
<p>Es decir: al principio, la app es la forma más cómoda de que <strong>tus clientes</strong> reserven contigo, te pidan o acumulen sellos.</p>
<h2>Con 15 negocios: la sección de tu ciudad</h2>
<p>Cuando en tu ciudad se unen 15 negocios, abrimos su sección completa en la app. A partir de ahí, los vecinos que abren la app ven los negocios de su ciudad, y te descubren personas que todavía no te conocen.</p>
<h2>Por qué 15</h2>
<p>Una sección con dos negocios no le sirve a nadie: el vecino abre la app, ve poco y no vuelve. Con 15 ya hay variedad (dónde comer, dónde cortarse el pelo, dónde comprar) y merece la pena volver.</p>
<h2>Cómo acelerarlo</h2>
<p>Habla con los negocios de tu calle con los que te llevas bien: la peluquería de al lado, el bar de enfrente, la tienda de la esquina. Cuantos antes seáis 15, antes os descubrirán los vecinos a todos.</p>
'''
        + cierreFluix(
          'Date de alta, comparte tu enlace con tus clientes y trae a los negocios de tu calle: cuantos antes seáis 15, antes se abre tu ciudad.',
          '/unete-guadalajara#reserva',
          'Pedir la prueba de 10 días',
        ),
  ),
];
