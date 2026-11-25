import 'package:cloud_firestore/cloud_firestore.dart';

enum TipoEvento { presentacion, firma, feria, taller, lectura, otro }

extension TipoEventoExt on TipoEvento {
  String get id {
    switch (this) {
      case TipoEvento.presentacion: return 'presentacion';
      case TipoEvento.firma:        return 'firma';
      case TipoEvento.feria:        return 'feria';
      case TipoEvento.taller:       return 'taller';
      case TipoEvento.lectura:      return 'lectura';
      case TipoEvento.otro:         return 'otro';
    }
  }
  String get label {
    switch (this) {
      case TipoEvento.presentacion: return 'Presentación';
      case TipoEvento.firma:        return 'Firma';
      case TipoEvento.feria:        return 'Feria';
      case TipoEvento.taller:       return 'Taller';
      case TipoEvento.lectura:      return 'Lectura';
      case TipoEvento.otro:         return 'Evento';
    }
  }
  static TipoEvento fromId(String? id) {
    switch (id?.toLowerCase().replaceAll('ó','o').replaceAll('é','e')) {
      case 'feria':          return TipoEvento.feria;
      case 'taller':         return TipoEvento.taller;
      case 'lectura':        return TipoEvento.lectura;
      case 'presentacion':   return TipoEvento.presentacion;
      case 'presentación':   return TipoEvento.presentacion;
      case 'firma':          return TipoEvento.firma;
      default:               return TipoEvento.otro;
    }
  }
}

class EventoWeb {
  final String id;
  final String titulo;
  final String descripcion;
  final DateTime fecha;
  final String lugar;
  final String? imagenUrl;
  final TipoEvento tipo;
  final String? precio;
  final String? urlInscripcion;
  final bool activo;
  final bool eliminado;
  // Campos adicionales para la web
  final String? subtitulo; // "José Prados firma ejemplares"
  final String? hora;      // "18:30 – 20:00 h"
  final String? ciudad;    // "Granada" (separado de lugar para filtrar)
  // Vínculos al catálogo
  final String? libroId;
  final String? libroTitulo;
  final List<String> autoresIds;
  final List<String> autoresNombres;

  // Getters de compatibilidad (primer autor)
  String? get autorId => autoresIds.isNotEmpty ? autoresIds.first : null;
  String? get autorNombre => autoresNombres.isNotEmpty ? autoresNombres.join(', ') : null;

  const EventoWeb({
    required this.id,
    required this.titulo,
    this.descripcion = '',
    required this.fecha,
    this.lugar = '',
    this.imagenUrl,
    this.tipo = TipoEvento.presentacion,
    this.precio,
    this.urlInscripcion,
    this.activo = true,
    this.eliminado = false,
    this.subtitulo,
    this.hora,
    this.ciudad,
    this.libroId,
    this.libroTitulo,
    this.autoresIds = const [],
    this.autoresNombres = const [],
  });

  bool get esFuturo => fecha.isAfter(DateTime.now());

  factory EventoWeb.fromMap(Map<String, dynamic> m) {
    // Leer autores: nuevo formato (arrays) con fallback al campo único antiguo
    final ids = _listStr(m['autores_ids'])
        ?? (_str(m['autor_id']) != null ? [_str(m['autor_id'])!] : const <String>[]);
    final nombres = _listStr(m['autores_nombres'])
        ?? (_str(m['autor_nombre']) != null ? [_str(m['autor_nombre'])!] : const <String>[]);
    return EventoWeb(
      id:              _str(m['id'])        ?? '',
      titulo:          _str(m['titulo'])    ?? '',
      descripcion:     _str(m['descripcion']) ?? '',
      fecha:           _parseTs(m['fecha']),
      lugar:           _str(m['lugar'])     ?? '',
      imagenUrl:       _str(m['imagen_url']),
      tipo:            TipoEventoExt.fromId(_str(m['tipo'])),
      precio:          _str(m['precio']),
      urlInscripcion:  _str(m['url_inscripcion']),
      activo:          m['activo'] as bool? ?? (m['publicado'] as bool? ?? true),
      eliminado:       m['eliminado'] as bool? ?? false,
      subtitulo:       _str(m['subtitulo']),
      hora:            _str(m['hora']),
      ciudad:          _str(m['ciudad']),
      libroId:         _str(m['libro_id']),
      libroTitulo:     _str(m['libro_titulo']),
      autoresIds:      ids,
      autoresNombres:  nombres,
    );
  }

