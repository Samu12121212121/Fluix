import 'package:flutter_test/flutter_test.dart';
import 'package:planeag_flutter/services/cobro_medida_service.dart';

void main() {
  group('CobroMedidaService', () {
    test('sumarMeses no desborda el mes', () {
      expect(CobroMedidaService.sumarMeses(DateTime(2026, 1, 31), 1), DateTime(2026, 2, 28));
      expect(CobroMedidaService.sumarMeses(DateTime(2027, 11, 15), 3), DateTime(2028, 2, 15));
    });

    test('extiende desde la fecha actual si aún no venció', () {
      final r = CobroMedidaService.calcularNuevaFechaFin(
        periodicidad: 'mensual',
        fechaFinActual: DateTime(2026, 12, 20),
        ahora: DateTime(2026, 12, 1),
      );
      expect(r, DateTime(2027, 1, 20));
    });

    test('extiende desde hoy si ya venció o no hay fecha', () {
      final ahora = DateTime(2026, 12, 1, 10);
      expect(
        CobroMedidaService.calcularNuevaFechaFin(
            periodicidad: 'anual', fechaFinActual: DateTime(2026, 6, 1), ahora: ahora),
        DateTime(2027, 12, 1),
      );
      expect(
        CobroMedidaService.calcularNuevaFechaFin(periodicidad: 'trimestral', ahora: ahora),
        DateTime(2027, 3, 1),
      );
    });

    test('puntual no calcula fecha', () {
      expect(CobroMedidaService.calcularNuevaFechaFin(periodicidad: 'puntual'), isNull);
    });

    test('precioMensual', () {
      expect(CobroMedidaService.precioMensual(1200, 'anual'), 100);
      expect(CobroMedidaService.precioMensual(90, 'trimestral'), 30);
      expect(CobroMedidaService.precioMensual(500, 'puntual'), 0);
      expect(CobroMedidaService.precioMensual(null, 'mensual'), 0);
    });

    test('estadoAlReactivar', () {
      final ahora = DateTime(2026, 12, 1);
      expect(CobroMedidaService.estadoAlReactivar(null, ahora: ahora), 'PENDIENTE');
      expect(CobroMedidaService.estadoAlReactivar(DateTime(2027, 1, 1), ahora: ahora), 'ACTIVA');
      expect(CobroMedidaService.estadoAlReactivar(DateTime(2026, 11, 1), ahora: ahora), 'VENCIDA');
    });
  });
}
