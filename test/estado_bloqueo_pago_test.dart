import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planeag_flutter/services/suscripcion_service.dart';

void main() {
  final ahora = DateTime(2026, 12, 10);
  Map<String, dynamic> susc(String estado, DateTime? fin, {bool demo = false}) => {
        'estado': estado,
        if (fin != null) 'fecha_fin': Timestamp.fromDate(fin),
        if (demo) 'es_demo': true,
      };

  group('bloqueo apagado (comportamiento de siempre)', () {
    String? r(Map<String, dynamic>? s) =>
        estadoBloqueoPago(s, bloqueoActivo: false, ahora: ahora);

    test('sin suscripción entra', () => expect(r(null), isNull));
    test('PENDIENTE entra', () => expect(r(susc('PENDIENTE', null)), isNull));
    test('VENCIDA y SUSPENDIDA se bloquean', () {
      expect(r(susc('VENCIDA', DateTime(2026, 12, 1))), 'VENCIDA');
      expect(r(susc('SUSPENDIDA', null)), 'SUSPENDIDA');
    });
    test('ACTIVA con más de 7 días de retraso se bloquea', () {
      expect(r(susc('ACTIVA', DateTime(2026, 12, 1))), 'VENCIDA');
      expect(r(susc('ACTIVA', DateTime(2026, 12, 5))), isNull);
    });
  });

  group('bloqueo encendido', () {
    String? r(Map<String, dynamic>? s, {bool plataforma = false}) => estadoBloqueoPago(
        s, bloqueoActivo: true, esPlataforma: plataforma, ahora: ahora);

    test('sin suscripción = PENDIENTE', () => expect(r(null), 'PENDIENTE'));
    test('PENDIENTE sin fecha se bloquea', () => expect(r(susc('PENDIENTE', null)), 'PENDIENTE'));
    test('ACTIVA sin fecha_fin se bloquea', () => expect(r(susc('ACTIVA', null)), 'PENDIENTE'));
    test('ACTIVA pagada entra', () => expect(r(susc('ACTIVA', DateTime(2027, 1, 1))), isNull));
    test('en gracia entra, pasada la gracia no', () {
      expect(r(susc('ACTIVA', DateTime(2026, 12, 5))), isNull);
      expect(r(susc('ACTIVA', DateTime(2026, 12, 1))), 'VENCIDA');
    });
    test('SUSPENDIDA se bloquea aunque haya pagado', () =>
        expect(r(susc('SUSPENDIDA', DateTime(2027, 1, 1))), 'SUSPENDIDA'));
    test('es_demo y plataforma entran', () {
      expect(r(susc('PENDIENTE', null, demo: true)), isNull);
      expect(r(null, plataforma: true), isNull);
    });
  });
}
