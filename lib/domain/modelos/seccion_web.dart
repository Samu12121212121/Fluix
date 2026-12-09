import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

// ── Tipos de sección disponibles ─────────────────────────────────────────────
enum TipoSeccion {
  texto,    // Título + texto libre + imagen opcional
  carta,    // Lista de platos/productos con nombre, descripción y precio
  galeria,  // Colección de imágenes
  ofertas,  // Ofertas con precio original y precio rebajado
  horarios, // Días/horas de apertura
  generico, // Sistema data-fluix — items con campos libres
  eventos,  // Próximos eventos del negocio
}

extension TipoSeccionExt on TipoSeccion {
  String get nombre {
    switch (this) {
      case TipoSeccion.texto:    return 'Texto / Anuncio';
      case TipoSeccion.carta:    return 'Carta / Menú';
      case TipoSeccion.galeria:  return 'Galería de fotos';
      case TipoSeccion.ofertas:  return 'Ofertas';
      case TipoSeccion.horarios: return 'Horarios';
      case TipoSeccion.generico: return 'Sección genérica';
      case TipoSeccion.eventos:  return 'Eventos';
    }
  }

  String get id {
    switch (this) {
      case TipoSeccion.texto:    return 'texto';
      case TipoSeccion.carta:    return 'carta';
      case TipoSeccion.galeria:  return 'galeria';
      case TipoSeccion.ofertas:  return 'ofertas';
      case TipoSeccion.horarios: return 'horarios';
      case TipoSeccion.generico: return 'generico';
      case TipoSeccion.eventos:  return 'eventos';
    }
  }

  IconData get icono {
    switch (this) {
      case TipoSeccion.texto:    return Icons.article;
      case TipoSeccion.carta:    return Icons.restaurant_menu;
      case TipoSeccion.galeria:  return Icons.photo_library;
      case TipoSeccion.ofertas:  return Icons.local_offer;
      case TipoSeccion.horarios: return Icons.schedule;
      case TipoSeccion.generico: return Icons.edit_note;
      case TipoSeccion.eventos:  return Icons.event_note_rounded;
    }
  }

  Color get color {
    switch (this) {
      case TipoSeccion.texto:    return const Color(0xFF1976D2);
      case TipoSeccion.carta:    return const Color(0xFFE65100);
      case TipoSeccion.galeria:  return const Color(0xFF7B1FA2);
      case TipoSeccion.ofertas:  return const Color(0xFF2E7D32);
      case TipoSeccion.horarios: return const Color(0xFF00796B);
      case TipoSeccion.generico: return const Color(0xFF455A64);
      case TipoSeccion.eventos:  return const Color(0xFFD97706);
    }
  }

  // Atributo data-fluix-* que debe existir en el HTML de la web
  String get fluixAtributo {
    switch (this) {
      case TipoSeccion.texto:    return 'seccion';
      case TipoSeccion.carta:    return 'carta';
      case TipoSeccion.galeria:  return 'galeria';
      case TipoSeccion.ofertas:  return 'ofertas';
      case TipoSeccion.horarios: return 'horarios';
      case TipoSeccion.generico: return 'seccion';
      case TipoSeccion.eventos:  return 'agenda';
    }
  }

  static TipoSeccion fromId(String id) {
    switch (id) {
      case 'carta':    return TipoSeccion.carta;
      case 'galeria':  return TipoSeccion.galeria;
      case 'ofertas':  return TipoSeccion.ofertas;
      case 'horarios': return TipoSeccion.horarios;
      case 'generico': return TipoSeccion.generico;
      case 'eventos':  return TipoSeccion.eventos;
      default:         return TipoSeccion.texto;
    }
  }
}

// ── Modelo principal ─────────────────────────────────────────────────────────
class SeccionWeb {
  final String id;
  final String nombre;
  final String descripcion;
  final bool activa;
  final TipoSeccion tipo;
  final ContenidoSeccion contenido;
  final DateTime fechaCreacion;
  final DateTime? fechaActualizacion;
  final String pagina; // slug de la página WordPress, ej: 'inicio', 'sobre-nosotros'

  SeccionWeb({
    required this.id,
    required this.nombre,
    required this.descripcion,
    required this.activa,
    required this.tipo,
    required this.contenido,
    required this.fechaCreacion,
    this.fechaActualizacion,
    this.pagina = 'inicio',
  });

  factory SeccionWeb.fromMap(Map<String, dynamic> map) {
    final tipoStr = map['tipo'] as String? ?? 'texto';
    final tipo = TipoSeccionExt.fromId(tipoStr);
    final contenidoRaw = map['contenido'] as Map<String, dynamic>? ?? {};

    return SeccionWeb(
      id: map['id'] ?? '',
      nombre: map['nombre'] ?? '',
      descripcion: map['descripcion'] ?? '',
      activa: map['activa'] ?? true,
      tipo: tipo,
      contenido: ContenidoSeccion.fromMap(contenidoRaw, tipo),
      fechaCreacion: _parseDate(map['fecha_creacion']),
      fechaActualizacion: map['fecha_actualizacion'] != null
          ? _parseDate(map['fecha_actualizacion'])
          : null,
      pagina: map['pagina'] as String? ?? 'inicio',
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'nombre': nombre,
    'descripcion': descripcion,
    'activa': activa,
    'tipo': tipo.id,
    'contenido': contenido.toMap(),
    'fecha_creacion': fechaCreacion.toIso8601String(),
    if (fechaActualizacion != null)
      'fecha_actualizacion': fechaActualizacion!.toIso8601String(),
    'pagina': pagina,
  };

  SeccionWeb copyWith({
    String? nombre,
    String? descripcion,
    bool? activa,
    ContenidoSeccion? contenido,
    DateTime? fechaActualizacion,
    String? pagina,
  }) => SeccionWeb(
    id: id,
    nombre: nombre ?? this.nombre,
    descripcion: descripcion ?? this.descripcion,
    activa: activa ?? this.activa,
    tipo: tipo,
    contenido: contenido ?? this.contenido,
    fechaCreacion: fechaCreacion,
    fechaActualizacion: fechaActualizacion ?? this.fechaActualizacion,
    pagina: pagina ?? this.pagina,
  );

  static DateTime _parseDate(dynamic v) {
    if (v == null) return DateTime.now();
    if (v is Timestamp) return v.toDate();
    if (v is String) return DateTime.tryParse(v) ?? DateTime.now();
    return DateTime.now();
  }
}

// ── Contenido por tipo ────────────────────────────────────────────────────────
class ContenidoSeccion {
  // Tipo TEXTO
  final String titulo;
  final String texto;
  final String? imagenUrl;

