import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planeag_flutter/features/dashboard/widgets/bloque_libro_institucional.dart';
import 'package:planeag_flutter/services/contenido_web_service.dart';

/// Sin Firebase: el bloque solo usa el servicio al subir fotos.
class _SvcFalso implements ContenidoWebService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  Widget montar({
    required bool institucional,
    List<String> paginas = const [],
    ValueChanged<bool>? onInstitucional,
    ValueChanged<List<String>>? onPaginas,
  }) =>
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: BloqueLibroInstitucional(
              empresaId: 'e1',
              svc: _SvcFalso(),
              color: Colors.red,
              institucional: institucional,
              onInstitucional: onInstitucional ?? (_) {},
              institucionCtrl: TextEditingController(),
              paginas: paginas,
              onPaginas: onPaginas ?? (_) {},
              contraportada: null,
              onContraportada: (_) {},
              portada: null,
              onPortada: (_) {},
            ),
          ),
        ),
      );

  testWidgets('apagado: solo el interruptor', (t) async {
    bool? valor;
    await t.pumpWidget(montar(institucional: false, onInstitucional: (v) => valor = v));
    expect(find.text('Páginas para hojear'), findsNothing);
    expect(find.text('Institución que lo encarga'), findsNothing);
    await t.tap(find.byType(Switch));
    expect(valor, isTrue);
  });

  testWidgets('encendido: institución, portada, contraportada y páginas', (t) async {
    await t.pumpWidget(montar(institucional: true));
    expect(find.text('Institución que lo encarga'), findsOneWidget);
    expect(find.text('Subir portada'), findsOneWidget);
    expect(find.text('Páginas para hojear'), findsOneWidget);
    expect(find.text('Añadir páginas'), findsOneWidget);
    expect(find.text('Subir contraportada'), findsOneWidget);
  });

  testWidgets('mover y quitar páginas conserva el orden', (t) async {
    // Las miniaturas piden las imágenes por red, que en los tests falla:
    // esos errores de carga no importan aquí.
    final original = FlutterError.onError;
    FlutterError.onError = (d) {
      if (d.library != 'image resource service') original?.call(d);
    };
    addTearDown(() => FlutterError.onError = original);
    List<String>? res;
    await t.pumpWidget(montar(
      institucional: true,
      paginas: const ['a', 'b', 'c'],
      onPaginas: (l) => res = l,
    ));
    await t.pump();
    expect(find.text('Añadir más páginas'), findsOneWidget);
    await t.tap(find.byTooltip('Mover después').first);
    expect(res, ['b', 'a', 'c']);
    await t.tap(find.byIcon(Icons.close).last);
    expect(res, ['a', 'b']);
  });
}
