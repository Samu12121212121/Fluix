import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

/// Estados del formato único de reserva (siempre en minúsculas).
abstract class EstadoReserva {
  static const pendiente = 'pendiente';
  static const confirmada = 'confirmada';
  static const enCurso = 'en_curso';
  static const completada = 'completada';
  static const cancelada = 'cancelada';
  static const noAsistio = 'no_asistio';

  static const todos = [pendiente, confirmada, enCurso, completada, cancelada, noAsistio];

  /// Entiende MAYÚSCULAS, minúsculas y sinónimos antiguos.
  /// Debe coincidir con `normalizarEstado` de functions/src/reservas/modelo.ts.
  static String normalizar(Object? raw) {
    final e = (raw ?? '').toString().trim().toLowerCase().replaceAll(RegExp(r'[\s-]'), '_');
    switch (e) {
      case 'confirmada':
      case 'aceptada':
      case 'accepted':
        return confirmada;
      case 'cancelada':
      case 'rechazada':
      case 'rejected':
      case 'cancelled':
      case 'expired':
      case 'expirada':
        return cancelada;
      case 'completada':
      case 'completed':
      case 'finalizada':
        return completada;
      case 'en_curso':
      case 'encurso':
      case 'en_progreso':
        return enCurso;
      case 'no_asistio':
      case 'noasistio':
      case 'no_show':
      case 'nopresento':
      case 'no_presento':
        return noAsistio;
      default:
        return pendiente;
    }
  }

  static String etiqueta(String estado) => switch (estado) {
        confirmada => 'Confirmada',
        enCurso => 'En curso',
        completada => 'Completada',
        cancelada => 'Cancelada',
        noAsistio => 'No asistió',
        _ => 'Pendiente',
      };

  static Color color(String estado) => switch (estado) {
        confirmada => const Color(0xFF2E7D32),
        enCurso => const Color(0xFF6A1B9A),
        completada => const Color(0xFF1565C0),
        cancelada => const Color(0xFFC62828),
        noAsistio => const Color(0xFF6D4C41),
        _ => const Color(0xFFEF6C00),
      };

  static IconData icono(String estado) => switch (estado) {
        confirmada => Icons.check_circle,
        enCurso => Icons.play_circle,
        completada => Icons.task_alt,
        cancelada => Icons.cancel,
        noAsistio => Icons.person_off,
        _ => Icons.schedule,
      };
}

/// Por dónde entró la reserva.
abstract class CanalReserva {
  static const web = 'web';
  static const explorar = 'explorar';
  static const whatsapp = 'whatsapp';
  static const telefono = 'telefono';
  static const manual = 'manual';
  static const tpv = 'tpv';

  static const todos = [web, explorar, whatsapp, telefono, manual, tpv];

  /// Debe coincidir con `canalDesdeOrigen` de functions/src/reservas/modelo.ts.
  static String desde(Object? origen, Object? canal) {
    final c = (canal ?? '').toString().toLowerCase();
    if (todos.contains(c)) return c;
    final o = (origen ?? '').toString().toLowerCase();
    if (o.startsWith('web')) return web;
    if (const ['app_cliente', 'fluix_b2c', 'explorar', 'app'].contains(o)) return explorar;
    if (o.startsWith('tpv')) return tpv;
    if (o.contains('whatsapp')) return whatsapp;
    if (o == 'telefono' || o == 'teléfono') return telefono;
    return manual;
  }

  static String etiqueta(String canal) => switch (canal) {
        web => 'Web',
        explorar => 'Explorar',
        whatsapp => 'WhatsApp',
        telefono => 'Teléfono',
        tpv => 'TPV',
        _ => 'Manual',
      };

  static IconData icono(String canal) => switch (canal) {
        web => Icons.language,
        explorar => Icons.explore,
        whatsapp => Icons.chat,
        telefono => Icons.phone,
        tpv => Icons.point_of_sale,
        _ => Icons.edit_note,
      };

  static Color color(String canal) => switch (canal) {
        web => const Color(0xFF0277BD),
        explorar => const Color(0xFF7B1FA2),
        whatsapp => const Color(0xFF2E7D32),
        telefono => const Color(0xFF5D4037),
        tpv => const Color(0xFF455A64),
        _ => const Color(0xFF616161),
      };
}

/// Una reserva leída en cualquier formato antiguo y presentada en el
/// formato único. Toda la app debe leer reservas a través de esta clase.
class ReservaVista {
  /// Documento original (para abrir el detalle sin volver a leerlo).
  final DocumentSnapshot<Map<String, dynamic>>? doc;
  final DocumentReference<Map<String, dynamic>> ref;
  final Map<String, dynamic> datos;
  final String estado;
  final String canal;
  final DateTime? fechaHora;
  final String nombre;
  final String? email;
  final String? telefono;
  final String? servicio;
  final int? personas;
  final String? zona;
  final String? notas;
  final String? profesional;
  final double? precio;
  final String? clienteUid;
  final String? clienteId;
  final String? motivoCancelacion;
  /// Mensaje del negocio al confirmar (p. ej. «¡Te esperamos!»).
  final String? mensajeNegocio;
  /// 'cliente' si la canceló el propio cliente.
  final String? canceladaPor;
  final String? negocioNombre;