  // Tipo CARTA / MENU — lista de platos
  final List<ItemCarta> itemsCarta;

  // Tipo GALERIA — lista de URLs
  final List<ItemGaleria> imagenesGaleria;

  // Tipo OFERTAS
  final List<ItemOferta> ofertas;

  // Tipo HORARIOS
  final List<ItemHorario> horarios;

  // Tipo GENERICO — lista de items con campos libres (data-fluix)
  final List<Map<String, dynamic>> items;

  const ContenidoSeccion({
    this.titulo = '',
    this.texto = '',
    this.imagenUrl,
    this.itemsCarta = const [],
    this.imagenesGaleria = const [],
    this.ofertas = const [],
    this.horarios = const [],
    this.items = const [],
  });

  factory ContenidoSeccion.fromMap(Map<String, dynamic> map, TipoSeccion tipo) {
    return ContenidoSeccion(
      titulo:   map['titulo'] as String? ?? '',
      texto:    map['texto'] as String? ?? '',
      imagenUrl: map['imagen_url'] as String?,
      itemsCarta: (map['items_carta'] as List<dynamic>? ?? [])
          .map((e) => ItemCarta.fromMap(e as Map<String, dynamic>))
          .toList(),
      imagenesGaleria: (map['imagenes_galeria'] as List<dynamic>? ?? [])
          .map((e) => ItemGaleria.fromMap(e as Map<String, dynamic>))
          .toList(),
      ofertas: (map['ofertas'] as List<dynamic>? ?? [])
          .map((e) => ItemOferta.fromMap(e as Map<String, dynamic>))
          .toList(),
      horarios: (map['horarios'] as List<dynamic>? ?? [])
          .map((e) => ItemHorario.fromMap(e as Map<String, dynamic>))
          .toList(),
      items: (map['items'] as List<dynamic>? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList(),
    );
  }

  Map<String, dynamic> toMap() => {
    'titulo': titulo,
    'texto': texto,
    if (imagenUrl != null) 'imagen_url': imagenUrl,
    'items_carta': itemsCarta.map((e) => e.toMap()).toList(),
    'imagenes_galeria': imagenesGaleria.map((e) => e.toMap()).toList(),
    'ofertas': ofertas.map((e) => e.toMap()).toList(),
    'horarios': horarios.map((e) => e.toMap()).toList(),
    'items': items,
  };

  ContenidoSeccion copyWith({
    String? titulo,
    String? texto,
    String? imagenUrl,
    List<ItemCarta>? itemsCarta,
    List<ItemGaleria>? imagenesGaleria,
    List<ItemOferta>? ofertas,
    List<ItemHorario>? horarios,
    List<Map<String, dynamic>>? items,
  }) => ContenidoSeccion(
    titulo: titulo ?? this.titulo,
    texto: texto ?? this.texto,
    imagenUrl: imagenUrl ?? this.imagenUrl,
    itemsCarta: itemsCarta ?? this.itemsCarta,
    imagenesGaleria: imagenesGaleria ?? this.imagenesGaleria,
    ofertas: ofertas ?? this.ofertas,
    horarios: horarios ?? this.horarios,
    items: items ?? this.items,
  );
}

// ── Item de Carta / Menú ──────────────────────────────────────────────────────
class ItemCarta {
  final String id;
  final String nombre;
  final String descripcion;
  final double precio;
  final String? imagenUrl;
  final String categoria;
  final bool disponible;

  ItemCarta({
    required this.id,
    required this.nombre,
    this.descripcion = '',
    required this.precio,
    this.imagenUrl,
    this.categoria = 'General',
    this.disponible = true,
  });

  factory ItemCarta.fromMap(Map<String, dynamic> m) => ItemCarta(
    id:          m['id'] as String? ?? DateTime.now().millisecondsSinceEpoch.toString(),
    nombre:      m['nombre'] as String? ?? '',
    descripcion: m['descripcion'] as String? ?? '',
    precio:      (m['precio'] as num?)?.toDouble() ?? 0.0,
    imagenUrl:   m['imagen_url'] as String?,
    categoria:   m['categoria'] as String? ?? 'General',
    disponible:  m['disponible'] as bool? ?? true,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'nombre': nombre,
    'descripcion': descripcion,
    'precio': precio,
    if (imagenUrl != null) 'imagen_url': imagenUrl,
    'categoria': categoria,
    'disponible': disponible,
  };

  ItemCarta copyWith({
    String? nombre, String? descripcion, double? precio,
    String? imagenUrl, String? categoria, bool? disponible,
  }) => ItemCarta(
    id: id,
    nombre: nombre ?? this.nombre,
    descripcion: descripcion ?? this.descripcion,
    precio: precio ?? this.precio,
    imagenUrl: imagenUrl ?? this.imagenUrl,
    categoria: categoria ?? this.categoria,
    disponible: disponible ?? this.disponible,
  );
}

// ── Item de Galería ───────────────────────────────────────────────────────────
class ItemGaleria {
  final String id;
  final String url;
  final String? descripcion;

  ItemGaleria({required this.id, required this.url, this.descripcion});

  factory ItemGaleria.fromMap(Map<String, dynamic> m) => ItemGaleria(
    id:          m['id'] as String? ?? DateTime.now().millisecondsSinceEpoch.toString(),
    url:         m['url'] as String? ?? '',
    descripcion: m['descripcion'] as String?,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'url': url,
    if (descripcion != null) 'descripcion': descripcion,
  };
}

// ── Item de Oferta ────────────────────────────────────────────────────────────
class ItemOferta {
  final String id;
  final String titulo;
  final String descripcion;
  final double? precioOriginal;
  final double? precioOferta;
  final String? imagenUrl;
  final String? fechaFin; // ISO string
  final bool activa;

