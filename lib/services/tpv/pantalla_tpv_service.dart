import 'dart:async';
import 'dart:math';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Resultado de pedir (o renovar) la plaza de esta pantalla del TPV.
class EstadoPantallaTpv {
  /// La pantalla puede usar el TPV.
  final bool ok;

  /// Por qué no: `limite` (todas las pantallas ocupadas), `sin_licencia`
  /// (la empresa no tiene TPV contratado) o `cerrada` (otra pantalla la
  /// cerró a distancia). Vacío si [ok].
  final String motivo;

  /// Pantallas contratadas.
  final int limite;

  /// Pantallas abiertas ahora (con esta).
  final int ocupadas;

  /// Si [motivo] es `limite`: quién tiene abiertas las demás.
  final List<PantallaAbiertaTpv> abiertas;

  /// La comprobación no llegó al servidor (sin conexión): se deja usar el TPV
  /// y se reintenta en el siguiente latido.
  final bool sinConexion;

  const EstadoPantallaTpv({
    required this.ok,
    this.motivo = '',
    this.limite = 0,
    this.ocupadas = 0,
    this.abiertas = const [],
    this.sinConexion = false,
  });

  factory EstadoPantallaTpv.desdeMapa(Map<String, dynamic> m) => EstadoPantallaTpv(
        ok: m['ok'] == true,
        motivo: (m['motivo'] ?? '').toString(),
        limite: (m['limite'] as num?)?.toInt() ?? 0,
        ocupadas: (m['ocupadas'] as num?)?.toInt() ?? 0,
        abiertas: ((m['abiertas'] as List?) ?? const [])
            .whereType<Map>()
            .map((x) => PantallaAbiertaTpv.desdeMapa(Map<String, dynamic>.from(x)))
            .toList(),
      );
}

class PantallaAbiertaTpv {
  final String id;
  final String usuario;
  final String dispositivo;
  final DateTime? ultimoLatido;

  const PantallaAbiertaTpv({
    required this.id,
    this.usuario = '',
    this.dispositivo = '',
    this.ultimoLatido,
  });

  factory PantallaAbiertaTpv.desdeMapa(Map<String, dynamic> m) => PantallaAbiertaTpv(
        id: (m['id'] ?? '').toString(),
        usuario: (m['usuario'] ?? '').toString(),
        dispositivo: (m['dispositivo'] ?? '').toString(),
        ultimoLatido: DateTime.tryParse((m['ultimoLatido'] ?? '').toString()),
      );
}

/// Licencia del TPV por pantallas abiertas a la vez.
///
/// Cada instalación de la app tiene un id de pantalla fijo (se guarda en el
/// dispositivo). Al abrir el TPV se pide plaza al servidor
/// (`abrirPantallaTpv`); mientras está abierto se manda un latido cada
/// minuto; al salir se libera. Si una pantalla deja de mandar latidos, el
/// servidor libera su plaza a los 3 minutos.
class PantallaTpvService {
  PantallaTpvService({FirebaseFunctions? functions}) : _functions = functions;

  final FirebaseFunctions? _functions;
  late final FirebaseFunctions _fn =
      _functions ?? FirebaseFunctions.instanceFor(region: 'europe-west1');

  static const intervaloLatido = Duration(seconds: 60);
  static const _clavePantallaId = 'tpv_pantalla_id';

  static String? _pantallaIdCache;

  /// Id fijo de esta instalación (8–64 caracteres `[A-Za-z0-9_-]`).
  static Future<String> pantallaId() async {
    if (_pantallaIdCache != null) return _pantallaIdCache!;
    final prefs = await SharedPreferences.getInstance();
    var id = prefs.getString(_clavePantallaId);
    if (id == null || !pantallaIdValido(id)) {
      id = generarPantallaId();
      await prefs.setString(_clavePantallaId, id);
    }
    return _pantallaIdCache = id;
  }

  @visibleForTesting
  static String generarPantallaId([Random? rnd]) {
    const abc = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
    final r = rnd ?? Random.secure();
    return List.generate(20, (_) => abc[r.nextInt(abc.length)]).join();
  }

  static bool pantallaIdValido(String id) => RegExp(r'^[A-Za-z0-9_-]{8,64}$').hasMatch(id);

  /// Nombre legible del dispositivo para la lista «pantallas abiertas».
  static String nombreDispositivo() {
    if (kIsWeb) return 'Navegador';
    switch (defaultTargetPlatform) {
      case TargetPlatform.android: return 'Android';
      case TargetPlatform.iOS:     return 'iPhone / iPad';
      case TargetPlatform.windows: return 'Windows';
      case TargetPlatform.macOS:   return 'Mac';
      case TargetPlatform.linux:   return 'Linux';
      default:                     return 'Dispositivo';
    }
  }

  Future<Map<String, dynamic>> _datos(String empresaId) async => {
        'empresaId': empresaId,
        'pantallaId': await pantallaId(),
        'dispositivo': nombreDispositivo(),
      };

  Future<EstadoPantallaTpv> _llamar(String funcion, String empresaId) async {
    try {
      final r = await _fn.httpsCallable(funcion).call(await _datos(empresaId));
      return EstadoPantallaTpv.desdeMapa(Map<String, dynamic>.from(r.data as Map));
    } on FirebaseFunctionsException catch (e) {
      if (e.code == 'permission-denied') {
        return const EstadoPantallaTpv(ok: false, motivo: 'sin_permiso');
      }
      if (e.code == 'unavailable' || e.code == 'deadline-exceeded' || e.code == 'internal') {
        return const EstadoPantallaTpv(ok: true, sinConexion: true);
      }
      rethrow;
    } catch (e) {
      // Sin red u otro fallo de transporte: no se bloquea un TPV en marcha.
      debugPrint('PantallaTpvService.$funcion: $e');
      return const EstadoPantallaTpv(ok: true, sinConexion: true);
    }
  }

  /// Pide plaza para esta pantalla (también reabre una cerrada a distancia).
  Future<EstadoPantallaTpv> abrir(String empresaId) => _llamar('abrirPantallaTpv', empresaId);

  /// Renueva la plaza. Devuelve `ok: false, motivo: cerrada` si la cerraron.
  Future<EstadoPantallaTpv> latido(String empresaId) => _llamar('latidoPantallaTpv', empresaId);

  /// Libera la plaza al salir del TPV (sin esperar respuesta si no hay red).
  Future<void> cerrar(String empresaId) async {
    try {
      await _fn.httpsCallable('cerrarPantallaTpv').call(await _datos(empresaId));
    } catch (e) {
      debugPrint('PantallaTpvService.cerrar: $e');
    }
  }

  /// Cierra todas las demás pantallas (titular o encargado).
  Future<int> cerrarOtras(String empresaId) async {
    final r = await _fn.httpsCallable('cerrarOtrasPantallasTpv').call(await _datos(empresaId));
    return ((r.data as Map?)?['cerradas'] as num?)?.toInt() ?? 0;
  }
}
