// Licencia del TPV por pantallas y PIN de cobro de los empleados.
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:planeag_flutter/services/tpv/operador_tpv_service.dart';
import 'package:planeag_flutter/services/tpv/pantalla_tpv_service.dart';
import 'package:planeag_flutter/services/suscripcion_service.dart';

void main() {
  group('PIN de cobro', () {
    final svc = OperadorTpvService.instancia;
    setUp(svc.reiniciarParaTests);

    EmpleadoConPin empleado(String uid, String pin) => EmpleadoConPin(
          uid: uid,
          nombre: 'Emp $uid',
          hash: OperadorTpvService.hashPin(empresaId: 'A', uid: uid, pin: pin),
        );

    test('el hash es de 64 caracteres y depende de empresa y empleado', () {
      final h1 = OperadorTpvService.hashPin(empresaId: 'A', uid: 'u1', pin: '1234');
      final h2 = OperadorTpvService.hashPin(empresaId: 'A', uid: 'u2', pin: '1234');
      final h3 = OperadorTpvService.hashPin(empresaId: 'B', uid: 'u1', pin: '1234');
      expect(h1.length, 64);
      expect(h1, isNot(h2));
      expect(h1, isNot(h3));
      expect(h1, isNot(contains('1234')));
    });

    test('PIN válido: de 4 a 6 cifras', () {
      expect(OperadorTpvService.pinValido('1234'), isTrue);
      expect(OperadorTpvService.pinValido('123456'), isTrue);
      expect(OperadorTpvService.pinValido('123'), isFalse);
      expect(OperadorTpvService.pinValido('1234567'), isFalse);
      expect(OperadorTpvService.pinValido('12a4'), isFalse);
    });

    test('PIN correcto: ese empleado pasa a cobrar; soltar vuelve al encargado', () {
      final e = empleado('u1', '4321');
      expect(svc.identificar(empresaId: 'A', empleado: e, pin: '4321'), ResultadoPin.correcto);
      expect(svc.operador?.uid, 'u1');
      expect(svc.operador?.nombre, 'Emp u1');
      svc.soltar();
      expect(svc.operador, isNull);
    });

    test('PIN de otro empleado no sirve', () {
      final e = empleado('u1', '4321');
      expect(svc.identificar(empresaId: 'A', empleado: e, pin: '1111'), ResultadoPin.incorrecto);
      expect(svc.operador, isNull);
    });

    test('5 fallos seguidos bloquean un minuto, incluso con el PIN bueno', () {
      final e = empleado('u1', '4321');
      final t = DateTime(2026, 12, 3, 20);
      for (var i = 0; i < OperadorTpvService.maxIntentos - 1; i++) {
        expect(svc.identificar(empresaId: 'A', empleado: e, pin: '0000', ahora: t),
            ResultadoPin.incorrecto);
      }
      expect(svc.identificar(empresaId: 'A', empleado: e, pin: '0000', ahora: t),
          ResultadoPin.bloqueado);
      expect(svc.identificar(empresaId: 'A', empleado: e, pin: '4321', ahora: t),
          ResultadoPin.bloqueado);
      final despues = t.add(OperadorTpvService.bloqueo + const Duration(seconds: 1));
      expect(svc.identificar(empresaId: 'A', empleado: e, pin: '4321', ahora: despues),
          ResultadoPin.correcto);
    });
  });

  group('pantallas del TPV', () {
    test('el id de pantalla es válido para el servidor', () {
      final id = PantallaTpvService.generarPantallaId(Random(1));
      expect(id.length, 20);
      expect(PantallaTpvService.pantallaIdValido(id), isTrue);
      expect(PantallaTpvService.pantallaIdValido('corto'), isFalse);
      expect(PantallaTpvService.pantallaIdValido('../x/y/zzzzzz'), isFalse);
    });

    test('lee la respuesta de «todas las pantallas en uso»', () {
      final e = EstadoPantallaTpv.desdeMapa({
        'ok': false,
        'motivo': 'limite',
        'limite': 2,
        'abiertas': [
          {'id': 'p1', 'usuario': 'Ana', 'dispositivo': 'Android', 'ultimoLatido': '2026-12-03T19:59:00.000Z'},
          {'id': 'p2', 'usuario': 'Luis', 'dispositivo': 'Windows', 'ultimoLatido': null},
        ],
      });
      expect(e.ok, isFalse);
      expect(e.motivo, 'limite');
      expect(e.limite, 2);
      expect(e.abiertas.map((p) => p.usuario), ['Ana', 'Luis']);
      expect(e.abiertas.first.ultimoLatido, isNotNull);
      expect(e.abiertas.last.ultimoLatido, isNull);
    });

    test('lee la respuesta de plaza concedida', () {
      final e = EstadoPantallaTpv.desdeMapa({'ok': true, 'limite': 3, 'ocupadas': 2});
      expect(e.ok, isTrue);
      expect(e.ocupadas, 2);
      expect(e.sinConexion, isFalse);
    });
  });

  group('módulo TPV según tpv_pantallas', () {
    Map<String, dynamic> base([Map<String, dynamic> extra = const {}]) =>
        {'estado': 'ACTIVA', 'modulos_override': ['reservas', 'clientes'], ...extra};

    test('con pantallas contratadas aparece el TPV', () {
      final d = DatosSuscripcion.fromMap(base({'tpv_pantallas': 3}));
      expect(d.tpvPantallas, 3);
      expect(d.modulosActivos, contains('tpv'));
    });

    test('0 pantallas quita el TPV aunque viniera en los módulos', () {
      final d = DatosSuscripcion.fromMap({
        'estado': 'ACTIVA', 'modulos_override': ['reservas', 'tpv'], 'tpv_pantallas': 0,
      });
      expect(d.modulosActivos, isNot(contains('tpv')));
    });

    test('sin número fijado se respeta el sistema antiguo', () {
      final d = DatosSuscripcion.fromMap({'estado': 'ACTIVA', 'modulos_override': ['tpv']});
      expect(d.tpvPantallas, isNull);
      expect(d.modulosActivos, contains('tpv'));
    });
  });
}