  ItemOferta({
    required this.id,
    required this.titulo,
    this.descripcion = '',
    this.precioOriginal,
    this.precioOferta,
    this.imagenUrl,
    this.fechaFin,
    this.activa = true,
  });

  factory ItemOferta.fromMap(Map<String, dynamic> m) => ItemOferta(
    id:             m['id'] as String? ?? DateTime.now().millisecondsSinceEpoch.toString(),
    titulo:         m['titulo'] as String? ?? '',
    descripcion:    m['descripcion'] as String? ?? '',
    precioOriginal: (m['precio_original'] as num?)?.toDouble(),
    precioOferta:   (m['precio_oferta'] as num?)?.toDouble(),
    imagenUrl:      m['imagen_url'] as String?,
    fechaFin:       m['fecha_fin'] as String?,
    activa:         m['activa'] as bool? ?? true,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'titulo': titulo,
    'descripcion': descripcion,
    if (precioOriginal != null) 'precio_original': precioOriginal,
    if (precioOferta != null) 'precio_oferta': precioOferta,
    if (imagenUrl != null) 'imagen_url': imagenUrl,
    if (fechaFin != null) 'fecha_fin': fechaFin,
    'activa': activa,
  };

  ItemOferta copyWith({
    String? titulo, String? descripcion, double? precioOriginal,
    double? precioOferta, String? imagenUrl, String? fechaFin, bool? activa,
  }) => ItemOferta(
    id: id,
    titulo: titulo ?? this.titulo,
    descripcion: descripcion ?? this.descripcion,
    precioOriginal: precioOriginal ?? this.precioOriginal,
    precioOferta: precioOferta ?? this.precioOferta,
    imagenUrl: imagenUrl ?? this.imagenUrl,
    fechaFin: fechaFin ?? this.fechaFin,
    activa: activa ?? this.activa,
  );
}

// ── Item de Horario ───────────────────────────────────────────────────────────
class ItemHorario {
  final String dia;
  final String apertura;
  final String cierre;
  final bool cerrado;

  ItemHorario({
    required this.dia,
    required this.apertura,
    required this.cierre,
    this.cerrado = false,
  });

  factory ItemHorario.fromMap(Map<String, dynamic> m) => ItemHorario(
    dia:      m['dia'] as String? ?? '',
    apertura: m['apertura'] as String? ?? '09:00',
    cierre:   m['cierre'] as String? ?? '21:00',
    cerrado:  m['cerrado'] as bool? ?? false,
  );

  Map<String, dynamic> toMap() => {
    'dia': dia,
    'apertura': apertura,
    'cierre': cierre,
    'cerrado': cerrado,
  };

  ItemHorario copyWith({String? apertura, String? cierre, bool? cerrado}) =>
      ItemHorario(
        dia: dia,
        apertura: apertura ?? this.apertura,
        cierre: cierre ?? this.cierre,
        cerrado: cerrado ?? this.cerrado,
      );

  static List<ItemHorario> porDefecto() => [
    'Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado', 'Domingo'
  ].map((d) => ItemHorario(
    dia: d,
    apertura: '09:00',
    cierre: '21:00',
    cerrado: d == 'Domingo',
  )).toList();
}

// Iconos legacy (compatibilidad)
class IconosSeccion {
  static IconData obtenerIcono(String tipo) =>
      TipoSeccionExt.fromId(tipo).icono;
}

// ── SEO Configuration ─────────────────────────────────────────────────────────
class SeoConfig {
  final String tituloSeo;
  final String descripcionSeo;
  final String palabrasClave;
  final String? imagenOg;
  final String? googleAnalyticsId;
  final String? pixelFacebook;
  final String robotsContent; // 'index,follow' etc.

  const SeoConfig({
    this.tituloSeo = '',
    this.descripcionSeo = '',
    this.palabrasClave = '',
    this.imagenOg,
    this.googleAnalyticsId,
    this.pixelFacebook,
    this.robotsContent = 'index,follow',
  });

  factory SeoConfig.fromMap(Map<String, dynamic> m) => SeoConfig(
    tituloSeo:          m['titulo_seo'] as String? ?? '',
    descripcionSeo:     m['descripcion_seo'] as String? ?? '',
    palabrasClave:      m['palabras_clave'] as String? ?? '',
    imagenOg:           m['imagen_og'] as String?,
    googleAnalyticsId:  m['google_analytics_id'] as String?,
    pixelFacebook:      m['pixel_facebook'] as String?,
    robotsContent:      m['robots_content'] as String? ?? 'index,follow',
  );

  Map<String, dynamic> toMap() => {
    'titulo_seo':         tituloSeo,
    'descripcion_seo':    descripcionSeo,
    'palabras_clave':     palabrasClave,
    if (imagenOg != null) 'imagen_og': imagenOg,
    if (googleAnalyticsId != null) 'google_analytics_id': googleAnalyticsId,
    if (pixelFacebook != null) 'pixel_facebook': pixelFacebook,
    'robots_content':     robotsContent,
  };

  SeoConfig copyWith({
    String? tituloSeo, String? descripcionSeo, String? palabrasClave,
    String? imagenOg, String? googleAnalyticsId, String? pixelFacebook,
    String? robotsContent,
  }) => SeoConfig(
    tituloSeo:         tituloSeo ?? this.tituloSeo,
    descripcionSeo:    descripcionSeo ?? this.descripcionSeo,
    palabrasClave:     palabrasClave ?? this.palabrasClave,
    imagenOg:          imagenOg ?? this.imagenOg,
    googleAnalyticsId: googleAnalyticsId ?? this.googleAnalyticsId,
    pixelFacebook:     pixelFacebook ?? this.pixelFacebook,
    robotsContent:     robotsContent ?? this.robotsContent,
  );

  int get caracteresDescripcion => descripcionSeo.length;
  bool get descripcionOk => caracteresDescripcion >= 120 && caracteresDescripcion <= 160;
  int get caracteresTitulo => tituloSeo.length;
  bool get tituloOk => caracteresTitulo >= 30 && caracteresTitulo <= 60;
}

// ── Estado del blog ───────────────────────────────────────────────────────────
enum EstadoBlog { borrador, publicado, programado }

extension EstadoBlogExt on EstadoBlog {
  String get id {
    switch (this) {
      case EstadoBlog.borrador:   return 'borrador';
      case EstadoBlog.publicado:  return 'publicado';
      case EstadoBlog.programado: return 'programado';
    }
  }

