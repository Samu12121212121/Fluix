import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:logger/logger.dart';
import 'contenido_web_service.dart';

final _log = Logger();

/// Rellena el módulo Web de una empresa con datos de ejemplo para enseñar
/// en directo las páginas conectadas (catálogo, carta, menú semanal, agenda,
/// galería, secciones, reseñas y blog).
///
/// Todos los documentos llevan id `demo_*` y el campo `demo: true`, así que
/// [limpiarTodo] borra solo lo de ejemplo y nunca el contenido real.
/// Las imágenes son enlaces de Unsplash (licencia libre).
class DatosDemoWebService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  static const colecciones = [
    'catalogo_web', 'carta_web', 'menu_semanal', 'eventos',
    'galeria_web', 'valoraciones', 'blog',
  ];
  static const seccionDemo = 'servicios';

  static String _img(String id, [int w = 900]) =>
      'https://images.unsplash.com/photo-$id?w=$w&q=80&auto=format&fit=crop';

  CollectionReference<Map<String, dynamic>> _col(String empresaId, String c) =>
      _db.collection('empresas').doc(empresaId).collection(c);

  Future<void> generarTodo(String empresaId) async {
    _log.i('Generando datos demo del módulo web en $empresaId');
    final batch = _db.batch();
    void put(String col, String id, Map<String, dynamic> data) =>
        batch.set(_col(empresaId, col).doc(id), {...data, 'demo': true});

    _catalogo(put);
    _carta(put);
    _menu(put);
    _eventos(put);
    _galeria(put);
    _resenas(put);
    _blog(put);
    batch.set(_col(empresaId, 'contenido_web').doc(seccionDemo), _seccion(), SetOptions(merge: true));
    await batch.commit();
    try {
      await ContenidoWebService().publicarCacheWeb(empresaId);
    } catch (e) {
      _log.w('No se pudo publicar la caché web: $e');
    }
    _log.i('Datos demo del módulo web generados');
  }

  Future<void> limpiarTodo(String empresaId) async {
    for (final c in colecciones) {
      final snap = await _col(empresaId, c).where('demo', isEqualTo: true).get();
      final batch = _db.batch();
      for (final d in snap.docs) {
        batch.delete(d.reference);
      }
      await batch.commit();
    }
    final sec = await _col(empresaId, 'contenido_web').doc(seccionDemo).get();
    if (sec.data()?['demo'] == true) await sec.reference.delete();
    try {
      await ContenidoWebService().publicarCacheWeb(empresaId);
    } catch (_) {}
  }

  // ── Catálogo: tienda de productos de la zona ───────────────────────────────
  void _catalogo(void Function(String, String, Map<String, dynamic>) put) {
    final items = [
      ['Aceite de oliva virgen extra 1 L', 'Despensa', '12,90 €', 'Novedad', '1474979266404-7eaacbcd87c5',
        'Primera presión en frío, de olivares de la Alcarria. Suave, afrutado y con un final ligeramente picante.'],
      ['Miel de la Alcarria 500 g', 'Despensa', '8,50 €', 'Denominación de origen', '1587049352846-4a222e784d38',
        'Miel cruda de romero y espliego, de apicultores de la zona. Sin pasteurizar.'],
      ['Pan de masa madre', 'Panadería', '3,90 €', '', '1509440159596-0249088772ff',
        'Fermentación lenta de 24 horas y harina ecológica. Se hornea cada mañana.'],
      ['Vino tinto crianza', 'Bodega', '14,50 €', 'Más vendido', '1510812431401-41d2bd2722f3',
        'Tempranillo con 12 meses en barrica. Ideal para carnes asadas y quesos curados.'],
      ['Café de especialidad 250 g', 'Despensa', '9,90 €', '', '1495474472287-4d71bcdd2085',
        'Tueste medio, notas de chocolate y frutos secos. En grano o molido.'],
      ['Caja regalo gourmet', 'Regalos', '39,00 €', 'Edición limitada', '1606787366850-de6330128bfc',
        'Aceite, miel, vino y café en una caja de madera. Perfecta para regalar.'],
    ];
    for (var i = 0; i < items.length; i++) {
      final it = items[i];
      final img = _img(it[4], 800);
      put('catalogo_web', 'demo_cat_${i + 1}', {
        'nombre': it[0], 'titulo': it[0], 'slug': 'demo-producto-${i + 1}',
        'categoria': it[1], 'genero': it[1], 'precio': it[2], 'tag': it[3],
        'imagen_url': img, 'imagen': img, 'descripcion': it[5],
        'stripe_link': '', 'activo': true, 'orden': i,
        'fecha_creacion': FieldValue.serverTimestamp(),
      });
    }
  }

  // ── Carta del restaurante ──────────────────────────────────────────────────
  void _carta(void Function(String, String, Map<String, dynamic>) put) {
    final platos = [
      ['Entrantes', 'Croquetas caseras de jamón', 'Seis unidades, con bechamel de leche fresca.', 9.5, '1541529086526-db283c563270', ['gluten', 'leche', 'huevos']],
      ['Entrantes', 'Ensalada de tomate de temporada', 'Tomate, cebolleta, aceite de la Alcarria y sal en escamas.', 8.0, '1540189549336-e6e99c3679fe', <String>[]],
      ['Entrantes', 'Tabla de quesos manchegos', 'Curado, semicurado y en aceite, con membrillo.', 14.0, '', ['leche']],
      ['Principales', 'Cordero asado', 'Al horno de leña, con patatas panaderas.', 22.0, '1544025162-d76694265947', <String>[]],
      ['Principales', 'Bacalao confitado', 'Sobre pisto manchego y alioli suave.', 19.5, '1519708227418-c8fd9a32b7a2', ['pescado', 'huevos']],
      ['Principales', 'Risotto de setas', 'Con setas de temporada y parmesano.', 16.0, '1476124369491-e7addf5db371', ['leche']],
      ['Postres', 'Tarta de queso al horno', 'Cremosa por dentro, con frutos rojos.', 6.5, '1533134242443-d4fd215305ad', ['leche', 'huevos', 'gluten']],
      ['Postres', 'Bizcocho borracho', 'El dulce típico de Guadalajara.', 5.5, '', ['gluten', 'huevos']],
    ];
    for (var i = 0; i < platos.length; i++) {
      final p = platos[i];
      final img = (p[4] as String).isEmpty ? '' : _img(p[4] as String, 600);
      put('carta_web', 'demo_carta_${i + 1}', {
        'categoria': p[0], 'nombre': p[1], 'descripcion': p[2], 'precio': p[3],
        'imagen_url': img, 'alergenos': p[5], 'disponible': true, 'orden': i,
      });
    }
  }

  // ── Menú del día, de lunes a viernes ───────────────────────────────────────
  void _menu(void Function(String, String, Map<String, dynamic>) put) {
    final dias = [
      ['lunes', ['Lentejas estofadas', 'Ensalada mixta'], ['Pollo al ajillo', 'Merluza a la plancha'], ['Flan casero', 'Fruta']],
      ['martes', ['Gazpacho', 'Macarrones con tomate'], ['Albóndigas en salsa', 'Tortilla de patatas'], ['Arroz con leche', 'Fruta']],
      ['miércoles', ['Crema de calabaza', 'Ensaladilla rusa'], ['Lomo a la plancha', 'Bacalao con tomate'], ['Natillas', 'Fruta']],
      ['jueves', ['Judías verdes con jamón', 'Sopa castellana'], ['Cordero guisado', 'Calamares a la romana'], ['Bizcocho borracho', 'Fruta']],
      ['viernes', ['Paella', 'Salmorejo'], ['Secreto ibérico', 'Dorada al horno'], ['Tarta de queso', 'Fruta']],
    ];
    for (var i = 0; i < dias.length; i++) {
      final d = dias[i];
      put('menu_semanal', 'demo_menu_${i + 1}', {
        'dia': d[0], 'primeros': d[1], 'segundos': d[2], 'postres': d[3],
        'bebida': 'Agua, vino de la casa o refresco', 'precio': 13.5,
        'nota': 'Pan incluido. También para llevar.', 'activo': true, 'orden': i,
        'ultima_actualizacion': FieldValue.serverTimestamp(),
      });
    }
  }

  // ── Agenda de eventos (fechas a partir de hoy) ─────────────────────────────
  void _eventos(void Function(String, String, Map<String, dynamic>) put) {
    final hoy = DateTime.now();
    final evs = [
      [10, '20:00', 'Cata de vinos de la Alcarria', 'Taller', 'Cinco vinos de la zona con un enólogo', 'Comentamos cinco vinos de bodegas cercanas y los maridamos con quesos y embutidos. Plazas limitadas.', '25 €', '1510812431401-41d2bd2722f3'],
      [17, '11:00', 'Mercado de productores', 'Feria', 'Productores de la comarca en la plaza', 'Aceite, miel, quesos, pan y verdura de temporada, directamente de quien lo produce. Entrada libre.', '', '1488459716781-31db52582fe9'],
      [24, '18:30', 'Taller de cocina para niños', 'Taller', 'Galletas y bizcochos con nuestro pastelero', 'Para niños de 6 a 12 años. Se llevan a casa lo que preparan. Incluye merienda.', '12 €', '1556910103-1c02745aae4d'],
      [38, '21:00', 'Concierto acústico en la terraza', 'Presentación', 'Música en directo y cena de picoteo', 'Un dúo de guitarra y voz versiona clásicos del pop español. Reserva tu mesa.', '', '1514525253161-7a46d19cd819'],
    ];
    for (var i = 0; i < evs.length; i++) {
      final e = evs[i];
      final dias = e[0] as int;
      final hm = (e[1] as String).split(':');
      final fecha = DateTime(hoy.year, hoy.month, hoy.day + dias, int.parse(hm[0]), int.parse(hm[1]));
      final img = _img(e[7] as String, 900);
      put('eventos', 'demo_evento_${i + 1}', {
        'titulo': e[2], 'tipo': e[3], 'subtitulo': e[4], 'descripcion': e[5],
        'fecha': Timestamp.fromDate(fecha), 'hora': e[1], 'lugar': 'Casa Alcarria',
        'ciudad': 'Guadalajara', if ((e[6] as String).isNotEmpty) 'precio': e[6],
        'imagen_url': img, 'imagen': img, 'activo': true, 'eliminado': false,
        'fecha_creacion': FieldValue.serverTimestamp(),
      });
    }
  }

  // ── Galería ────────────────────────────────────────────────────────────────
  void _galeria(void Function(String, String, Map<String, dynamic>) put) {
    final fotos = [
      ['1517248135467-4c7edcad34c4', 'Comedor'], ['1414235077428-338989a2e8c0', 'Mesa preparada'],
      ['1504674900247-0877df9cc836', 'Plato del día'], ['1555939594-58d7cb561ad1', 'Parrilla'],
      ['1546069901-ba9599a7e63c', 'Ensalada de temporada'], ['1559339352-11d035aa65de', 'Terraza'],
    ];
    final ahora = DateTime.now();
    for (var i = 0; i < fotos.length; i++) {
      put('galeria_web', 'demo_foto_${i + 1}', {
        'url': _img(fotos[i][0], 900), 'nombre': fotos[i][1],
        'subida': Timestamp.fromDate(ahora.subtract(Duration(minutes: i))),
      });
    }
  }

  // ── Reseñas de ejemplo (marcadas como tales) ───────────────────────────────
  void _resenas(void Function(String, String, Map<String, dynamic>) put) {
    final r = [
      ['Laura (ejemplo)', 5, 'Reservé desde la web en un minuto y me llegó el recordatorio el día antes. El cordero, espectacular.'],
      ['Javier (ejemplo)', 5, 'El menú del día siempre está actualizado en la web. Comida casera y trato de diez.'],
      ['Marta (ejemplo)', 4, 'Compramos la caja regalo por la web y llegó perfecta. Repetiremos.'],
      ['Andrés (ejemplo)', 5, 'La cata de vinos fue un acierto. Se nota que conocen el producto.'],
    ];
    final ahora = DateTime.now();
    for (var i = 0; i < r.length; i++) {
      final f = Timestamp.fromDate(ahora.subtract(Duration(days: 2 + i * 5)));
      put('valoraciones', 'demo_resena_${i + 1}', {
        'cliente_nombre': r[i][0], 'cliente': r[i][0], 'estrellas': r[i][1], 'calificacion': r[i][1],
        'comentario': r[i][2], 'fecha_creacion': f, 'fecha': f, 'origen': 'demo', 'respondida': false,
      });
    }
  }

  // ── Sección de ejemplo para data-fluix-seccion="servicios" ─────────────────
  Map<String, dynamic> _seccion() => {
    'nombre': 'Servicios', 'descripcion': 'Sección de ejemplo para la web',
    'activa': true, 'tipo': 'generico', 'pagina': 'inicio', 'demo': true,
    'fecha_creacion': DateTime.now().toIso8601String(),
    'contenido': {
      'titulo': 'Servicios', 'texto': '',
      'items': [
        {'id': 'demo_s1', 'titulo': 'Comidas de empresa', 'descripcion': 'Menús cerrados para grupos de 10 a 60 personas.', 'precio': 'Desde 28 €', 'imagen_url': _img('1414235077428-338989a2e8c0', 600), 'disponible': true},
        {'id': 'demo_s2', 'titulo': 'Comida para llevar', 'descripcion': 'Pide por teléfono o en la web y recoge en 20 minutos.', 'precio': '', 'imagen_url': _img('1504674900247-0877df9cc836', 600), 'disponible': true},
        {'id': 'demo_s3', 'titulo': 'Celebraciones', 'descripcion': 'Cumpleaños, comuniones y bautizos en nuestro salón privado.', 'precio': 'Consultar', 'imagen_url': _img('1517248135467-4c7edcad34c4', 600), 'disponible': true},
      ],
    },
  };

  // ── Blog: artículos útiles para negocios (se pueden conservar) ─────────────
  void _blog(void Function(String, String, Map<String, dynamic>) put) {
    final posts = _postsBlog();
    final ahora = DateTime.now();
    for (var i = 0; i < posts.length; i++) {
      final p = posts[i];
      put('blog', 'demo_post_${i + 1}', {
        'titulo': p['titulo'], 'slug': p['slug'], 'resumen': p['resumen'],
        'contenido': _markdown(p['contenido']!), 'contenido_html': p['contenido'], 'imagen_url': _img(p['img']!, 1200), 'imagenes': <String>[],
        'estado': 'publicado', 'publicada': true,
        'fecha_publicacion': ahora.subtract(Duration(days: i * 4)).toIso8601String(),
        'etiquetas': <String>[], 'autor': 'Equipo Fluix', 'categoria_id': '',
        'seo': {'meta_title': p['titulo'], 'meta_description': p['resumen'], 'keywords': <String>[]},
        'eliminado': false, 'destacado': i == 0, 'visitas': 0, 'tipo': p['tipo'],
      });
    }
  }

  /// Versión en texto (markdown sencillo) del HTML, para el editor de la app.
  static String _markdown(String html) => html
      .replaceAll(RegExp(r'<h2>'), '\n\n## ')
      .replaceAll(RegExp(r'</h2>'), '\n\n')
      .replaceAll(RegExp(r'<li>'), '\n- ')
      .replaceAll(RegExp(r'</?strong>'), '**')
      .replaceAll(RegExp(r'</p>\s*<p>'), '\n\n')
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .trim();

  static List<Map<String, String>> _postsBlog() => [
    {
      'slug': 'verifactu-aplazamiento-2028', 'tipo': 'noticia', 'img': '1554224155-6726b3ff858f',
      'titulo': 'VeriFactu se aplaza a octubre de 2028: qué cambia y qué no',
      'resumen': 'Hacienda ha anunciado que retrasa VeriFactu a octubre de 2028, pero hasta que salga en el BOE siguen las fechas de 2027.',
      'contenido': '<p>VeriFactu es el sistema de la Agencia Tributaria para que las facturas que emite un programa no se puedan modificar sin dejar rastro. Cada factura lleva una huella encadenada con la anterior y un código QR que el cliente puede comprobar.</p>'
          '<h2>Lo que ha anunciado Hacienda</h2><p>El 5 de octubre de 2026 el Ministerio de Hacienda anunció que retrasará VeriFactu hasta <strong>octubre de 2028</strong>, para que coincida con la factura electrónica obligatoria entre empresas.</p>'
          '<h2>Lo que dice hoy el BOE</h2><ul><li><strong>Sociedades</strong> (impuesto de sociedades): desde el <strong>1 de enero de 2027</strong>.</li><li><strong>Autónomos</strong> y resto de contribuyentes: desde el <strong>1 de julio de 2027</strong>.</li></ul><p>Hasta que el aplazamiento se publique en el BOE, estas son las fechas que cuentan.</p>'
          '<h2>Qué tienes que hacer</h2><p>Usar un programa de facturación o un TPV que cumpla el reglamento. Con el aplazamiento hay más margen, pero no conviene dejarlo para el último mes.</p>'
          '<p>Con Fluix, el TPV y la facturación ya generan las facturas con huella, QR y envío a la Agencia Tributaria.</p>',
    },
    {
      'slug': 'registro-de-jornada-obligatorio', 'tipo': 'articulo', 'img': '1501139083538-0139583c060f',
      'titulo': 'Registro de jornada: lo que ya es obligatorio',
      'resumen': 'Desde 2019 todas las empresas deben registrar cada día la hora de entrada y salida de su plantilla.',
      'contenido': '<p>El artículo 34.9 del Estatuto de los Trabajadores obliga desde 2019 a registrar cada día el inicio y el final de la jornada de cada trabajador, y a guardar esos registros durante cuatro años.</p>'
          '<h2>¿Tiene que ser digital?</h2><p>Hoy la ley no exige un formato concreto. El Gobierno prepara un real decreto para que el registro sea digital, pero todavía no está aprobado.</p>'
          '<h2>Por qué conviene hacerlo ya en el móvil</h2><p>Un registro en papel se pierde, se rellena a final de mes y no sirve de mucho en una inspección. Fichando desde el móvil queda guardado al momento, con hora exacta, y lo tienes listo si te lo piden.</p>',
    },
    {
      'slug': 'reservas-sin-comisiones', 'tipo': 'articulo', 'img': '1559339352-11d035aa65de',
      'titulo': 'Reservas online sin pagar comisión por cada cliente',
      'resumen': 'Algunas plataformas cobran un porcentaje por cada cliente nuevo. Tener tu propio sistema de reservas cambia las cuentas.',
      'contenido': '<p>Las grandes plataformas de reservas cobran una cuota y, además, un porcentaje de la primera visita de cada cliente nuevo que llega por su escaparate.</p>'
          '<h2>Haz las cuentas</h2><p>Si cada mes te llegan ocho clientes nuevos con un ticket de 30 € y pagas un 30 % de comisión, son 72 € al mes, más de 860 € al año, solo en comisiones.</p>'
          '<h2>La alternativa</h2><p>Con un sistema de reservas propio, en tu web y en tu ficha de la app, el cliente reserva contigo directamente. Mandas recordatorios, evitas plantones con una señal y el cliente es tuyo.</p>',
    },
    {
      'slug': 'web-conectada-a-tu-negocio', 'tipo': 'noticia', 'img': '1460925895917-afdab827c52f',
      'titulo': 'Tu web, al día sin tocar código',
      'resumen': 'Cambias la carta, el menú del día o un producto en el móvil y la web se actualiza al momento.',
      'contenido': '<p>Una web que no se actualiza da mala imagen: precios antiguos, platos que ya no tienes, eventos que ya pasaron.</p>'
          '<h2>Cómo funciona</h2><p>Tu web lee el contenido directamente de Fluix. Cuando cambias algo en la app (la carta, el menú semanal, un producto del catálogo o un artículo del blog), la web lo muestra al momento, sin llamar a nadie.</p>'
          '<p>Y con el blog, cada artículo que publicas ayuda a que Google encuentre tu negocio.</p>',
    },
  ];
}
