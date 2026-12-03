// La puerta del TPV: deja pasar con plaza, bloquea sin ella y libera al salir.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planeag_flutter/features/tpv/widgets/puerta_pantalla_tpv.dart';
import 'package:planeag_flutter/services/tpv/pantalla_tpv_service.dart';

class _FakeServicio extends PantallaTpvService {
  _FakeServicio(this.respuestas);
  final List<EstadoPantallaTpv> respuestas;
  int aperturas = 0;
  int cierres = 0;
  int cerrarOtrasLlamadas = 0;

  @override
  Future<EstadoPantallaTpv> abrir(String empresaId) async =>
      respuestas[(aperturas++).clamp(0, respuestas.length - 1)];

  @override
  Future<EstadoPantallaTpv> latido(String empresaId) async => respuestas.last;

  @override
  Future<void> cerrar(String empresaId) async => cierres++;

  @override
  Future<int> cerrarOtras(String empresaId) async {
    cerrarOtrasLlamadas++;
    return 1;
  }
}

Widget _app(PantallaTpvService svc) => MaterialApp(
      home: Scaffold(
        body: PuertaPantallaTpv(
          empresaId: 'A',
          servicio: svc,
          child: const Text('TPV ABIERTO'),
        ),
      ),
    );

void main() {
  testWidgets('con plaza se ve el TPV y al salir se libera', (t) async {
    final svc = _FakeServicio([const EstadoPantallaTpv(ok: true, limite: 2, ocupadas: 1)]);
    await t.pumpWidget(_app(svc));
    await t.pump();
    expect(find.text('TPV ABIERTO'), findsOneWidget);
    await t.pumpWidget(const MaterialApp(home: SizedBox()));
    expect(svc.cierres, 1);
  });

  testWidgets('sin plaza: muestra quién ocupa y deja cerrar las otras', (t) async {
    final svc = _FakeServicio([
      const EstadoPantallaTpv(ok: false, motivo: 'limite', limite: 1, abiertas: [
        PantallaAbiertaTpv(id: 'p1', usuario: 'Ana', dispositivo: 'Android'),
      ]),
      const EstadoPantallaTpv(ok: true, limite: 1, ocupadas: 1),
    ]);
    await t.pumpWidget(_app(svc));
    await t.pump();
    expect(find.text('TPV ABIERTO'), findsNothing);
    expect(find.text('Todas las pantallas del TPV están en uso'), findsOneWidget);
    expect(find.text('Ana'), findsOneWidget);

    await t.tap(find.text('Cerrar las otras pantallas'));
    await t.pumpAndSettle();
    await t.tap(find.text('Cerrarlas'));
    await t.pumpAndSettle();
    expect(svc.cerrarOtrasLlamadas, 1);
    expect(find.text('TPV ABIERTO'), findsOneWidget);
    await t.pumpWidget(const MaterialApp(home: SizedBox()));
  });

  testWidgets('sin TPV contratado no ofrece cerrar pantallas', (t) async {
    final svc = _FakeServicio([const EstadoPantallaTpv(ok: false, motivo: 'sin_licencia')]);
    await t.pumpWidget(_app(svc));
    await t.pump();
    expect(find.text('El TPV no está contratado'), findsOneWidget);
    expect(find.text('Cerrar las otras pantallas'), findsNothing);
    await t.pumpWidget(const MaterialApp(home: SizedBox()));
    expect(svc.cierres, 0); // no ocupaba plaza
  });
}