  String get label {
    switch (this) {
      case EstadoBlog.borrador:   return 'Borrador';
      case EstadoBlog.publicado:  return 'Publicado';
      case EstadoBlog.programado: return 'Programado';
    }
  }

  Color get color {
    switch (this) {
      case EstadoBlog.borrador:   return const Color(0xFFFF8F00);
      case EstadoBlog.publicado:  return const Color(0xFF2E7D32);
      case EstadoBlog.programado: return const Color(0xFF1565C0);
    }
  }

  static EstadoBlog fromId(String? id) {
    switch (id) {
      case 'publicado':  return EstadoBlog.publicado;
      case 'programado': return EstadoBlog.programado;
      default:           return EstadoBlog.borrador;
    }
  }
}

// ── Categoría de Blog ─────────────────────────────────────────────────────────
class CategoriaBlog {
  final String id;
  final String nombre;
  final String slug;
  final int orden;
  final bool eliminado;

  const CategoriaBlog({
    required this.id,
    required this.nombre,
    required this.slug,
    this.orden = 0,
    this.eliminado = false,
  });

  factory CategoriaBlog.fromMap(Map<String, dynamic> m) => CategoriaBlog(
    id:        m['id'] as String? ?? '',
    nombre:    m['nombre'] as String? ?? '',
    slug:      m['slug'] as String? ?? '',
    orden:     (m['orden'] as num?)?.toInt() ?? 0,
    eliminado: m['eliminado'] as bool? ?? false,
  );

  Map<String, dynamic> toMap() => {
    'nombre':    nombre,
    'slug':      slug,
    'orden':     orden,
    'eliminado': eliminado,
  };

  CategoriaBlog copyWith({String? nombre, String? slug, int? orden, bool? eliminado}) =>
      CategoriaBlog(
        id: id,
        nombre: nombre ?? this.nombre,
        slug: slug ?? this.slug,
        orden: orden ?? this.orden,
        eliminado: eliminado ?? this.eliminado,
      );
}

// ── Pregunta frecuente de un artículo ───────────────────────────────────────
class PreguntaBlog {
  final String pregunta;
  final String respuesta;
  const PreguntaBlog({required this.pregunta, required this.respuesta});

  bool get valida => pregunta.trim().isNotEmpty && respuesta.trim().isNotEmpty;

  Map<String, String> toMap() =>
      {'pregunta': pregunta.trim(), 'respuesta': respuesta.trim()};

  static List<PreguntaBlog> listaDesde(dynamic v) {
    if (v is! List) return const [];
    return v.whereType<Map>().map((m) => PreguntaBlog(
          pregunta: '${m['pregunta'] ?? ''}',
          respuesta: '${m['respuesta'] ?? ''}',
        )).where((f) => f.valida).toList();
  }
}

// ── Entrada de Blog ───────────────────────────────────────────────────────────
class EntradaBlog {
  final String id;
  final String titulo;
  final String slug;
  final String resumen;
  final String contenido; // Markdown
  final String? imagenUrl;
  // Imágenes adicionales (carrusel)
  final List<String> imagenes;
  final EstadoBlog estado;
  final DateTime fechaPublicacion;
  final List<String> etiquetas;
  final String autor;
  final String categoriaId;
  // SEO
  final String seoMetaTitle;
  final String seoMetaDescription;
  final List<String> seoKeywords;
  // Soft-delete
  final bool eliminado;
  final DateTime? fechaEliminacion;
  final bool destacado;
  final int visitas;
  // Tipo de contenido: 'articulo' | 'noticia' | 'entrevista' | 'resena'
  final String tipo;
  // URL del artículo original en la web (para noticias/entrevistas importadas)
  final String? urlExterna;
  // Media embebida: vídeo (YouTube/Vimeo/directo) y audio
  final String? videoUrl;
  final String? audioUrl;
  // Vínculos explícitos a colecciones del catálogo editorial
  final String? autorId;   // ID en colección /autores
  final String? libroId;   // ID en colección /libros
  // Texto alternativo de la imagen destacada (accesibilidad y Google Imágenes)
  final String imagenAlt;
  // Preguntas frecuentes: la web las publica como datos FAQPage para Google
  final List<PreguntaBlog> faq;

  const EntradaBlog({
    required this.id,
    required this.titulo,
    this.slug = '',
    this.resumen = '',
    this.contenido = '',
    this.imagenUrl,
    this.imagenes = const [],
    this.estado = EstadoBlog.borrador,
    required this.fechaPublicacion,
    this.etiquetas = const [],
    this.autor = '',
    this.categoriaId = '',
    this.seoMetaTitle = '',
    this.seoMetaDescription = '',
    this.seoKeywords = const [],
    this.eliminado = false,
    this.fechaEliminacion,
    this.destacado = false,
    this.visitas = 0,
    this.tipo = 'articulo',
    this.urlExterna,
    this.videoUrl,
    this.audioUrl,
    this.autorId,
    this.libroId,
    this.imagenAlt = '',
    this.faq = const [],
  });

  // Compatibilidad con código legacy que usa .publicada
  bool get publicada => estado == EstadoBlog.publicado;

