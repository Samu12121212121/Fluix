// Botones de cursiva/negrita del catálogo web (1.0.36–1.0.37). La web de
// Acentuarte convierte `_texto_` en <em> y `**texto**` en <strong>.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planeag_flutter/features/dashboard/pantallas/tab_catalogo_web.dart';

void main() {
  Future<TextEditingController> montar(WidgetTester t, String texto, TextSelection sel) async {
    final ctrl = TextEditingController(text: texto)..selection = sel;
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Row(children: [
          BotonFormatoTexto(ctrl: ctrl, icono: Icons.format_italic, tooltip: 'Cursiva', marcador: '_'),
          BotonFormatoTexto(ctrl: ctrl, icono: Icons.format_bold, tooltip: 'Negrita', marcador: '**'),
        ]),
      ),
    ));
    return ctrl;
  }

  Future<void> pulsar(WidgetTester t, IconData icono) async {
    await t.tap(find.byIcon(icono));
    await t.pump();
  }

  testWidgets('cursiva sobre la selección', (t) async {
    final c = await montar(t, 'un libro bonito', const TextSelection(baseOffset: 3, extentOffset: 8));
    await pulsar(t, Icons.format_italic);
    expect(c.text, 'un _libro_ bonito');
  });

  testWidgets('el espacio final de un doble clic (Windows) queda fuera de la marca', (t) async {
    final c = await montar(t, 'un libro bonito', const TextSelection(baseOffset: 3, extentOffset: 9));
    await pulsar(t, Icons.format_italic);
    expect(c.text, 'un _libro_ bonito');
  });

  testWidgets('selección hacia atrás y con espacios a los dos lados', (t) async {
    final c = await montar(t, 'un libro bonito', const TextSelection(baseOffset: 9, extentOffset: 2));
    await pulsar(t, Icons.format_bold);
    expect(c.text, 'un **libro** bonito');
  });

  testWidgets('cursiva y luego negrita sobre lo mismo: **_texto_**', (t) async {
    final c = await montar(t, 'un libro bonito', const TextSelection(baseOffset: 3, extentOffset: 8));
    await pulsar(t, Icons.format_italic);
    await pulsar(t, Icons.format_bold);
    expect(c.text, 'un **_libro_** bonito');
  });

  testWidgets('sin selección inserta las marcas y deja el cursor dentro', (t) async {
    final c = await montar(t, 'hola', const TextSelection.collapsed(offset: 4));
    await pulsar(t, Icons.format_bold);
    expect(c.text, 'hola****');
    expect(c.selection, const TextSelection.collapsed(offset: 6));
  });

  testWidgets('con saltos de línea solo marca la palabra elegida', (t) async {
    final c = await montar(t, 'Primera\nSegunda', const TextSelection(baseOffset: 7, extentOffset: 15));
    await pulsar(t, Icons.format_italic);
    expect(c.text, 'Primera\n_Segunda_');
  });
}
