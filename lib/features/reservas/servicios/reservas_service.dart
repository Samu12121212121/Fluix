import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import '../../../core/firebase/firestore_stream_helper.dart';
import '../../../core/platform/platform_data_source.dart';
import '../modelo/reserva_vista.dart';

/// Punto único de lectura/escritura de reservas en la app del negocio.
///
/// - Lee TODOS los canales (web, Explorar, WhatsApp, teléfono, manual, TPV),
///   incluidas las reservas antiguas con `fecha_hora` en texto ISO.
/// - Escribe siempre el formato único (estado en minúsculas). Los avisos al
///   cliente, el CRM y los recordatorios los hace el backend
///   (functions/src/reservas/notificarReserva.ts).
class ReservasService {
  ReservasService({FirebaseFirestore? db, FirebaseFunctions? functions})
      : _db = db ?? FirebaseFirestore.instance,
        _fn = functions ?? FirebaseFunctions.instanceFor(region: 'europe-west1');

  final FirebaseFirestore _db;
  final FirebaseFunctions _fn;

  CollectionReference<Map<String, dynamic>> _col(String empresaId) =>
      _db.collection('empresas').doc(empresaId).collection('reservas');

  /// Reservas desde [desde] en adelante, ordenadas por fecha.
  ///
  /// Mientras existan reservas antiguas con la fecha como texto (scripts web
  /// anteriores a la migración) se combinan dos consultas.
  Stream<List<ReservaVista>> stream(String empresaId, {required DateTime desde}) {
    // FirestoreStreamHelper: tiempo real en móvil/web, sondeo en Windows.
    final helper = FirestoreStreamHelper();
    final porTimestamp = helper.collectionStream(
      _col(empresaId)
          .where('fecha_hora', isGreaterThanOrEqualTo: Timestamp.fromDate(desde))
          .orderBy('fecha_hora'),
      priority: PollingPriority.high,
    );
    final porTexto = helper.collectionStream(
      _col(empresaId)
          .where('fecha_hora', isGreaterThanOrEqualTo: desde.toUtc().toIso8601String())
          .orderBy('fecha_hora'),
      priority: PollingPriority.high,
    );
    return _combinar(porTimestamp, porTexto);
  }

  Stream<List<ReservaVista>> _combinar(Stream<QuerySnapshot> a, Stream<QuerySnapshot> b) {
    late StreamController<List<ReservaVista>> ctrl;
    StreamSubscription? sa, sb;
    List<QueryDocumentSnapshot<Map<String, dynamic>>>? da, dbs;

    void emitir() {
      if (da == null || dbs == null) return;
      final porId = <String, ReservaVista>{};
      for (final d in [...da!, ...dbs!]) {
        porId[d.id] = ReservaVista.desdeDoc(d);
      }
      final lista = porId.values.where((r) => r.fechaHora != null).toList()
        ..sort((x, y) => x.fechaHora!.compareTo(y.fechaHora!));
      ctrl.add(lista);
    }

    ctrl = StreamController<List<ReservaVista>>(
      onListen: () {
        List<QueryDocumentSnapshot<Map<String, dynamic>>> docs(QuerySnapshot s) =>
            s.docs.cast<QueryDocumentSnapshot<Map<String, dynamic>>>();
        sa = a.listen((s) { da = docs(s); emitir(); }, onError: ctrl.addError);
        // Si la consulta por texto falla (p. ej. índice), no bloquear la vista.
        sb = b.listen((s) { dbs = docs(s); emitir(); }, onError: (_) { dbs = const []; emitir(); });
      },
      onCancel: () async {
        await sa?.cancel();
        await sb?.cancel();
      },
    );
    return ctrl.stream;
  }

  /// Cambia el estado. Si es una cancelación/rechazo, [motivo] llega al cliente.
  /// Si es una confirmación, [mensaje] se incluye en el aviso al cliente.
  Future<void> cambiarEstado(
    DocumentReference<Map<String, dynamic>> ref,
    String estado, {
    String? motivo,
    String? mensaje,
  }) {
    final e = EstadoReserva.normalizar(estado);
    return ref.update({
      'estado': e,
      'fecha_modificacion': FieldValue.serverTimestamp(),
      if (e == EstadoReserva.confirmada) 'confirmado_en': FieldValue.serverTimestamp(),
      if (e == EstadoReserva.cancelada) 'fecha_cancelacion': FieldValue.serverTimestamp(),
      if (motivo != null && motivo.trim().isNotEmpty) 'motivo_cancelacion': motivo.trim(),
      if (mensaje != null && mensaje.trim().isNotEmpty) 'mensaje_negocio': mensaje.trim(),
      'gestionado_por': 'app',
    });
  }

  /// Reserva apuntada por el negocio (teléfono, mostrador…), vía la puerta
  /// única `crearReserva`. Devuelve el id.
  Future<String> crearManual({
    required String empresaId,
    required String nombre,
    required DateTime fechaHora,
    String canal = CanalReserva.manual,
    String estadoInicial = EstadoReserva.confirmada,
    String? telefono,
    String? email,
    String? servicio,
    int? personas,
    double? precio,
    String? notas,
    String? zona,
    String? alergenos,
  }) async {
    final r = await _fn.httpsCallable('crearReserva').call({
      'empresaId': empresaId,
      'canal': canal,
      'estadoInicial': estadoInicial,
      'nombre': nombre,
      'fechaHora': fechaHora.toUtc().toIso8601String(),
      if (telefono != null && telefono.isNotEmpty) 'telefono': telefono,
      if (email != null && email.isNotEmpty) 'email': email,
      if (servicio != null && servicio.isNotEmpty) 'servicio': servicio,
      if (personas != null) 'personas': personas,
      if (precio != null) 'precio': precio,
      if (notas != null && notas.isNotEmpty) 'notas': notas,
      if (zona != null && zona.isNotEmpty) 'zona': zona,
      if (alergenos != null && alergenos.isNotEmpty) 'alergenos': alergenos,
    });
    return (r.data as Map)['reservaId'] as String;
  }