  factory EntradaBlog.fromMap(Map<String, dynamic> m) {
    // Compatibilidad: si sólo hay campo 'publicada' legacy, inferir estado
    EstadoBlog estado;
    if (m.containsKey('estado')) {
      estado = EstadoBlogExt.fromId(m['estado'] as String?);
    } else {
      estado = (m['publicada'] as bool? ?? false)
          ? EstadoBlog.publicado
          : EstadoBlog.borrador;
    }
    final seo = m['seo'] as Map<String, dynamic>? ?? {};
    return EntradaBlog(
      id:                  m['id'] as String? ?? '',
      titulo:              m['titulo'] as String? ?? '',
      slug:                m['slug'] as String? ?? '',
      resumen:             m['resumen'] as String? ?? '',
      // Si contenido (Delta/Markdown) está vacío, usar contenido_html como fallback
      contenido:           (m['contenido'] as String? ?? '').isNotEmpty
          ? m['contenido'] as String
          : m['contenido_html'] as String? ?? '',
      imagenUrl:           _nonEmpty(m['imagen_url'] as String?),
      imagenes:            (m['imagenes'] as List<dynamic>?)?.cast<String>() ?? [],
      estado:              estado,
      fechaPublicacion:    _parseFecha(m['fecha_publicacion'] ?? m['fecha_creacion']),
      etiquetas:           (m['etiquetas'] as List<dynamic>?)?.cast<String>() ?? [],
      autor:               m['autor'] as String? ?? '',
      categoriaId:         m['categoria_id'] as String? ?? '',
      seoMetaTitle:        seo['meta_title'] as String? ?? '',
      seoMetaDescription:  seo['meta_description'] as String? ?? '',
      seoKeywords:         (seo['keywords'] as List<dynamic>?)?.cast<String>() ?? [],
      eliminado:           m['eliminado'] as bool? ?? false,
      fechaEliminacion:    m['fecha_eliminacion'] != null
          ? _parseFecha(m['fecha_eliminacion'])
          : null,
      destacado:           m['destacado'] as bool? ?? false,
      visitas:             (m['visitas'] as num?)?.toInt() ?? 0,
      tipo:                m['tipo'] as String? ?? 'articulo',
      urlExterna:          m['url_externa'] as String?,
      videoUrl:            m['video_url'] as String?,
      audioUrl:            m['audio_url'] as String?,
      autorId:             m['autor_id'] as String?,
      libroId:             m['libro_id'] as String?,
      imagenAlt:           m['imagen_alt'] as String? ?? '',
      faq:                 PreguntaBlog.listaDesde(m['faq']),
    );
  }

  Map<String, dynamic> toMap() => {
    'titulo':             titulo,
    'slug':               slug,
    'resumen':            resumen,
    'contenido':          contenido,
    'imagen_url':         imagenUrl,
    'imagenes':           imagenes,
    'estado':             estado.id,
    'publicada':          estado == EstadoBlog.publicado,
    'fecha_publicacion':  Timestamp.fromDate(fechaPublicacion),
    'etiquetas':          etiquetas,
    'autor':              autor,
    'categoria_id':       categoriaId,
    'seo': {
      'meta_title':        seoMetaTitle,
      'meta_description':  seoMetaDescription,
      'keywords':          seoKeywords,
    },
    'eliminado':          eliminado,
    if (fechaEliminacion != null)
      'fecha_eliminacion': fechaEliminacion!.toIso8601String(),
    'destacado':          destacado,
    'visitas':            visitas,
    'tipo':               tipo,
    if (urlExterna != null && urlExterna!.isNotEmpty) 'url_externa': urlExterna,
    if (videoUrl != null && videoUrl!.isNotEmpty)     'video_url':   videoUrl,
    if (audioUrl != null && audioUrl!.isNotEmpty)     'audio_url':   audioUrl,
    if (autorId  != null && autorId!.isNotEmpty)      'autor_id':    autorId,
    if (libroId  != null && libroId!.isNotEmpty)      'libro_id':    libroId,
    'imagen_alt':         imagenAlt,
    'faq':                faq.where((f) => f.valida).map((f) => f.toMap()).toList(),
  };

  EntradaBlog copyWith({
    String? titulo, String? slug, String? resumen, String? contenido,
    String? imagenUrl, List<String>? imagenes, EstadoBlog? estado,
    DateTime? fechaPublicacion,
    List<String>? etiquetas, String? autor, String? categoriaId,
    String? seoMetaTitle, String? seoMetaDescription, List<String>? seoKeywords,
    bool? eliminado, DateTime? fechaEliminacion, bool? destacado, String? tipo,
    String? urlExterna, String? videoUrl, String? audioUrl,
    String? autorId, String? libroId,
    String? imagenAlt, List<PreguntaBlog>? faq,
  }) => EntradaBlog(
    id:                 id,
    titulo:             titulo ?? this.titulo,
    slug:               slug ?? this.slug,
    resumen:            resumen ?? this.resumen,
    contenido:          contenido ?? this.contenido,
    imagenUrl:          imagenUrl ?? this.imagenUrl,
    imagenes:           imagenes ?? this.imagenes,
    estado:             estado ?? this.estado,
    fechaPublicacion:   fechaPublicacion ?? this.fechaPublicacion,
    etiquetas:          etiquetas ?? this.etiquetas,
    autor:              autor ?? this.autor,
    categoriaId:        categoriaId ?? this.categoriaId,
    seoMetaTitle:       seoMetaTitle ?? this.seoMetaTitle,
    seoMetaDescription: seoMetaDescription ?? this.seoMetaDescription,
    seoKeywords:        seoKeywords ?? this.seoKeywords,
    eliminado:          eliminado ?? this.eliminado,
    fechaEliminacion:   fechaEliminacion ?? this.fechaEliminacion,
    destacado:          destacado ?? this.destacado,
    visitas:            visitas,
    tipo:               tipo ?? this.tipo,
    urlExterna:         urlExterna ?? this.urlExterna,
    videoUrl:           videoUrl ?? this.videoUrl,
    audioUrl:           audioUrl ?? this.audioUrl,
    autorId:            autorId ?? this.autorId,
    libroId:            libroId ?? this.libroId,
    imagenAlt:          imagenAlt ?? this.imagenAlt,
    faq:                faq ?? this.faq,
  );

  static String? _nonEmpty(String? s) => (s != null && s.isNotEmpty) ? s : null;

  static DateTime _parseFecha(dynamic v) {
    if (v == null) return DateTime.now();
    if (v is Timestamp) return v.toDate();
    if (v is String) return DateTime.tryParse(v) ?? DateTime.now();
    return DateTime.now();
  }

  String get fechaFormateada {
    final d = fechaPublicacion;
    return '${d.day.toString().padLeft(2,'0')}/${d.month.toString().padLeft(2,'0')}/${d.year}';
  }

