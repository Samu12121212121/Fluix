import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:intl/intl.dart';
import '../modelos/fichaje.dart';
import '../../../services/bandeja_notificaciones_service.dart' show TipoNotificacion;

// ═══════════════════════════════════════════════════════════════════════════════
// FICHAJE SERVICE — Normativa Real Decreto 2026
//
// ARQUITECTURA: UN documento por jornada laboral (no un doc por evento).
// Las correcciones crean un NUEVO documento — el original NUNCA se modifica.
//
// FIXES APLICADOS respecto al código anterior:
//   [FIX-1] serverTimestamp() dentro de arrayUnion → NO SOPORTADO por Firestore.
//           Sustituido por transacción que lee el doc y reescribe el array completo.
//           Para inicio/fin de pausa se usa Timestamp.now() ya que serverTimestamp
//           no puede anidarse en arrays (limitación oficial del SDK de Firestore).
//   [FIX-2] creadoAt nullable cast → crash en modo offline. Ahora null-safe.
//   [FIX-3] Eliminada dependencia del fichaje_service.dart antiguo (arquitectura
//           de eventos separados — incompatible con este modelo).
// ═══════════════════════════════════════════════════════════════════════════════

class FichajeService {
  // Singleton
  static final FichajeService _instance = FichajeService._internal();
  factory FichajeService() => _instance;
  FichajeService._internal();

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // ── Helper: referencia a la colección ────────────────────────────────────

  CollectionReference<Map<String, dynamic>> _col(String empresaId) =>
      _db.collection('empresas').doc(empresaId).collection('fichajes');

  CollectionReference<Map<String, dynamic>> _empleados(String empresaId) =>
      _db
          .collection('empresas')
          .doc(empresaId)
          .collection('empleados_fichaje');

  String get _hoy => DateFormat('yyyy-MM-dd').format(DateTime.now());

  // ── Firma de integridad SHA-256 ────────────────────────────────────────────
  // Proporciona un nivel básico de prueba de que el fichaje no fue alterado
  // post-creación. Los campos clave se concatenan y se hashean con SHA-256.
  static String _firmaIntegridad({
    required String empleadoId,
    required String fecha,
    required int? entradaMs,
    required String dispositivoId,
  }) {
    final contenido = '$empleadoId|$fecha|${entradaMs ?? 0}|$dispositivoId';
    return sha256.convert(utf8.encode(contenido)).toString();
  }

