import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

/// Empleado que está cobrando en esta pantalla del TPV.
class OperadorTpv {
  final String uid;
  final String nombre;
  const OperadorTpv({required this.uid, required this.nombre});
}

/// Empleado con PIN de cobro configurado (de empresas/{id}/pines_tpv).
class EmpleadoConPin {
  final String uid;
  final String nombre;
  final String hash;
  const EmpleadoConPin({required this.uid, required this.nombre, required this.hash});
}

enum ResultadoPin { correcto, incorrecto, bloqueado }

/// PIN de cobro del TPV.
///
/// El encargado abre la pantalla con su cuenta; los empleados cobran en ella
/// identificándose con su PIN, y cada venta queda a su nombre
/// (`camarero_uid`). En Firestore solo se guarda el hash del PIN
/// (`empresas/{id}/pines_tpv/{uid}`): lo puede leer la pantalla del TPV para
/// validar sin conexión, pero no los demás empleados.
class OperadorTpvService extends ChangeNotifier {
  OperadorTpvService._();
  static final OperadorTpvService instancia = OperadorTpvService._();

  static const maxIntentos = 5;
  static const bloqueo = Duration(seconds: 60);

  OperadorTpv? _operador;
  int _fallos = 0;
  DateTime? _bloqueadoHasta;

  /// Quien cobra ahora; null = el titular de la sesión (el encargado).
  OperadorTpv? get operador => _operador;

  /// uid que se guarda en las ventas: el empleado identificado con PIN o,
  /// si no hay ninguno, la cuenta con la que se abrió el TPV.
  String get uidCobro => _operador?.uid ?? FirebaseAuth.instance.currentUser?.uid ?? '';

  DateTime? get bloqueadoHasta => _bloqueadoHasta;

  /// Hash del PIN, ligado a la empresa y al empleado (el mismo PIN de dos
  /// empleados da hashes distintos).
  static String hashPin({
    required String empresaId,
    required String uid,
    required String pin,
  }) =>
      sha256.convert(utf8.encode('fluix-tpv:$empresaId:$uid:$pin')).toString();

  /// 4 a 6 cifras.
  static bool pinValido(String pin) => RegExp(r'^\d{4,6}$').hasMatch(pin);

  static CollectionReference<Map<String, dynamic>> _col(String empresaId) =>
      FirebaseFirestore.instance.collection('empresas').doc(empresaId).collection('pines_tpv');

  /// Guarda el PIN de cobro de un empleado (el propio empleado, o el titular
  /// o encargado para su equipo).
  static Future<void> fijarPin({
    required String empresaId,
    required String uid,
    required String nombre,
    required String pin,
  }) async {
    if (!pinValido(pin)) throw ArgumentError('El PIN debe tener entre 4 y 6 cifras.');
    await _col(empresaId).doc(uid).set({
      'hash': hashPin(empresaId: empresaId, uid: uid, pin: pin),
      'nombre': nombre,
      'actualizado': FieldValue.serverTimestamp(),
    });
  }

  static Future<void> quitarPin({required String empresaId, required String uid}) =>
      _col(empresaId).doc(uid).delete();

  /// Empleados con PIN (solo lo puede leer el titular o el encargado).
  static Stream<List<EmpleadoConPin>> empleadosConPin(String empresaId) =>
      _col(empresaId).snapshots().map((s) => s.docs
          .map((d) => EmpleadoConPin(
                uid: d.id,
                nombre: (d.data()['nombre'] ?? '').toString(),
                hash: (d.data()['hash'] ?? '').toString(),
              ))
          .where((e) => e.hash.isNotEmpty)
          .toList()
        ..sort((a, b) => a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase())));

  /// Comprueba el PIN; si es correcto, ese empleado pasa a cobrar.
  /// Tras [maxIntentos] fallos seguidos se bloquea [bloqueo].
  ResultadoPin identificar({
    required String empresaId,
    required EmpleadoConPin empleado,
    required String pin,
    DateTime? ahora,
  }) {
    final t = ahora ?? DateTime.now();
    if (_bloqueadoHasta != null && t.isBefore(_bloqueadoHasta!)) return ResultadoPin.bloqueado;
    final ok = hashPin(empresaId: empresaId, uid: empleado.uid, pin: pin) == empleado.hash;
    if (!ok) {
      _fallos++;
      if (_fallos >= maxIntentos) {
        _bloqueadoHasta = t.add(bloqueo);
        _fallos = 0;
        notifyListeners();
        return ResultadoPin.bloqueado;
      }
      return ResultadoPin.incorrecto;
    }
    _fallos = 0;
    _bloqueadoHasta = null;
    _operador = OperadorTpv(uid: empleado.uid, nombre: empleado.nombre);
    notifyListeners();
    return ResultadoPin.correcto;
  }

  /// Vuelve a cobrar la cuenta que abrió el TPV (al bloquear o salir).
  void soltar() {
    if (_operador == null) return;
    _operador = null;
    notifyListeners();
  }

  @visibleForTesting
  void reiniciarParaTests() {
    _operador = null;
    _fallos = 0;
    _bloqueadoHasta = null;
  }
}