  int get tiempoLecturaMin {
    // Contenido Delta (JSON de Quill): solo cuentan los textos «insert».
    final texto = contenido.trimLeft().startsWith('[')
        ? RegExp(r'"insert"\s*:\s*"((?:[^"\\]|\\.)*)"').allMatches(contenido)
            .map((m) => m.group(1)).join(' ')
        : contenido.replaceAll(RegExp(r'<[^>]+>'), ' ');
    final palabras = RegExp(r'\S+').allMatches(texto).length;
    return (palabras / 200).ceil().clamp(1, 99);
  }
}

// ── Configuración Avanzada Web ────────────────────────────────────────────────
class ConfigWebAvanzada {
  final String? dominioPropioUrl;
  // Formulario de contacto
  final bool contactoActivo;
  final String? contactoEmail;
  final String? contactoWhatsapp;
  final String? contactoTitulo;
  // Popup
  final bool popupActivo;
  final String? popupTitulo;
  final String? popupTexto;
  final String? popupBotonTexto;
  final String? popupBotonUrl;
  final int popupRetrasoSeg;
  // Banner superior
  final bool bannerActivo;
  final String? bannerTexto;
  final String? bannerColor;
  final String? bannerUrlDestino;
  // GDPR / Cookie consent
  final bool gdprActivo;
  final String? gdprTexto;
  final String? gdprPoliticaUrl;
  final bool gdprCategoriasAnalitica;
  final bool gdprCategoriasMarketing;
  // WhatsApp widget flotante
  final bool whatsappWidgetActivo;
  final String? whatsappNumero;
  final String? whatsappMensaje;
  final String? whatsappHorarioInicio;
  final String? whatsappHorarioFin;
  final String? whatsappMensajeFueraHorario;
  // Popup avanzado
  final int popupFrecuenciaDias;   // 0=siempre, 1=1vez, 7=semanal, 30=mensual
  final bool popupExitIntent;
  final String popupDispositivo;   // 'todos' | 'mobile' | 'desktop'
  // Contacto auto-respuesta
  final bool contactoAutoRespuesta;
  final String? contactoAutoRespuestaTexto;

  const ConfigWebAvanzada({
    this.dominioPropioUrl,
    this.contactoActivo = false,
    this.contactoEmail,
    this.contactoWhatsapp,
    this.contactoTitulo,
    this.contactoAutoRespuesta = false,
    this.contactoAutoRespuestaTexto,
    this.popupActivo = false,
    this.popupTitulo,
    this.popupTexto,
    this.popupBotonTexto,
    this.popupBotonUrl,
    this.popupRetrasoSeg = 5,
    this.popupFrecuenciaDias = 0,
    this.popupExitIntent = false,
    this.popupDispositivo = 'todos',
    this.bannerActivo = false,
    this.bannerTexto,
    this.bannerColor,
    this.bannerUrlDestino,
    this.gdprActivo = false,
    this.gdprTexto,
    this.gdprPoliticaUrl,
    this.gdprCategoriasAnalitica = false,
    this.gdprCategoriasMarketing = false,
    this.whatsappWidgetActivo = false,
    this.whatsappNumero,
    this.whatsappMensaje,
    this.whatsappHorarioInicio,
    this.whatsappHorarioFin,
    this.whatsappMensajeFueraHorario,
  });

  factory ConfigWebAvanzada.fromMap(Map<String, dynamic> m) => ConfigWebAvanzada(
    dominioPropioUrl:            m['dominio_propio_url'] as String?,
    contactoActivo:              m['contacto_activo'] as bool? ?? false,
    contactoEmail:               m['contacto_email'] as String?,
    contactoWhatsapp:            m['contacto_whatsapp'] as String?,
    contactoTitulo:              m['contacto_titulo'] as String?,
    contactoAutoRespuesta:       m['contacto_auto_respuesta'] as bool? ?? false,
    contactoAutoRespuestaTexto:  m['contacto_auto_respuesta_texto'] as String?,
    popupActivo:                 m['popup_activo'] as bool? ?? false,
    popupTitulo:                 m['popup_titulo'] as String?,
    popupTexto:                  m['popup_texto'] as String?,
    popupBotonTexto:             m['popup_boton_texto'] as String?,
    popupBotonUrl:               m['popup_boton_url'] as String?,
    popupRetrasoSeg:             (m['popup_retraso_seg'] as num?)?.toInt() ?? 5,
    popupFrecuenciaDias:         (m['popup_frecuencia_dias'] as num?)?.toInt() ?? 0,
    popupExitIntent:             m['popup_exit_intent'] as bool? ?? false,
    popupDispositivo:            m['popup_dispositivo'] as String? ?? 'todos',
    bannerActivo:                m['banner_activo'] as bool? ?? false,
    bannerTexto:                 m['banner_texto'] as String?,
    bannerColor:                 m['banner_color'] as String?,
    bannerUrlDestino:            m['banner_url_destino'] as String?,
    gdprActivo:                  m['gdpr_activo'] as bool? ?? false,
    gdprTexto:                   m['gdpr_texto'] as String?,
    gdprPoliticaUrl:             m['gdpr_politica_url'] as String?,
    gdprCategoriasAnalitica:     m['gdpr_categorias_analitica'] as bool? ?? false,
    gdprCategoriasMarketing:     m['gdpr_categorias_marketing'] as bool? ?? false,
    whatsappWidgetActivo:        m['whatsapp_widget_activo'] as bool? ?? false,
    whatsappNumero:              m['whatsapp_numero'] as String?,
    whatsappMensaje:             m['whatsapp_mensaje'] as String?,
    whatsappHorarioInicio:       m['whatsapp_horario_inicio'] as String?,
    whatsappHorarioFin:          m['whatsapp_horario_fin'] as String?,
    whatsappMensajeFueraHorario: m['whatsapp_mensaje_fuera_horario'] as String?,
  );