  ReservaVista._({
    this.doc,
    required this.ref,
    required this.datos,
    required this.estado,
    required this.canal,
    required this.fechaHora,
    required this.nombre,
    this.email,
    this.telefono,
    this.servicio,
    this.personas,
    this.zona,
    this.notas,
    this.profesional,
    this.precio,
    this.clienteUid,
    this.clienteId,
    this.motivoCancelacion,
    this.mensajeNegocio,
    this.canceladaPor,
    this.negocioNombre,
  });

  String get id => ref.id;
  bool get pendiente => estado == EstadoReserva.pendiente;
  bool get activa => estado == EstadoReserva.pendiente || estado == EstadoReserva.confirmada;

  /// Id de la empresa (empresas/{empresaId}/reservas/{id}).
  String get empresaId => ref.parent.parent?.id ?? '';

  /// El cliente aún puede cancelarla (activa y no ha pasado).
  bool get cancelablePorCliente =>
      activa && (fechaHora == null || fechaHora!.isAfter(DateTime.now()));

  static String? _txt(Map<String, dynamic> d, List<String> claves) {
    for (final k in claves) {
      final v = d[k];
      if (v is String && v.trim().isNotEmpty) return v.trim();
      if (v is num) return v.toString();
    }
    return null;
  }

  /// Timestamp, String ISO o fecha (YYYY-MM-DD) + hora (HH:mm).
  static DateTime? leerFecha(Map<String, dynamic> d) {
    DateTime? parse(Object? v) {
      if (v is Timestamp) return v.toDate();
      if (v is DateTime) return v;
      if (v is String) return DateTime.tryParse(v)?.toLocal();
      return null;
    }

    final directa = parse(d['fecha_hora']);
    if (directa != null) return directa;
    final fecha = d['fecha'];
    final hora = _txt(d, ['hora', 'hora_inicio']);
    if (fecha is String && RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(fecha)) {
      return DateTime.tryParse('${fecha}T${(hora ?? '00:00').padLeft(5, '0')}:00');
    }
    return parse(fecha);
  }

  factory ReservaVista.desdeDoc(DocumentSnapshot<Map<String, dynamic>> doc) =>
      ReservaVista.desdeMapa(doc.reference, doc.data() ?? <String, dynamic>{}, doc: doc);

  factory ReservaVista.desdeMapa(
    DocumentReference<Map<String, dynamic>> ref,
    Map<String, dynamic> d, {
    DocumentSnapshot<Map<String, dynamic>>? doc,
  }) {
    final personas = d['numero_personas'] ?? d['num_personas'] ?? d['personas'] ?? d['comensales'];
    return ReservaVista._(
      doc: doc,
      ref: ref,
      datos: d,
      estado: EstadoReserva.normalizar(d['estado'] ?? d['status']),
      canal: CanalReserva.desde(d['origen'], d['canal']),
      fechaHora: leerFecha(d),
      nombre: _txt(d, ['nombre_cliente', 'cliente_nombre', 'cliente', 'usuario_nombre', 'nombre']) ?? 'Cliente',
      email: _txt(d, ['email_cliente', 'cliente_email', 'correo_cliente', 'usuario_email', 'email'])?.toLowerCase(),
      telefono: _txt(d, ['telefono_cliente', 'cliente_telefono', 'telefono']),
      servicio: _txt(d, ['servicio_nombre', 'servicio', 'tipo']),
      personas: personas is num ? personas.toInt() : int.tryParse('${personas ?? ''}'),
      zona: _txt(d, ['zona', 'sala', 'ubicacion']),
      notas: _txt(d, ['notas', 'comentarios', 'nota']),
      profesional: _txt(d, ['nombre_profesional', 'profesional', 'empleado_nombre', 'empleado']),
      precio: (d['precio'] is num) ? (d['precio'] as num).toDouble() : null,
      clienteUid: _txt(d, ['cliente_uid', 'usuario_uid']),
      clienteId: _txt(d, ['cliente_id']),
      motivoCancelacion: _txt(d, ['motivo_cancelacion']),
      mensajeNegocio: _txt(d, ['mensaje_negocio']),
      canceladaPor: _txt(d, ['cancelada_por']),
      negocioNombre: _txt(d, ['negocio_nombre', 'empresa_nombre']),
    );
  }
}
