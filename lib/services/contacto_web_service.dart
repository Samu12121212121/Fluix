import 'package:cloud_firestore/cloud_firestore.dart';

class MensajeContactoWeb {
  final String id;
  final String nombre;
  final String email;
  final String? telefono;
  final String asunto;
  final String mensaje;
  final String origen;
  final bool leido;
  final bool respondido;
  final DateTime fechaCreacion;
  final String? respuesta;

  /// Respondido de verdad (se envió email). Los pasados a «Respondidos» con
  /// el botón «sin email» no tienen respuesta y siguen contando como pendientes.
  bool get respondidoConEmail => respondido && (respuesta ?? '').trim().isNotEmpty;
  final DateTime? fechaRespuesta;
  // Campos específicos de manuscritos
  final String? tituloObra;
  final String? genero;
  final String? enlace;
  final String? archivoUrl;
  final String? archivoNombre;
  // Prioridad del mensaje (null = normal, 'urgente' = marcado)
  final String? prioridad;

  MensajeContactoWeb({
    required this.id,
    required this.nombre,
    required this.email,
    this.telefono,
    required this.asunto,
    required this.mensaje,
    required this.origen,
    required this.leido,
    required this.respondido,
    required this.fechaCreacion,
    this.respuesta,
    this.fechaRespuesta,
    this.tituloObra,
    this.genero,
    this.enlace,
    this.archivoUrl,
    this.archivoNombre,
    this.prioridad,
  });

  bool get esManuscrito => origen == 'manuscrito';

  factory MensajeContactoWeb.fromMap(Map<String, dynamic> map) {
    return MensajeContactoWeb(
      id: map['id'] ?? '',
      nombre: map['nombre'] ?? '',
      email: map['email'] ?? '',
      telefono: map['telefono'],
      asunto: map['asunto'] ?? '',
      mensaje: map['mensaje'] ?? '',
      origen: map['origen'] ?? 'web',
      leido: map['leido'] ?? false,
      respondido: map['respondido'] ?? false,
      fechaCreacion: (map['fecha_creacion'] as Timestamp?)?.toDate() ?? DateTime.now(),
      respuesta: map['respuesta'],
      fechaRespuesta: (map['fecha_respuesta'] as Timestamp?)?.toDate(),
      tituloObra:    map['titulo_obra'],
      genero:        map['genero'],
      enlace:        map['enlace'],
      archivoUrl:    map['archivo_url'] as String?,
      archivoNombre: map['archivo_nombre'] as String?,
      prioridad:     map['prioridad'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'nombre': nombre,
      'email': email,
      if (telefono != null) 'telefono': telefono,
      'asunto': asunto,
      'mensaje': mensaje,
      'origen': origen,
      'leido': leido,
      'respondido': respondido,
      'fecha_creacion': Timestamp.fromDate(fechaCreacion),
      if (respuesta != null) 'respuesta': respuesta,
      if (fechaRespuesta != null) 'fecha_respuesta': Timestamp.fromDate(fechaRespuesta!),
    };
  }
}

class ContactoWebService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// Obtener todos los mensajes de contacto
  Stream<List<MensajeContactoWeb>> obtenerMensajes(String empresaId) {
    return _firestore
        .collection('empresas')
        .doc(empresaId)
        .collection('contacto_web')
        .orderBy('fecha_creacion', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => MensajeContactoWeb.fromMap({...doc.data(), 'id': doc.id}))
            .toList());
  }

  /// Marcar mensaje como leído
  Future<void> marcarComoLeido(String empresaId, String mensajeId) async {
    await _firestore
        .collection('empresas')
        .doc(empresaId)
        .collection('contacto_web')
        .doc(mensajeId)
        .update({'leido': true});
  }

  /// Responder mensaje
  Future<void> responderMensaje(String empresaId, String mensajeId, String respuesta) async {
    await _firestore
        .collection('empresas')
        .doc(empresaId)
        .collection('contacto_web')
        .doc(mensajeId)
        .update({
      'respondido': true,
      'respuesta': respuesta,
      'fecha_respuesta': FieldValue.serverTimestamp(),
    });
  }

  /// Pasar a «Respondidos» sin enviar email (mensajes que no se van a contestar).
  /// No guarda `respuesta`, así que onMensajeContactoRespondido no envía nada.
  Future<void> marcarRespondidoSinEmail(String empresaId, String mensajeId) async {
    await _firestore
        .collection('empresas')
        .doc(empresaId)
        .collection('contacto_web')
        .doc(mensajeId)
        .update({
      'respondido': true,
      'respondido_sin_email': true,
      'fecha_respuesta': FieldValue.serverTimestamp(),
    });
  }

  /// Devolver a pendientes un mensaje marcado como respondido sin email.
  Future<void> devolverAPendientes(String empresaId, String mensajeId) async {
    await _firestore
        .collection('empresas')
        .doc(empresaId)
        .collection('contacto_web')
        .doc(mensajeId)
        .update({
      'respondido': false,
      'respondido_sin_email': FieldValue.delete(),
      'fecha_respuesta': FieldValue.delete(),
    });
  }

  /// Eliminar mensaje
  Future<void> eliminarMensaje(String empresaId, String mensajeId) async {
    await _firestore
        .collection('empresas')
        .doc(empresaId)
        .collection('contacto_web')
        .doc(mensajeId)
        .delete();
  }

  /// Marcar todos los mensajes como leídos
  Future<void> marcarTodosComoLeidos(String empresaId) async {
    final snap = await _firestore
        .collection('empresas')
        .doc(empresaId)
        .collection('contacto_web')
        .where('leido', isEqualTo: false)
        .get();
    final batch = _firestore.batch();
    for (final doc in snap.docs) {
      batch.update(doc.reference, {'leido': true});
    }
    await batch.commit();
  }

  /// Obtener contador de mensajes sin leer
  Stream<int> contarMensajesSinLeer(String empresaId) {
    return _firestore
        .collection('empresas')
        .doc(empresaId)
        .collection('contacto_web')
        .where('leido', isEqualTo: false)
        .snapshots()
        .map((snapshot) => snapshot.docs.length);
  }

  Future<void> actualizarCampo(String empresaId, String mensajeId,
      String campo, dynamic valor) async {
    final ref = _firestore
        .collection('empresas').doc(empresaId)
        .collection('contacto_web').doc(mensajeId);
    if (valor == null) {
      await ref.update({campo: FieldValue.delete()});
    } else {
      await ref.update({campo: valor});
    }
  }
}