  Map<String, dynamic> toMap() => {
    if (dominioPropioUrl != null) 'dominio_propio_url': dominioPropioUrl,
    'contacto_activo':              contactoActivo,
    if (contactoEmail != null)      'contacto_email': contactoEmail,
    if (contactoWhatsapp != null)   'contacto_whatsapp': contactoWhatsapp,
    if (contactoTitulo != null)     'contacto_titulo': contactoTitulo,
    'contacto_auto_respuesta':      contactoAutoRespuesta,
    if (contactoAutoRespuestaTexto != null) 'contacto_auto_respuesta_texto': contactoAutoRespuestaTexto,
    'popup_activo':                 popupActivo,
    if (popupTitulo != null)        'popup_titulo': popupTitulo,
    if (popupTexto != null)         'popup_texto': popupTexto,
    if (popupBotonTexto != null)    'popup_boton_texto': popupBotonTexto,
    if (popupBotonUrl != null)      'popup_boton_url': popupBotonUrl,
    'popup_retraso_seg':            popupRetrasoSeg,
    'popup_frecuencia_dias':        popupFrecuenciaDias,
    'popup_exit_intent':            popupExitIntent,
    'popup_dispositivo':            popupDispositivo,
    'banner_activo':                bannerActivo,
    if (bannerTexto != null)        'banner_texto': bannerTexto,
    if (bannerColor != null)        'banner_color': bannerColor,
    if (bannerUrlDestino != null)   'banner_url_destino': bannerUrlDestino,
    'gdpr_activo':                  gdprActivo,
    if (gdprTexto != null)          'gdpr_texto': gdprTexto,
    if (gdprPoliticaUrl != null)    'gdpr_politica_url': gdprPoliticaUrl,
    'gdpr_categorias_analitica':    gdprCategoriasAnalitica,
    'gdpr_categorias_marketing':    gdprCategoriasMarketing,
    'whatsapp_widget_activo':       whatsappWidgetActivo,
    if (whatsappNumero != null)     'whatsapp_numero': whatsappNumero,
    if (whatsappMensaje != null)    'whatsapp_mensaje': whatsappMensaje,
    if (whatsappHorarioInicio != null)       'whatsapp_horario_inicio': whatsappHorarioInicio,
    if (whatsappHorarioFin != null)          'whatsapp_horario_fin': whatsappHorarioFin,
    if (whatsappMensajeFueraHorario != null) 'whatsapp_mensaje_fuera_horario': whatsappMensajeFueraHorario,
  };

  ConfigWebAvanzada copyWith({
    String? dominioPropioUrl,
    bool? contactoActivo, String? contactoEmail, String? contactoWhatsapp,
    String? contactoTitulo, bool? contactoAutoRespuesta, String? contactoAutoRespuestaTexto,
    bool? popupActivo, String? popupTitulo, String? popupTexto,
    String? popupBotonTexto, String? popupBotonUrl, int? popupRetrasoSeg,
    int? popupFrecuenciaDias, bool? popupExitIntent, String? popupDispositivo,
    bool? bannerActivo, String? bannerTexto, String? bannerColor, String? bannerUrlDestino,
    bool? gdprActivo, String? gdprTexto, String? gdprPoliticaUrl,
    bool? gdprCategoriasAnalitica, bool? gdprCategoriasMarketing,
    bool? whatsappWidgetActivo, String? whatsappNumero, String? whatsappMensaje,
    String? whatsappHorarioInicio, String? whatsappHorarioFin,
    String? whatsappMensajeFueraHorario,
  }) => ConfigWebAvanzada(
    dominioPropioUrl:            dominioPropioUrl ?? this.dominioPropioUrl,
    contactoActivo:              contactoActivo ?? this.contactoActivo,
    contactoEmail:               contactoEmail ?? this.contactoEmail,
    contactoWhatsapp:            contactoWhatsapp ?? this.contactoWhatsapp,
    contactoTitulo:              contactoTitulo ?? this.contactoTitulo,
    contactoAutoRespuesta:       contactoAutoRespuesta ?? this.contactoAutoRespuesta,
    contactoAutoRespuestaTexto:  contactoAutoRespuestaTexto ?? this.contactoAutoRespuestaTexto,
    popupActivo:                 popupActivo ?? this.popupActivo,
    popupTitulo:                 popupTitulo ?? this.popupTitulo,
    popupTexto:                  popupTexto ?? this.popupTexto,
    popupBotonTexto:             popupBotonTexto ?? this.popupBotonTexto,
    popupBotonUrl:               popupBotonUrl ?? this.popupBotonUrl,
    popupRetrasoSeg:             popupRetrasoSeg ?? this.popupRetrasoSeg,
    popupFrecuenciaDias:         popupFrecuenciaDias ?? this.popupFrecuenciaDias,
    popupExitIntent:             popupExitIntent ?? this.popupExitIntent,
    popupDispositivo:            popupDispositivo ?? this.popupDispositivo,
    bannerActivo:                bannerActivo ?? this.bannerActivo,
    bannerTexto:                 bannerTexto ?? this.bannerTexto,
    bannerColor:                 bannerColor ?? this.bannerColor,
    bannerUrlDestino:            bannerUrlDestino ?? this.bannerUrlDestino,
    gdprActivo:                  gdprActivo ?? this.gdprActivo,
    gdprTexto:                   gdprTexto ?? this.gdprTexto,
    gdprPoliticaUrl:             gdprPoliticaUrl ?? this.gdprPoliticaUrl,
    gdprCategoriasAnalitica:     gdprCategoriasAnalitica ?? this.gdprCategoriasAnalitica,
    gdprCategoriasMarketing:     gdprCategoriasMarketing ?? this.gdprCategoriasMarketing,
    whatsappWidgetActivo:        whatsappWidgetActivo ?? this.whatsappWidgetActivo,
    whatsappNumero:              whatsappNumero ?? this.whatsappNumero,
    whatsappMensaje:             whatsappMensaje ?? this.whatsappMensaje,
    whatsappHorarioInicio:       whatsappHorarioInicio ?? this.whatsappHorarioInicio,
    whatsappHorarioFin:          whatsappHorarioFin ?? this.whatsappHorarioFin,
    whatsappMensajeFueraHorario: whatsappMensajeFueraHorario ?? this.whatsappMensajeFueraHorario,
  );
}

// ═════════════════════════════════════════════════════════════════════════════
// CONFIGURACIÓN DEL FORMULARIO WEB DE RESERVAS
// Firestore: empresas/{id}/configuracion/reservas_web
// El formulario HTML lee este documento en tiempo real para bloquear
// horas, fechas y limitar el aforo por franja.
// ═════════════════════════════════════════════════════════════════════════════

class ConfigReservasWeb {
  /// Fechas completamente bloqueadas en formato "YYYY-MM-DD"
  final List<String> fechasBloqueadas;