  /// Edición desde el negocio. Escribe el formato único y los nombres
  /// antiguos que aún leen otras pantallas. Los avisos los hace el backend.
  Future<void> actualizar(
    DocumentReference<Map<String, dynamic>> ref, {
    required String nombre,
    required DateTime fechaHora,
    required String estado,
    String telefono = '',
    String email = '',
    String servicio = '',
    int? personas,
    double? precio,
    String notas = '',
    String zona = '',
    String alergenos = '',
  }) {
    return ref.update({
      'nombre_cliente': nombre,
      'cliente': nombre,
      'telefono_cliente': telefono,
      'telefono': telefono,
      'email_cliente': email,
      'servicio': servicio,
      'numero_personas': personas,
      'precio': precio,
      'notas': notas,
      'zona': zona,
      'alergenos': alergenos.isNotEmpty,
      'detalle_alergenos': alergenos,
      'estado': EstadoReserva.normalizar(estado),
      'fecha_hora': Timestamp.fromDate(fechaHora),
      // Agenda del TPV (peluquería): día y hora en texto
      'fecha': '${fechaHora.year}-${_dos(fechaHora.month)}-${_dos(fechaHora.day)}',
      'hora_inicio': '${_dos(fechaHora.hour)}:${_dos(fechaHora.minute)}',
      'cliente_nombre': nombre,
      'cliente_telefono': telefono,
      'fecha_modificacion': FieldValue.serverTimestamp(),
      'gestionado_por': 'app',
    });
  }

  static String _dos(int n) => n.toString().padLeft(2, '0');

  // ── Cliente (app Explorar) ──────────────────────────────────────────────────

  /// Reservas del cliente en todos los negocios, más recientes primero.
  Stream<List<ReservaVista>> streamCliente(String uid) => _db
      .collectionGroup('reservas')
      .where('cliente_uid', isEqualTo: uid)
      .orderBy('fecha_creacion', descending: true)
      .limit(100)
      .snapshots()
      .map((s) => s.docs
          // Solo empresas/{id}/reservas (no negocios_publicos/… antiguos)
          .where((d) => d.reference.parent.parent?.parent.id == 'empresas')
          .map(ReservaVista.desdeDoc)
          .toList());

  /// El cliente cancela su reserva. El negocio recibe el aviso
  /// («Cancelada por el cliente») desde el backend.
  Future<void> cancelarComoCliente(DocumentReference<Map<String, dynamic>> ref, {String? motivo}) =>
      ref.update({
        'estado': EstadoReserva.cancelada,
        'cancelada_por': 'cliente',
        'fecha_cancelacion': FieldValue.serverTimestamp(),
        if (motivo != null && motivo.trim().isNotEmpty)
          'motivo_cancelacion': motivo.trim().substring(0, motivo.trim().length.clamp(0, 300)),
      });

  /// Reserva desde Explorar a través de la puerta única `crearReserva`.
  /// La cuenta del cliente (nombre, email, teléfono) la completa el backend.
  /// Devuelve `{reservaId, estado}` (estado 'pendiente' o 'confirmada' según
  /// la configuración del negocio).
  Future<({String id, String estado})> crearDesdeExplorar({
    required String empresaId,
    required DateTime fechaHora,
    String? nombre,
    String? email,
    String? telefono,
    String? servicio,
    String? servicioId,
    String? profesionalId,
    String? profesionalNombre,
    int? personas,
    String? zona,
    String? alergenos,
    String? notas,
    Map<String, String>? camposExtra,
  }) async {
    final datos = <String, dynamic>{
      'empresaId': empresaId,
      'fechaHora': fechaHora.toUtc().toIso8601String(),
      'nombre': nombre,
      'email': email,
      'telefono': telefono,
      'servicio': servicio,
      'servicioId': servicioId,
      'profesionalId': profesionalId,
      'profesionalNombre': profesionalNombre,
      'personas': personas,
      'zona': zona,
      'alergenos': alergenos,
      'notas': notas,
      'camposExtra': camposExtra,
    }..removeWhere((_, v) => v == null || (v is String && v.trim().isEmpty) || (v is Map && v.isEmpty));
    final r = await _fn.httpsCallable('crearReserva').call(datos);
    final m = Map<String, dynamic>.from(r.data as Map);
    return (id: m['reservaId'] as String, estado: m['estado'] as String);
  }

  /// Pasa a la cuenta del cliente las reservas que hizo en webs sin iniciar
  /// sesión con su mismo email (solo si el email está verificado).
  Future<void> vincularMisReservas() async {
    try {
      await _fn.httpsCallable('vincularMisReservas').call();
    } catch (_) {
      // No bloquear «Mis reservas» si falla
    }
  }
}
