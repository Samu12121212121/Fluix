import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:planeag_flutter/features/reservas/pantallas/ajustes/ajustes_modelo.dart';
import 'package:planeag_flutter/features/reservas/pantallas/configuracion_reservas_screen.dart';

void main() {
  setUpAll(() => initializeDateFormatting('es'));

  final antiguo = {
    'dias_activos': [1, 2, 3, 4, 5, 6],
    'horario': {
      '1': {'apertura': '09:00', 'cierre': '20:00'},
      '2': {'apertura': '09:00', 'cierre': '20:00'},
      '3': {'apertura': '09:00', 'cierre': '20:00'},
      '4': {'apertura': '09:00', 'cierre': '20:00'},
      '5': {'apertura': '09:00', 'cierre': '20:00'},
      '6': {'apertura': '10:00', 'cierre': '14:00'},
    },
    'dias_cerrados': ['2026-12-31'],
    'motivos_cierre': {'2026-12-31': 'Nochevieja'},
    'intervalos_cerrados': [{'inicio': '2027-08-01', 'fin': '2027-08-15', 'motivo': 'Vacaciones'}],
    'duracion_slot_minutos': 30,
    'aforo_maximo_por_franja': 2,
    'activo': true,
  };

  test('lee la configuración antigua y la vuelve a escribir igual', () {
    final a = AjustesReservas.desde(antiguo, {'requiere_confirmacion': true});
    expect(a.diasActivos, [1, 2, 3, 4, 5, 6]);
    expect(a.horario[6]!.single.texto, '10:00 – 14:00');
    expect(a.cierres.length, 2);
    expect(a.aforo, 2);
    expect(a.requiereConfirmacion, isTrue);
    expect(a.resumen, contains('L–S'));
    // Turno partido
    a.horario[1] = [FranjaAjuste(9 * 60, 14 * 60), FranjaAjuste(17 * 60, 20 * 60)];
    final b = a.copia();
    expect(b.horario[1]!.map((f) => f.texto), ['09:00 – 14:00', '17:00 – 20:00']);
    expect(b.huella, a.huella);
  });

  test('sin configuración: lunes a viernes de 9 a 20', () {
    final a = AjustesReservas.desde(null, null);
    expect(a.diasActivos, [1, 2, 3, 4, 5]);
    expect(a.horario[1]!.single.texto, '09:00 – 20:00');
  });

  for (final (nombre, tam) in [('escritorio', const Size(1280, 860)), ('movil', const Size(390, 844))]) {
    testWidgets('pantalla de configuración sin desbordes · $nombre', (tester) async {
      tester.view.physicalSize = tam;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final clave = GlobalKey();
      await tester.pumpWidget(RepaintBoundary(
        key: clave,
        child: MaterialApp(home: ConfiguracionReservasScreen(
          empresaId: 'demo',
          onCerrar: () {},
          ajustesPrueba: AjustesReservas.desde(antiguo, {}),
        )),
      ));
      await tester.pumpAndSettle();
      for (final (i, seccion) in ['Horario', 'Cierres', 'Reglas', 'Canales'].indexed) {
        await tester.ensureVisible(find.text(seccion).first);
        await tester.pumpAndSettle();
        await tester.tap(find.text(seccion).first);
        await tester.pumpAndSettle();
        final dir = Platform.environment['CAPTURAS'];
        if (dir != null) {
          final b = clave.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          await tester.runAsync(() async {
            final img = await b.toImage();
            final png = await img.toByteData(format: ui.ImageByteFormat.png);
            File('$dir/ajustes_${nombre}_$i.png').writeAsBytesSync(png!.buffer.asUint8List());
          });
        }
      }
      // Un cambio muestra la barra de «Cambios sin guardar»
      await tester.ensureVisible(find.text('Reglas').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reglas').first);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Manual'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Manual'));
      await tester.pumpAndSettle();
      expect(find.text('Cambios sin guardar'), findsOneWidget);
    });
  }
}
