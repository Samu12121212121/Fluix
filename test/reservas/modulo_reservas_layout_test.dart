import 'dart:io';
import 'dart:ui' as ui;

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:planeag_flutter/features/reservas/modelo/reserva_vista.dart';
import 'package:planeag_flutter/features/reservas/pantallas/modulo_reservas_screen.dart';

/// Pinta el módulo Reservas en tamaño ordenador, tablet y móvil con datos de
/// ejemplo y comprueba que no hay desbordes. Con CAPTURAS=dir guarda PNG.
Future<void> captura(WidgetTester tester, GlobalKey clave, String nombre) async {
  final dir = Platform.environment['CAPTURAS'];
  if (dir == null) return;
  final boundary = clave.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final img = await boundary.toImage();
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    File('$dir/reservas_$nombre.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}

void main() {
  setUpAll(() => initializeDateFormatting('es'));

  List<ReservaVista> ejemplo() {
    final db = FakeFirebaseFirestore();
    final col = db.collection('empresas').doc('e1').collection('reservas');
    final hoy = DateTime.now();
    DateTime h(int dias, int hora) => DateTime(hoy.year, hoy.month, hoy.day + dias, hora, 30);
    final datos = [
      {'nombre_cliente': 'Laura Martínez', 'estado': 'pendiente', 'canal': 'web', 'fecha_hora': h(0, 13), 'numero_personas': 4, 'telefono': '600111222'},
      {'nombre_cliente': 'Carlos Ruiz', 'estado': 'confirmada', 'canal': 'explorar', 'fecha_hora': h(0, 14), 'numero_personas': 2, 'profesional': 'Ana'},
      {'nombre_cliente': 'Marta Gómez con un nombre muy largo para probar', 'estado': 'confirmada', 'canal': 'telefono', 'fecha_hora': h(0, 21), 'numero_personas': 6, 'servicio': 'Cena degustación'},
      {'nombre_cliente': 'Pedro Sánchez', 'estado': 'pendiente', 'canal': 'whatsapp', 'fecha_hora': h(1, 20), 'numero_personas': 3},
      {'nombre_cliente': 'Lucía Fernández', 'estado': 'cancelada', 'canal': 'manual', 'fecha_hora': h(2, 13), 'profesional': 'Ana'},
    ];
    final lista = <ReservaVista>[];
    for (var i = 0; i < datos.length; i++) {
      final d = {...datos[i], 'fecha_hora': (datos[i]['fecha_hora'] as DateTime).toIso8601String()};
      col.doc('r$i').set(d);
      lista.add(ReservaVista.desdeMapa(col.doc('r$i'), d));
    }
    return lista;
  }

  for (final (nombre, tam, embebido) in [
    ('escritorio', const Size(1280, 800), true),
    ('tablet', const Size(800, 1100), true),
    ('movil', const Size(390, 844), false),
  ]) {
    testWidgets('Reservas sin desbordes · $nombre', (tester) async {
      tester.view.physicalSize = tam;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final clave = GlobalKey();
      final pantalla = ModuloReservasScreen(empresaId: 'e1', streamPrueba: Stream.value(ejemplo()));
      await tester.pumpWidget(RepaintBoundary(
        key: clave,
        child: MaterialApp(
          home: embebido
              ? pantalla
              : Builder(builder: (c) => Scaffold(body: Center(child: TextButton(
                  onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => pantalla)),
                  child: const Text('abrir'))))),
        ),
      ));
      if (!embebido) {
        await tester.tap(find.text('abrir'));
      }
      await tester.pumpAndSettle();
      expect(find.textContaining('Laura'), findsWidgets);
      await captura(tester, clave, nombre);

      // Detalle: panel derecho en ordenador, pantalla propia en móvil/tablet
      await tester.tap(find.textContaining('Laura').first);
      await tester.pumpAndSettle();
      expect(find.text('Aceptar'), findsWidgets);
      await captura(tester, clave, '${nombre}_detalle');
      if (nombre != 'escritorio') {
        tester.state<NavigatorState>(find.byType(Navigator).first).pop();
        await tester.pumpAndSettle();
      }

      // Formulario de nueva reserva
      await tester.tap(find.text('Nueva reserva').first);
      await tester.pumpAndSettle();
      expect(find.text('Guardar reserva'), findsOneWidget);
      await captura(tester, clave, '${nombre}_form');
    });
  }
}