  static String _firmaIntegridadSalida({
    required String empleadoId,
    required String fecha,
    required int? entradaMs,
    required int? salidaMs,
    required String dispositivoId,
  }) {
    final contenido =
        '$empleadoId|$fecha|${entradaMs ?? 0}|${salidaMs ?? 0}|$dispositivoId';
    return sha256.convert(utf8.encode(contenido)).toString();
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // VERIFICAR PIN
  // ═══════════════════════════════════════════════════════════════════════════

  /// Busca un empleado activo por PIN de 4 dígitos.
  /// Devuelve null si el PIN no existe o el empleado está inactivo.
  Future<EmpleadoFichaje?> verificarPIN({
    required String empresaId,
    required String pin,
  }) async {
    // T10: el PIN se guarda como hash (pin_hash). Los PIN antiguos en claro se
    // aceptan una vez y se migran al hash en ese momento.
    final snap = await _empleados(empresaId)
        .where('activo', isEqualTo: true)
        .get();
    for (final d in snap.docs) {
      final data = d.data();
      if (data['pin_hash'] == hashPin(empresaId, d.id, pin)) {
        return EmpleadoFichaje.fromFirestore(d);
      }
      if (data['pin_hash'] == null && data['pin'] == pin) {
        await d.reference.update({
          'pin_hash': hashPin(empresaId, d.id, pin),
          'pin': FieldValue.delete(),
        }).catchError((_) {});
        return EmpleadoFichaje.fromFirestore(d);
      }
    }
    return null;
  }

  /// T10: hash del PIN ligado a empresa y empleado (no se guarda el PIN).
  static String hashPin(String empresaId, String uid, String pin) =>
      sha256.convert(utf8.encode('fluix-pin:$empresaId:$uid:$pin')).toString();

  /// true si otro empleado activo ya usa ese PIN.
  Future<bool> _pinEnUso(String empresaId, String pin, {String? exceptoUid}) async {
    final snap = await _empleados(empresaId)
        .where('activo', isEqualTo: true)
        .get();
    return snap.docs.any((d) =>
        d.id != exceptoUid &&
        (d.data()['pin_hash'] == hashPin(empresaId, d.id, pin) ||
            d.data()['pin'] == pin));
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // OBTENER FICHAJE ACTIVO DE HOY
  // ═══════════════════════════════════════════════════════════════════════════

  /// Devuelve el fichaje original (no corrección) del empleado para hoy.
  /// Si no existe devuelve null → estado sinFichar.
  Future<Fichaje?> obtenerFichajeHoy(
      String empresaId, String empleadoId) async {
    final snap = await _col(empresaId)
        .where('empleado_id', isEqualTo: empleadoId)
        .where('fecha', isEqualTo: _hoy)
        .where('es_correccion', isEqualTo: false)
        .orderBy('creado_at', descending: true)
        .limit(1)
        .get();

    if (snap.docs.isNotEmpty) return Fichaje.fromFirestore(snap.docs.first);
    // T31: turno nocturno — si no hay jornada hoy, la de ayer sigue abierta.
    return _jornadaAbiertaDeAyer(empresaId, empleadoId);
  }

  String get _ayer => DateFormat('yyyy-MM-dd')
      .format(DateTime.now().subtract(const Duration(days: 1)));

  /// Jornada original de ayer sin salida (turno que cruza la medianoche).
  Future<Fichaje?> _jornadaAbiertaDeAyer(
      String empresaId, String empleadoId) async {
    final snap = await _col(empresaId)
        .where('empleado_id', isEqualTo: empleadoId)
        .where('fecha', isEqualTo: _ayer)
        .where('es_correccion', isEqualTo: false)
        .orderBy('creado_at', descending: true)
        .limit(1)
        .get();
    if (snap.docs.isEmpty) return null;
    final f = Fichaje.fromFirestore(snap.docs.first);
    return f.estado == EstadoFichaje.cerrado ? null : f;
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // FICHAR ENTRADA
  // ═══════════════════════════════════════════════════════════════════════════

  /// Crea el documento de jornada con entrada marcada por el servidor.
  /// Lanza [Exception] si ya existe un fichaje activo hoy.
  Future<void> ficharEntrada({
    required String empresaId,
    required String empleadoId,
    required String empleadoNombre,
    required String dispositivoId,
    TipoHoras tipoHoras = TipoHoras.ordinarias,
    List<String> fotosUrls = const [],
  }) async {
    final existente = await obtenerFichajeHoy(empresaId, empleadoId);
    if (existente != null) {
      throw Exception(existente.estado == EstadoFichaje.cerrado
          ? 'La jornada de hoy ya está registrada y cerrada.'
          : 'Ya tienes una jornada abierta. Ficha la salida primero.');
    }

    final entradaMs = DateTime.now().millisecondsSinceEpoch;
    final firma = _firmaIntegridad(
      empleadoId: empleadoId,
      fecha: _hoy,
      entradaMs: entradaMs,
      dispositivoId: dispositivoId,
    );
    await _col(empresaId).add({
      'empleado_id': empleadoId,
      'empleado_nombre': empleadoNombre,
      'fecha': _hoy,
      // ── ServerTimestamp del servidor ── NUNCA DateTime.now() ─────────────
      'entrada': FieldValue.serverTimestamp(),
      'salida': null,
      'pausas': [],
      'tipo_horas': tipoHoras.name,
      'dispositivo_id': dispositivoId,
      'creado_at': FieldValue.serverTimestamp(),
      // ── Firma de integridad SHA-256 (RDL 8/2019 nivel básico) ────────────
      'firma_integridad': firma,
      // ── Fotos de entrada (ej: inspección visual de ambulancia) ───────────
      'fotos_entrada': fotosUrls,
      // ── Audit trail ──────────────────────────────────────────────────────
      'es_correccion': false,
      'correccion_de': null,
      'motivo_correccion': null,
      'corregido_por_uid': null,
      'corregido_at': null,
    });
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // INICIAR PAUSA
  // ═══════════════════════════════════════════════════════════════════════════

  /// Añade una nueva pausa al array del documento de jornada.
  ///
  /// [FIX-1] FieldValue.serverTimestamp() NO está soportado dentro de arrays
  /// en Firestore (lanza PlatformException en runtime). Se usa Timestamp.now()
  /// que toma la hora del dispositivo. Para máxima precisión legal, considerar
  /// un Cloud Function que aplique el serverTimestamp.
  Future<void> iniciarPausa({
    required String empresaId,
    required String empleadoId,
  }) async {
    final fichaje = await obtenerFichajeHoy(empresaId, empleadoId);

    if (fichaje == null) {
      throw Exception('No hay fichaje activo para hoy.');
    }
    if (fichaje.estado == EstadoFichaje.enPausa) {
      throw Exception('Ya hay una pausa activa.');
    }
    if (fichaje.estado == EstadoFichaje.cerrado) {
      throw Exception('La jornada ya está cerrada.');
    }

    final docRef = _col(empresaId).doc(fichaje.id);

    // Transacción: leer → modificar array → escribir
    await _db.runTransaction((tx) async {
      final snap = await tx.get(docRef);
      if (!snap.exists) throw Exception('Fichaje no encontrado.');

      final pausas =
      List<Map<String, dynamic>>.from(snap.data()?['pausas'] ?? []);

      // Verificar de nuevo dentro de la transacción (concurrencia)
      final hayPausaActiva =
          pausas.isNotEmpty && pausas.last['fin'] == null;
      if (hayPausaActiva) throw Exception('Ya hay una pausa activa.');

      pausas.add({
        // [FIX-1] Timestamp.now() — serverTimestamp no está soportado en arrays
        'inicio': Timestamp.now(),
        'fin': null,
      });

      tx.update(docRef, {'pausas': pausas});
    });
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // FINALIZAR PAUSA
  // ═══════════════════════════════════════════════════════════════════════════

  /// Cierra la pausa activa actualizando el último elemento del array.
  ///
  /// [FIX-1] Mismo motivo que iniciarPausa: serverTimestamp no puede ir
  /// dentro de un elemento de array. Se usa Timestamp.now().
  Future<void> finalizarPausa({
    required String empresaId,
    required String empleadoId,
  }) async {
    final fichaje = await obtenerFichajeHoy(empresaId, empleadoId);

    if (fichaje == null) {
      throw Exception('No hay fichaje activo para hoy.');
    }
    if (fichaje.estado != EstadoFichaje.enPausa) {
      throw Exception('No hay pausa activa que finalizar.');
    }

    final docRef = _col(empresaId).doc(fichaje.id);

    await _db.runTransaction((tx) async {
      final snap = await tx.get(docRef);
      if (!snap.exists) throw Exception('Fichaje no encontrado.');

      final pausas =
      List<Map<String, dynamic>>.from(snap.data()?['pausas'] ?? []);

      if (pausas.isEmpty || pausas.last['fin'] != null) {
        throw Exception('No hay pausa activa que finalizar.');
      }

      // Cerrar la última pausa
      pausas[pausas.length - 1] = {
        'inicio': pausas.last['inicio'], // Preservar el inicio original
        // [FIX-1] Timestamp.now() — serverTimestamp no soportado en arrays
        'fin': Timestamp.now(),
      };

      tx.update(docRef, {'pausas': pausas});
    });
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // FICHAR SALIDA
  // ═══════════════════════════════════════════════════════════════════════════

  /// Marca la salida cerrando la jornada.
  /// Usa serverTimestamp — válido aquí porque es un campo raíz del documento.
  /// Lanza [Exception] si hay pausa activa sin cerrar.
  Future<void> ficharSalida({
    required String empresaId,
    required String empleadoId,
  }) async {
    final fichaje = await obtenerFichajeHoy(empresaId, empleadoId);

    if (fichaje == null) {
      throw Exception('No hay fichaje activo para hoy.');
    }
    if (fichaje.estado == EstadoFichaje.cerrado) {
      throw Exception('La salida ya está registrada.');
    }
    if (fichaje.estado == EstadoFichaje.enPausa) {
      throw Exception(
          'Debes finalizar la pausa activa antes de fichar la salida.');
    }

    // salida es un campo raíz → serverTimestamp sí está soportado
    final salidaMs = DateTime.now().millisecondsSinceEpoch;
    final firmaSalida = _firmaIntegridadSalida(
      empleadoId: fichaje.empleadoId,
      fecha: fichaje.fecha,
      entradaMs: fichaje.entrada?.millisecondsSinceEpoch,
      salidaMs: salidaMs,
      dispositivoId: fichaje.dispositivoId,
    );
    await _col(empresaId).doc(fichaje.id).update({
      'salida': FieldValue.serverTimestamp(),
      'firma_salida': firmaSalida,
    });
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // CORREGIR FICHAJE (INMUTABILIDAD)
  // ═══════════════════════════════════════════════════════════════════════════

  /// Crea un NUEVO documento de corrección.
  /// El documento original NUNCA se modifica — cumple inmutabilidad normativa.
  ///
  /// El nuevo documento tiene:
  ///   - es_correccion: true
  ///   - correccion_de: id del original
  ///   - motivo_correccion, corregido_por_uid, corregido_at
  Future<void> corregirFichaje({
    required String empresaId,
    required String fichajeOriginalId,
    required String motivo,
    required String corregidoPorUid,
    required Timestamp? nuevaEntrada,
    required Timestamp? nuevaSalida,
    required List<Pausa> nuevasPausas,
  }) async {
    if (motivo.trim().isEmpty) {
      throw Exception('El motivo de corrección es obligatorio.');
    }

    final snapOriginal =
    await _col(empresaId).doc(fichajeOriginalId).get();
    if (!snapOriginal.exists) {
      throw Exception('Fichaje original no encontrado.');
    }

    final original = snapOriginal.data()!;

    // Crear NUEVO documento — el original queda intacto
    final corrDocRef = _col(empresaId).doc();
    final empleadoId  = original['empleado_id'] as String? ?? '';
    final fechaDoc    = original['fecha'] as String? ?? '';
    final dispositivoId = original['dispositivo_id'] as String? ?? 'desconocido';
    final firmaCorr = _firmaIntegridad(
      empleadoId: empleadoId,
      fecha: fechaDoc,
      entradaMs: nuevaEntrada?.millisecondsSinceEpoch,
      dispositivoId: dispositivoId,
    );
    final firmaSalidaCorr = nuevaSalida != null
        ? _firmaIntegridadSalida(
            empleadoId: empleadoId,
            fecha: fechaDoc,
            entradaMs: nuevaEntrada?.millisecondsSinceEpoch,
            salidaMs: nuevaSalida.millisecondsSinceEpoch,
            dispositivoId: dispositivoId,
          )
        : null;
    final correccionData = {
      'empleado_id': original['empleado_id'],
      'empleado_nombre': original['empleado_nombre'],
      'fecha': original['fecha'],
      'entrada': nuevaEntrada,
      'salida': nuevaSalida,
      'pausas': nuevasPausas.map((p) => p.toMap()).toList(),
      'tipo_horas': original['tipo_horas'],
      'dispositivo_id': original['dispositivo_id'],
      'creado_at': FieldValue.serverTimestamp(),
      // ── Firma de integridad de la corrección ──────────────────────────────
      'firma_integridad': firmaCorr,
      if (firmaSalidaCorr != null) 'firma_salida': firmaSalidaCorr,
      // ── Audit trail completo ──────────────────────────────────────────────
      'es_correccion': true,
      'correccion_de': fichajeOriginalId,
      'motivo_correccion': motivo.trim(),
      'corregido_por_uid': corregidoPorUid,
      'corregido_at': FieldValue.serverTimestamp(),
    };
    await corrDocRef.set(correccionData);

    // ── audit_log subcollection en el documento ORIGINAL ─────────────────
    // Rastrea quién modificó, cuándo y por qué para cumplir RDL 8/2019
    await _col(empresaId)
        .doc(fichajeOriginalId)
        .collection('audit_log')
        .add({
      'tipo': 'correccion',
      'correccion_id': corrDocRef.id,
      'corregido_por_uid': corregidoPorUid,
      'motivo': motivo.trim(),
      'timestamp': FieldValue.serverTimestamp(),
      'dispositivo_id': original['dispositivo_id'] ?? 'desconocido',
    });

    // ── Notificación al empleado ──────────────────────────────────────────
    // Se escribe en usuarios/{empleadoId}/notificaciones para que la vea
    // en el Portal Empleado. Cumple el deber de transparencia RDL 8/2019.
    final fecha = fechaDoc;
    // No bloqueante: los empleados solo-kiosco no tienen usuarios/{id} y las
    // reglas rechazan la notificación; la corrección ya está guardada.
    if (empleadoId.isNotEmpty) {
      final fechaFmt = _formatearFechaFichaje(fecha);
      await FirebaseFirestore.instance
          .collection('usuarios')
          .doc(empleadoId)
          .collection('notificaciones')
          .add({
        'titulo':          'Corrección de fichaje',
        'cuerpo':          'Tu fichaje del $fechaFmt ha sido corregido. Motivo: ${motivo.trim()}',
        'tipo':            TipoNotificacion.fichajeCorregido.name,
        'timestamp':       FieldValue.serverTimestamp(),
        'leida':           false,
        'modulo_destino':  'fichajes',
        'entidad_id':      fichajeOriginalId,
        'empresa_id':      empresaId,
        'corregido_por_uid': corregidoPorUid,
        'motivo':          motivo.trim(),
      }).then((_) {}, onError: (_) {});
    }
  }

  /// Campo CSV entre comillas; neutraliza fórmulas (=, +, -, @) al abrir en Excel.
  static String _campoCsv(String v) {
    var t = v.replaceAll('"', '""');
    if (t.isNotEmpty && '=+-@'.contains(t[0])) t = "'$t";
    return '"$t"';
  }

  /// Formatea "yyyy-MM-dd" como "d de MMMM" (ej: "3 de octubre")
  static String _formatearFechaFichaje(String fechaStr) {
    try {
      final dt = DateTime.parse(fechaStr);
      const meses = ['', 'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio',
                     'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];
      return '${dt.day} de ${meses[dt.month]}';
    } catch (_) {
      return fechaStr;
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // STREAMS EN TIEMPO REAL
  // ═══════════════════════════════════════════════════════════════════════════

  /// Stream de todos los fichajes de hoy para el dashboard de admin.
  /// Solo devuelve documentos originales (es_correccion: false).
  /// Para mostrar la versión más reciente de un fichaje corregido, usa
  /// [obtenerFichajeEfectivo] que resuelve la corrección más reciente.
  Stream<List<Fichaje>> fichajesHoyStream(String empresaId) {
    return _col(empresaId)
        .where('fecha', isEqualTo: _hoy)
        .where('es_correccion', isEqualTo: false)
        .orderBy('creado_at', descending: false)
        .snapshots()
        .map((snap) =>
        snap.docs.map((d) => Fichaje.fromFirestore(d)).toList());
  }

  /// Stream del fichaje activo de un empleado hoy (para pantalla de empleado).
  /// T31: si hoy no hay jornada, devuelve la de ayer si sigue abierta (turno
  /// nocturno) para que se pueda fichar la salida después de medianoche.
  Stream<Fichaje?> fichajeHoyStream(String empresaId, String empleadoId) {
    return _col(empresaId)
        .where('empleado_id', isEqualTo: empleadoId)
        .where('fecha', isEqualTo: _hoy)
        .where('es_correccion', isEqualTo: false)
        .orderBy('creado_at', descending: true)
        .limit(1)
        .snapshots()
        .asyncMap((snap) async => snap.docs.isNotEmpty
            ? Fichaje.fromFirestore(snap.docs.first)
            : await _jornadaAbiertaDeAyer(empresaId, empleadoId));
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // CONSULTAS HISTÓRICAS
  // ═══════════════════════════════════════════════════════════════════════════

  /// Fichajes de un empleado en un rango de fechas.
  /// Devuelve solo originales + correcciones (para vista completa de audit trail).
  Future<List<Fichaje>> obtenerFichajesEmpleado({
    required String empresaId,
    required String empleadoId,
    required DateTime desde,
    required DateTime hasta,
  }) async {
    final snap = await _col(empresaId)
        .where('empleado_id', isEqualTo: empleadoId)
        .where('fecha',
        isGreaterThanOrEqualTo: DateFormat('yyyy-MM-dd').format(desde))
        .where('fecha',
        isLessThanOrEqualTo: DateFormat('yyyy-MM-dd').format(hasta))
        .orderBy('fecha', descending: false)
        .orderBy('creado_at', descending: false)
        .get();

    return snap.docs.map((d) => Fichaje.fromFirestore(d)).toList();
  }

  /// Devuelve el fichaje efectivo de un empleado en una fecha concreta:
  /// si tiene corrección, devuelve la corrección más reciente; si no, el original.
  Future<Fichaje?> obtenerFichajeEfectivo(
      String empresaId, String empleadoId, String fecha) async {
    // Buscar corrección más reciente
    final correccionSnap = await _col(empresaId)
        .where('empleado_id', isEqualTo: empleadoId)
        .where('fecha', isEqualTo: fecha)
        .where('es_correccion', isEqualTo: true)
        .orderBy('corregido_at', descending: true)
        .limit(1)
        .get();

    if (correccionSnap.docs.isNotEmpty) {
      return Fichaje.fromFirestore(correccionSnap.docs.first);
    }

    // Si no hay corrección, devolver el original
    final originalSnap = await _col(empresaId)
        .where('empleado_id', isEqualTo: empleadoId)
        .where('fecha', isEqualTo: fecha)
        .where('es_correccion', isEqualTo: false)
        .limit(1)
        .get();

    if (originalSnap.docs.isEmpty) return null;
    return Fichaje.fromFirestore(originalSnap.docs.first);
  }

  /// Historial de correcciones de un fichaje original.
  Future<List<Fichaje>> obtenerHistorialCorrecciones(
      String empresaId, String fichajeOriginalId) async {
    final snap = await _col(empresaId)
        .where('correccion_de', isEqualTo: fichajeOriginalId)
        .orderBy('corregido_at', descending: true)
        .get();

    return snap.docs.map((d) => Fichaje.fromFirestore(d)).toList();
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // ALERTAS
  // ═══════════════════════════════════════════════════════════════════════════

  /// Fichajes de hoy con entrada pero sin salida y más de [umbralHoras] horas.
  /// Útil para alertar al admin de posibles olvidos de fichaje.
  Future<List<Fichaje>> fichajesPendientesAlerta(
      String empresaId, {int umbralHoras = 9}) async {
    final snap = await _col(empresaId)
        .where('fecha', isEqualTo: _hoy)
        .where('es_correccion', isEqualTo: false)
        .get();

    final limite = DateTime.now().subtract(Duration(hours: umbralHoras));

    return snap.docs
        .map((d) => Fichaje.fromFirestore(d))
        .where((f) =>
    f.salida == null &&
        f.entrada != null &&
        f.entrada!.toDate().isBefore(limite))
        .toList();
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // RESUMEN
  // ═══════════════════════════════════════════════════════════════════════════

  /// Calcula el resumen de una semana para un empleado.
  /// [semana] puede ser cualquier día — se extrae el lunes de esa semana.
  Future<List<ResumenDiaFichaje>> resumenSemanal({
    required String empresaId,
    required String empleadoId,
    required DateTime semana,
  }) async {
    final lunes = semana.subtract(Duration(days: semana.weekday - 1));
    final domingo = lunes.add(const Duration(days: 6));

    final fichajes = await obtenerFichajesEmpleado(
      empresaId: empresaId,
      empleadoId: empleadoId,
      desde: lunes,
      hasta: domingo,
    );

    // Quedarse con el fichaje efectivo por día (corrección > original)
    final Map<String, Fichaje> porFecha = {};
    for (final f in fichajes) {
      final clave = f.fecha;
      final actual = porFecha[clave];
      if (actual == null) {
        porFecha[clave] = f;
      } else if (f.esCorreccion && !actual.esCorreccion) {
        porFecha[clave] = f;
      } else if (f.esCorreccion && actual.esCorreccion) {
        // Múltiples correcciones — quedarse con la más reciente
        final fAt = f.corregidoAt;
        final aAt = actual.corregidoAt;
        if (fAt != null && aAt != null && fAt.compareTo(aAt) > 0) {
          porFecha[clave] = f;
        }
      }
    }

    final List<ResumenDiaFichaje> resultado = [];
    for (int i = 0; i < 7; i++) {
      final dia = lunes.add(Duration(days: i));
      final key = DateFormat('yyyy-MM-dd').format(dia);
      final f = porFecha[key];
      if (f != null) {
        resultado.add(ResumenDiaFichaje.desdeFFichaje(f));
      } else {
        resultado.add(ResumenDiaFichaje(
          fecha: dia,
          empleadoId: empleadoId,
          empleadoNombre: '',
        ));
      }
    }
    return resultado;
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // EXPORTACIÓN CSV
  // ═══════════════════════════════════════════════════════════════════════════

  /// Genera un CSV con el formato requerido por la Inspección de Trabajo.
  /// Incluye datos de empresa, encabezado y una fila por jornada.
  /// Solo incluye el fichaje efectivo de cada día (corrección si existe).
  Future<String> exportarCsvInspeccion({
    required String empresaId,
    required DateTime desde,
    required DateTime hasta,
    String? empleadoId,
    Map<String, dynamic> datosEmpresa = const {},
  }) async {
    final fmtFecha = DateFormat('dd/MM/yyyy');
    final fmtHora = DateFormat('HH:mm:ss');
    final fmtDia = DateFormat('EEEE', 'es_ES');

    final snap = await _col(empresaId)
        .where('fecha',
        isGreaterThanOrEqualTo: DateFormat('yyyy-MM-dd').format(desde))
        .where('fecha',
        isLessThanOrEqualTo: DateFormat('yyyy-MM-dd').format(hasta))
        .orderBy('fecha', descending: false)
        .orderBy('creado_at', descending: false)
        .get();

    var todos = snap.docs.map((d) => Fichaje.fromFirestore(d)).toList();

    if (empleadoId != null) {
      todos = todos.where((f) => f.empleadoId == empleadoId).toList();
    }

    // Resolver fichaje efectivo por empleado+fecha
    final Map<String, Fichaje> efectivos = {};
    for (final f in todos) {
      final key = '${f.empleadoId}_${f.fecha}';
      final actual = efectivos[key];
      if (actual == null) {
        efectivos[key] = f;
      } else if (f.esCorreccion && !actual.esCorreccion) {
        efectivos[key] = f;
      } else if (f.esCorreccion &&
          actual.esCorreccion &&
          f.corregidoAt != null &&
          actual.corregidoAt != null &&
          f.corregidoAt!.compareTo(actual.corregidoAt!) > 0) {
        efectivos[key] = f;
      }
    }

    final nombreEmpresa = datosEmpresa['nombre'] as String? ?? 'Empresa';
    final cif = datosEmpresa['cif'] as String? ?? '';
    final email = datosEmpresa['email'] as String? ?? '';
    final telefono = datosEmpresa['telefono'] as String? ?? '';

    final buf = StringBuffer();
    buf.writeln(
        'Empresa: $nombreEmpresa | CIF: $cif | Email: $email | Telefono: $telefono');
    buf.writeln(
        'Periodo: ${fmtFecha.format(desde)} - ${fmtFecha.format(hasta)}');
    buf.writeln();
    buf.writeln(
        'Empleado,Fecha,Dia semana,Hora entrada,Hora salida,'
            'Horas brutas,Min. pausa,Horas netas,Horas extra,'
            'Tipo horas,Dispositivo,Corregido,Motivo correccion');

    final ordenados = efectivos.values.toList()
      ..sort((a, b) {
        final cmp = a.empleadoNombre.compareTo(b.empleadoNombre);
        return cmp != 0 ? cmp : a.fecha.compareTo(b.fecha);
      });

    for (final f in ordenados) {
      final res = ResumenDiaFichaje.desdeFFichaje(f);
      final entradaStr =
      f.entrada != null ? fmtHora.format(f.entrada!.toDate()) : '';
      final salidaStr =
      f.salida != null ? fmtHora.format(f.salida!.toDate()) : '';
      final fecha = DateTime.parse(f.fecha);
      final diaSemana = fmtDia.format(fecha);
      final corregido = f.esCorreccion ? 'Si' : 'No';
      final motivo = f.motivoCorreccion ?? '';

      // T31: campos entre comillas (un nombre o motivo con comas rompía columnas).
      buf.writeln([
        f.empleadoNombre,
        fmtFecha.format(fecha),
        diaSemana,
        entradaStr,
        salidaStr,
        res.horasBrutas.toStringAsFixed(2),
        '${res.minutosPausa}',
        res.horasNetas.toStringAsFixed(2),
        res.horasExtra.toStringAsFixed(2),
        f.tipoHoras.name,
        f.dispositivoId,
        corregido,
        motivo,
      ].map(_campoCsv).join(','));
    }

    return buf.toString();
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // GESTIÓN DE EMPLEADOS (PIN)
  // ═══════════════════════════════════════════════════════════════════════════

  Stream<List<EmpleadoFichaje>> empleadosStream(String empresaId) =>
      _empleados(empresaId)
          .orderBy('nombre')
          .snapshots()
          .map((s) => s.docs.map(EmpleadoFichaje.fromFirestore).toList());

  Future<void> crearEmpleado({
    required String empresaId,
    required String nombre,
    required String pin,
  }) async {
    if (await _pinEnUso(empresaId, pin)) throw Exception('Ese PIN ya está en uso.');
    final ref = _empleados(empresaId).doc();
    await ref.set({
      'nombre': nombre.trim(),
      'pin_hash': hashPin(empresaId, ref.id, pin),
      'empresa_id': empresaId,
      'activo': true,
      'creado_at': FieldValue.serverTimestamp(),
    });
  }

  /// Crea o actualiza el acceso de fichaje para un empleado existente del módulo
  /// de RRHH. Usa el mismo UID que el documento `usuarios/{uid}` para mantener
  /// la coherencia entre módulos.
  Future<void> configurarPINEmpleado({
    required String empresaId,
    required String uid,
    required String nombre,
    required String pin,
    int jornadaDiaria = 480,
    String? horarioEntrada,
    String? horarioSalida,
    List<bool>? diasLaborables,
  }) async {
    // pin vacío = mantener el PIN actual (no se puede mostrar: está como hash).
    if (pin.isNotEmpty && await _pinEnUso(empresaId, pin, exceptoUid: uid)) {
      throw Exception('Ese PIN ya está en uso por otro empleado.');
    }
    await _empleados(empresaId).doc(uid).set({
      'nombre': nombre.trim(),
      if (pin.isNotEmpty) 'pin_hash': hashPin(empresaId, uid, pin),
      if (pin.isNotEmpty) 'pin': FieldValue.delete(),
      'empresa_id': empresaId,
      'activo': true,
      'jornada_diaria': jornadaDiaria,
      if (horarioEntrada != null) 'horario_entrada': horarioEntrada,
      if (horarioSalida != null) 'horario_salida': horarioSalida,
      if (diasLaborables != null) 'dias_laborables': diasLaborables,
      'actualizado_at': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  /// Crea un empleado sin cuenta de app (solo kiosk con PIN).
  /// Usa un documento auto-generado porque no hay UID de Firebase Auth.
  Future<String> crearEmpleadoExterno({
    required String empresaId,
    required String nombre,
    required String pin,
    int jornadaDiaria = 480,
  }) async {
    if (await _pinEnUso(empresaId, pin)) {
      throw Exception('Ese PIN ya está en uso por otro empleado.');
    }
    final ref = _empleados(empresaId).doc();
    await ref.set({
      'nombre': nombre.trim(),
      'pin_hash': hashPin(empresaId, ref.id, pin),
      'empresa_id': empresaId,
      'activo': true,
      'jornada_diaria': jornadaDiaria,
      'sin_cuenta_app': true,
      'creado_at': FieldValue.serverTimestamp(),
    });
    return ref.id;
  }

  Future<void> actualizarEmpleado({
    required String empresaId,
    required String uid,
    String? nombre,
    String? pin,
    bool? activo,
    int? jornadaDiaria,
  }) async {
    if (pin != null && await _pinEnUso(empresaId, pin, exceptoUid: uid)) {
      throw Exception('Ese PIN ya está en uso.');
    }
    final data = <String, dynamic>{};
    if (nombre != null) data['nombre'] = nombre.trim();
    if (pin != null) {
      data['pin_hash'] = hashPin(empresaId, uid, pin);
      data['pin'] = FieldValue.delete();
    }
    if (activo != null) data['activo'] = activo;
    if (jornadaDiaria != null) data['jornada_diaria'] = jornadaDiaria;
    await _empleados(empresaId).doc(uid).update(data);
  }

  Future<List<Fichaje>> fichajesMes({
    required String empresaId,
    required DateTime mes,
  }) async {
    final desde = DateTime(mes.year, mes.month, 1);
    final hasta = DateTime(mes.year, mes.month + 1, 0);
    final snap = await _col(empresaId)
        .where('fecha',
            isGreaterThanOrEqualTo: DateFormat('yyyy-MM-dd').format(desde))
        .where('fecha',
            isLessThanOrEqualTo: DateFormat('yyyy-MM-dd').format(hasta))
        .orderBy('fecha')
        .orderBy('creado_at')
        .get();
    return snap.docs.map(Fichaje.fromFirestore).toList();
  }
}