  /// Motivos de cierre por fecha: "YYYY-MM-DD" → "Vacaciones de verano"
  /// Este mensaje se muestra en el formulario web cuando la fecha está bloqueada
  final Map<String, String> motivosCierre;

  /// Días de la semana recurrentes cerrados (1=Lunes, 2=Martes, etc.)
  /// Ej: [2, 6] = todos los martes y sábados cerrados
  final List<int> diasRecurrentesCerrados;

  /// Intervalos de fechas cerradas con motivo
  /// Ej: [{inicio: "2026-08-01", fin: "2026-08-31", motivo: "Vacaciones de verano"}]
  final List<Map<String, String>> intervalosCerrados;

  /// Duración de cada slot en minutos (usado para generar horarios disponibles)
  final int duracionSlotMinutos;

  /// Horario de apertura/cierre por día de la semana
  /// Ej: {"1": {"apertura": "09:00", "cierre": "20:00"}}
  final Map<String, Map<String, String>> horarioPorDia;

  /// Horarios de reserva específicos por día (si están definidos)
  /// Ej: {"1": ["09:00", "09:30", "10:00", ...]}
  final Map<String, List<String>> horariosReservaPorDia;

  /// Horas desactivadas globalmente (ya no se usa mucho, usar fechasBloqueadas)
  final List<String> horasBloqueadas;

  /// Máximo de reservas por franja horaria (0 = sin límite)
  final int aforoMaximoPorFranja;

  /// Mensaje personalizado cuando la franja está llena
  final String? mensajeSlotLleno;

  /// El formulario acepta reservas (false = formulario desactivado)
  final bool activo;

  const ConfigReservasWeb({
    this.fechasBloqueadas = const [],
    this.motivosCierre = const {},
    this.diasRecurrentesCerrados = const [],
    this.intervalosCerrados = const [],
    this.duracionSlotMinutos = 30,
    this.horarioPorDia = const {},
    this.horariosReservaPorDia = const {},
    this.horasBloqueadas = const [],
    this.aforoMaximoPorFranja = 2,
    this.mensajeSlotLleno,
    this.activo = true,
  });

  factory ConfigReservasWeb.fromMap(Map<String, dynamic> m) => ConfigReservasWeb(
    fechasBloqueadas: (m['fechas_bloqueadas'] as List<dynamic>? ?? [])
        .map((e) => e.toString()).toList(),
    motivosCierre: (m['motivos_cierre'] as Map<String, dynamic>? ?? {})
        .map((k, v) => MapEntry(k.toString(), v.toString())),
    diasRecurrentesCerrados: (m['dias_recurrentes_cerrados'] as List<dynamic>? ?? [])
        .map((e) => (e as num).toInt()).toList(),
    intervalosCerrados: (m['intervalos_cerrados'] as List<dynamic>? ?? [])
        .map((e) => Map<String, String>.from(e as Map)).toList(),
    duracionSlotMinutos: (m['duracion_slot_minutos'] as num?)?.toInt() ?? 30,
    horarioPorDia: (m['horario_por_dia'] as Map<String, dynamic>? ?? {})
        .map((k, v) => MapEntry(k, Map<String, String>.from(v as Map))),
    horariosReservaPorDia: (m['horarios_reserva_por_dia'] as Map<String, dynamic>? ?? {})
        .map((k, v) => MapEntry(k, List<String>.from(v as List))),
    horasBloqueadas: (m['horas_bloqueadas'] as List<dynamic>? ?? [])
        .map((e) => e.toString()).toList(),
    aforoMaximoPorFranja: (m['aforo_maximo_por_franja'] as num?)?.toInt() ?? 2,
    mensajeSlotLleno: m['mensaje_slot_lleno'] as String?,
    activo: m['activo'] as bool? ?? true,
  );

  Map<String, dynamic> toMap() => {
    'fechas_bloqueadas':        fechasBloqueadas,
    'motivos_cierre':           motivosCierre,
    'dias_recurrentes_cerrados': diasRecurrentesCerrados,
    'intervalos_cerrados':      intervalosCerrados,
    'duracion_slot_minutos':    duracionSlotMinutos,
    'horario_por_dia':          horarioPorDia,
    'horarios_reserva_por_dia': horariosReservaPorDia,
    'horas_bloqueadas':         horasBloqueadas,
    'aforo_maximo_por_franja':  aforoMaximoPorFranja,
    if (mensajeSlotLleno != null) 'mensaje_slot_lleno': mensajeSlotLleno,
    'activo':                   activo,
  };

  ConfigReservasWeb copyWith({
    List<String>? fechasBloqueadas,
    Map<String, String>? motivosCierre,
    List<int>? diasRecurrentesCerrados,
    List<Map<String, String>>? intervalosCerrados,
    int? duracionSlotMinutos,
    Map<String, Map<String, String>>? horarioPorDia,
    Map<String, List<String>>? horariosReservaPorDia,
    List<String>? horasBloqueadas,
    int? aforoMaximoPorFranja,
    String? mensajeSlotLleno,
    bool? activo,
  }) => ConfigReservasWeb(
    fechasBloqueadas:        fechasBloqueadas ?? this.fechasBloqueadas,
    motivosCierre:           motivosCierre ?? this.motivosCierre,
    diasRecurrentesCerrados: diasRecurrentesCerrados ?? this.diasRecurrentesCerrados,
    intervalosCerrados:      intervalosCerrados ?? this.intervalosCerrados,
    duracionSlotMinutos:     duracionSlotMinutos ?? this.duracionSlotMinutos,
    horarioPorDia:           horarioPorDia ?? this.horarioPorDia,
    horariosReservaPorDia:   horariosReservaPorDia ?? this.horariosReservaPorDia,
    horasBloqueadas:         horasBloqueadas ?? this.horasBloqueadas,
    aforoMaximoPorFranja:    aforoMaximoPorFranja ?? this.aforoMaximoPorFranja,
    mensajeSlotLleno:        mensajeSlotLleno ?? this.mensajeSlotLleno,
    activo:                  activo ?? this.activo,
  );
}
