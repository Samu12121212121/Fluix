import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Cobro a medida (Fase 2 de la hoja de ruta, sección 19 de
/// `docs/ARQUITECTURA_FLUIX.md`).
///
/// No hay precios fijos: cada empresa tiene un presupuesto acordado. Todo lo
/// escribe la plataforma desde Gestión de cuentas (las reglas de Firestore solo
/// le dejan a ella tocar `suscripcion` y `pagos`).
///
/// Modelo en `empresas/{id}/suscripcion/actual`:
///   estado            PENDIENTE | ACTIVA | SUSPENDIDA | VENCIDA
///   fecha_fin         «pagado hasta»
///   precio_acordado   importe por periodo
///   periodicidad      mensual | trimestral | semestral | anual | puntual
///   notas_presupuesto texto libre
///   modulos_override  única fuente de módulos permitidos
class CobroMedidaService {
  CobroMedidaService._();

  static const estadoPendiente = 'PENDIENTE';
  static const estadoActiva = 'ACTIVA';
  static const estadoSuspendida = 'SUSPENDIDA';
  static const estadoVencida = 'VENCIDA';

  /// Periodicidad → meses que cubre cada pago (0 = pago puntual, fecha manual).
  static const Map<String, int> mesesPorPeriodicidad = {
    'mensual': 1,
    'trimestral': 3,
    'semestral': 6,
    'anual': 12,
    'puntual': 0,
  };

  static const metodosPago = [
    'transferencia',
    'efectivo',
    'bizum',
    'tarjeta',
    'domiciliación',
    'otro',
  ];

  static final _db = FirebaseFirestore.instance;

  static DocumentReference<Map<String, dynamic>> _suscripcion(String empresaId) =>
      _db.collection('empresas').doc(empresaId).collection('suscripcion').doc('actual');

  /// Pagos de una empresa, del más reciente al más antiguo.
  static Stream<QuerySnapshot<Map<String, dynamic>>> pagos(String empresaId) => _db
      .collection('empresas')
      .doc(empresaId)
      .collection('pagos')
      .orderBy('fecha', descending: true)
      .snapshots();

  // ── Cálculos puros (probados en test/cobro_medida_service_test.dart) ───────

  /// Suma [meses] a [fecha] sin desbordar el mes (31 ene + 1 mes = 28/29 feb).
  static DateTime sumarMeses(DateTime fecha, int meses) {
    final total = fecha.month - 1 + meses;
    final anio = fecha.year + total ~/ 12;
    final mes = total % 12 + 1;
    final ultimoDia = DateTime(anio, mes + 1, 0).day;
    return DateTime(anio, mes, fecha.day > ultimoDia ? ultimoDia : fecha.day);
  }

  /// Nueva fecha de «pagado hasta»: se extiende desde la fecha actual si aún no
  /// ha vencido, o desde hoy si ya venció o no había fecha. Devuelve `null` para
  /// periodicidad `puntual` (hay que indicar la fecha a mano).
  static DateTime? calcularNuevaFechaFin({
    required String periodicidad,
    DateTime? fechaFinActual,
    DateTime? ahora,
    int periodos = 1,
  }) {
    final meses = mesesPorPeriodicidad[periodicidad] ?? 0;
    if (meses == 0) return null;
    final hoy = ahora ?? DateTime.now();
    final base = (fechaFinActual != null && fechaFinActual.isAfter(hoy))
        ? fechaFinActual
        : DateTime(hoy.year, hoy.month, hoy.day);
    return sumarMeses(base, meses * periodos);
  }

  /// Importe equivalente por mes (para MRR). 0 si es puntual o no hay precio.
  static double precioMensual(double? precioAcordado, String? periodicidad) {
    final meses = mesesPorPeriodicidad[periodicidad ?? 'mensual'] ?? 0;
    if (precioAcordado == null || precioAcordado <= 0 || meses == 0) return 0;
    return precioAcordado / meses;
  }

  /// Estado al reactivar una empresa suspendida.
  static String estadoAlReactivar(DateTime? fechaFin, {DateTime? ahora}) {
    if (fechaFin == null) return estadoPendiente;
    return fechaFin.isAfter(ahora ?? DateTime.now()) ? estadoActiva : estadoVencida;
  }

  // ── Escrituras (solo plataforma, lo exigen las reglas) ─────────────────────

  /// Registra un pago y extiende «pagado hasta». Si la empresa está suspendida
  /// el pago se anota y la fecha se extiende, pero sigue suspendida hasta que
  /// la plataforma la reactive.
  static Future<DateTime> registrarPago({
    required String empresaId,
    required DateTime fecha,
    required double importe,
    required String metodo,
    required String concepto,
    required DateTime pagadoHasta,
  }) async {
    final ref = _suscripcion(empresaId);
    final snap = await ref.get();
    final data = snap.data() ?? <String, dynamic>{};
    final anterior = (data['fecha_fin'] as Timestamp?)?.toDate();
    final estadoActual = data['estado'] as String? ?? estadoPendiente;

    final batch = _db.batch();
    batch.set(_db.collection('empresas').doc(empresaId).collection('pagos').doc(), {
      'fecha': Timestamp.fromDate(fecha),
      'importe': importe,
      'metodo': metodo,
      'concepto': concepto,
      'fecha_fin_anterior': anterior == null ? null : Timestamp.fromDate(anterior),
      'fecha_fin_nueva': Timestamp.fromDate(pagadoHasta),
      'registrado_por': FirebaseAuth.instance.currentUser?.uid,
      'creado': FieldValue.serverTimestamp(),
    });
    batch.set(
      ref,
      {
        'fecha_fin': Timestamp.fromDate(pagadoHasta),
        'estado': estadoActual == estadoSuspendida ? estadoSuspendida : estadoActiva,
        'fecha_ultimo_pago': Timestamp.fromDate(fecha),
        // Reinicia los avisos del cron `verificarSuscripciones`.
        'aviso_enviado': false,
        'aviso_gracia_enviado': false,
        'fecha_vencimiento_real': FieldValue.delete(),
        'fecha_actualizacion': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
    await batch.commit();
    return pagadoHasta;
  }

  static Future<void> suspender(String empresaId, {String motivo = ''}) =>
      _suscripcion(empresaId).set({
        'estado': estadoSuspendida,
        'motivo_suspension': motivo,
        'fecha_suspension': FieldValue.serverTimestamp(),
        'fecha_actualizacion': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

  /// Reactiva una empresa suspendida y devuelve el estado resultante.
  static Future<String> reactivar(String empresaId) async {
    final ref = _suscripcion(empresaId);
    final snap = await ref.get();
    final fin = (snap.data()?['fecha_fin'] as Timestamp?)?.toDate();
    final estado = estadoAlReactivar(fin);
    await ref.set({
      'estado': estado,
      'motivo_suspension': FieldValue.delete(),
      'fecha_actualizacion': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    return estado;
  }

  /// Guarda el presupuesto acordado. Retira el antiguo `precio_manual`.
  static Future<void> guardarPresupuesto(
    String empresaId, {
    required double? precioAcordado,
    required String periodicidad,
    required String notas,
    int? tpvPantallas,
  }) =>
      _suscripcion(empresaId).set({
        'precio_acordado': precioAcordado,
        'periodicidad': periodicidad,
        'notas_presupuesto': notas,
        // Licencia del TPV por pantallas abiertas a la vez (presupuesto a medida).
        'tpv_pantallas': tpvPantallas == null
            ? FieldValue.delete()
            : (tpvPantallas < 0 ? 0 : tpvPantallas),
        'precio_manual': FieldValue.delete(),
        'fecha_actualizacion': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

  /// Módulos permitidos de la empresa: única fuente (`modulos_override`).
  static Future<void> guardarModulos(String empresaId, Iterable<String> modulos) =>
      _suscripcion(empresaId).set({
        'modulos_override': modulos.toList(),
        'fecha_actualizacion': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

  // ── Cloud Functions (solo plataforma) ──────────────────────────────────────

  static final _fn = FirebaseFunctions.instanceFor(region: 'europe-west1');

  /// Busca un perfil registrado por correo. Devuelve `null` si no existe.
  static Future<Map<String, dynamic>?> buscarClientePorCorreo(String correo) async {
    final r = await _fn.httpsCallable('buscarClientePorCorreo').call({'correo': correo});
    final data = Map<String, dynamic>.from(r.data as Map);
    return data['encontrado'] == true ? data : null;
  }

  /// Asocia un cliente registrado a una empresa con rol `admin` o `staff`.
  static Future<void> asociarClienteAEmpresa({
    required String uid,
    required String empresaId,
    required String rol,
  }) =>
      _fn.httpsCallable('asociarClienteAEmpresa').call({
        'uid': uid,
        'empresaId': empresaId,
        'rol': rol,
      });
}
