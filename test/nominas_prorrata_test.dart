// T24 (docs/PLAN_CORRECCIONES.md): con pagas prorrateadas el devengo mensual
// debe ser anual/12, no anual/12 + prorrata.
import 'package:flutter_test/flutter_test.dart';
import 'package:planeag_flutter/domain/modelos/nomina.dart';
import 'package:planeag_flutter/services/nominas_service.dart';

void main() {
  final svc = NominasService();

  Nomina calcular(DatosNominaEmpleado cfg, int mes) => svc.calcularNomina(
        empresaId: 'test', empleadoId: 'emp1', empleadoNombre: 'Test',
        mes: mes, anio: 2026, config: cfg,
      );

  for (final pagas in [14, 15]) {
    test('$pagas pagas prorrateadas: devengo mensual = anual/12', () {
      final cfg = DatosNominaEmpleado(
        salarioBrutoAnual: 24000, numPagas: pagas, pagasProrrateadas: true,
      );
      for (final mes in [3, 6, 12]) {
        final n = calcular(cfg, mes);
        expect(n.pagaExtra, 0);
        expect(n.salarioBrutoMensual, closeTo(24000 / pagas, 0.01));
        expect(n.pagaExtraProrrata, closeTo(24000 / 12 - 24000 / pagas, 0.01));
        expect(n.salarioBrutoMensual + n.pagaExtraProrrata, closeTo(2000, 0.01));
      }
    });
  }

  test('14 pagas sin prorratear: base anual/14 y paga extra en junio', () {
    final cfg = DatosNominaEmpleado(
        salarioBrutoAnual: 28000, numPagas: 14, pagasProrrateadas: false);
    expect(calcular(cfg, 3).salarioBrutoMensual, closeTo(2000, 0.01));
    expect(calcular(cfg, 3).pagaExtraProrrata, 0);
    expect(calcular(cfg, 6).pagaExtra, closeTo(2000, 0.01));
  });

  test('12 pagas: sin prorrata', () {
    final cfg = DatosNominaEmpleado(
      salarioBrutoAnual: 24000, numPagas: 12, pagasProrrateadas: true,
    );
    final n = calcular(cfg, 3);
    expect(n.salarioBrutoMensual, closeTo(2000, 0.01));
    expect(n.pagaExtraProrrata, 0);
  });
}