  // Convierte cualquier valor a String de forma segura (int, double, String…)
  static String? _str(dynamic v) {
    if (v == null) return null;
    if (v is String) return v.isEmpty ? null : v;
    return v.toString();
  }

  static List<String>? _listStr(dynamic v) {
    if (v == null) return null;
    if (v is! List) return null;
    final result = v.map((e) => e.toString().trim()).where((s) => s.isNotEmpty).toList();
    return result.isEmpty ? null : result;
  }

  Map<String, dynamic> toMap() => {
    'titulo':           titulo,
    'descripcion':      descripcion,
    'fecha':            Timestamp.fromDate(fecha),
    'lugar':            lugar,
    if (imagenUrl != null) 'imagen_url': imagenUrl,
    if (imagenUrl != null) 'imagen':     imagenUrl,  // compat web
    'tipo':             tipo.label,   // 'Presentación', 'Feria', etc. — coincide con la web
    if (precio != null) 'precio': precio,
    if (urlInscripcion != null) 'url_inscripcion': urlInscripcion,
    'activo':           activo,
    'eliminado':        eliminado,
    if (subtitulo != null && subtitulo!.isNotEmpty) 'subtitulo': subtitulo,
    if (hora != null && hora!.isNotEmpty)            'hora': hora,
    if (ciudad != null && ciudad!.isNotEmpty)        'ciudad': ciudad,
    if (libroId != null) 'libro_id': libroId,
    if (libroTitulo != null) 'libro_titulo': libroTitulo,
    if (autoresIds.isNotEmpty) 'autores_ids': autoresIds,
    if (autoresNombres.isNotEmpty) 'autores_nombres': autoresNombres,
    // Compat web: primer autor en campos singulares
    if (autoresIds.isNotEmpty) 'autor_id': autoresIds.first,
    if (autoresNombres.isNotEmpty) 'autor_nombre': autoresNombres.first,
  };

  EventoWeb copyWith({
    String? titulo, String? descripcion, DateTime? fecha, String? lugar,
    String? imagenUrl, TipoEvento? tipo, String? precio, String? urlInscripcion,
    bool? activo, String? libroId, String? libroTitulo,
    List<String>? autoresIds, List<String>? autoresNombres,
  }) => EventoWeb(
    id: id, titulo: titulo ?? this.titulo, descripcion: descripcion ?? this.descripcion,
    fecha: fecha ?? this.fecha, lugar: lugar ?? this.lugar,
    imagenUrl: imagenUrl ?? this.imagenUrl, tipo: tipo ?? this.tipo,
    precio: precio ?? this.precio, urlInscripcion: urlInscripcion ?? this.urlInscripcion,
    activo: activo ?? this.activo, eliminado: eliminado,
    subtitulo: subtitulo ?? this.subtitulo, hora: hora ?? this.hora,
    ciudad: ciudad ?? this.ciudad,
    libroId: libroId ?? this.libroId, libroTitulo: libroTitulo ?? this.libroTitulo,
    autoresIds: autoresIds ?? this.autoresIds,
    autoresNombres: autoresNombres ?? this.autoresNombres,
  );

  static DateTime _parseTs(dynamic v) {
    if (v is Timestamp) return v.toDate();
    if (v is String) return DateTime.tryParse(v) ?? DateTime.now();
    return DateTime.now();
  }

  String get fechaCorta {
    const meses = ['ene','feb','mar','abr','may','jun',
                   'jul','ago','sep','oct','nov','dic'];
    return '${fecha.day} ${meses[fecha.month - 1]} ${fecha.year}';
  }
}
