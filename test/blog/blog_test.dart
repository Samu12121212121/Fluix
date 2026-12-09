import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:planeag_flutter/domain/modelos/seccion_web.dart';
import 'package:planeag_flutter/features/dashboard/pantallas/blog/blog_campos.dart';
import 'package:planeag_flutter/features/dashboard/pantallas/blog/blog_html.dart';
import 'package:planeag_flutter/features/dashboard/pantallas/blog/blog_importar.dart';

void main() {
  group('limpiarHtmlBlog', () {
    test('quita scripts, estilos y atributos peligrosos', () {
      final r = limpiarHtmlBlog(
          '<p onclick="x()">Hola <script>alert(1)</script><b>mundo</b></p><style>p{}</style>');
      expect(r, isNot(contains('script')));
      expect(r, isNot(contains('onclick')));
      expect(r, isNot(contains('style')));
      expect(r, contains('<b>mundo</b>'));
    });

    test('h1 pasa a h2 y se conservan tablas y listas', () {
      final r = limpiarHtmlBlog(
          '<h1>T</h1><ul><li>a</li></ul><table><tr><td colspan="2">x</td></tr></table>');
      expect(r, contains('<h2>T</h2>'));
      expect(r, contains('<li>a</li>'));
      expect(r, contains('colspan="2"'));
    });

    test('enlaces javascript fuera; externos con rel=noopener', () {
      final r = limpiarHtmlBlog(
          '<p><a href="javascript:alert(1)">mal</a> <a href="https://aeat.es">bien</a></p>');
      expect(r, isNot(contains('javascript')));
      expect(r, contains('href="https://aeat.es"'));
      expect(r, contains('noopener'));
    });

    test('detecta HTML frente a Delta', () {
      expect(esContenidoHtml('<p>hola</p>'), isTrue);
      expect(esContenidoHtml('[{"insert":"hola\\n"}]'), isFalse);
      expect(titulosH2('<h2>Uno</h2><p>x</p><h2>Dos</h2>'), ['Uno', 'Dos']);
    });
  });

  group('leerArticulosPreparados', () {
    test('lee un artículo preparado real con todos sus campos', () {
      final texto = File('test/blog/articulo_preparado.json').readAsStringSync();
      final a = leerArticulosPreparados(texto).single;
      expect(a.titulo, isNotEmpty);
      expect(a.slug, 'verifactu-aplazado-octubre-2028');
      expect(a.categoria, 'VeriFactu');
      expect(a.etiquetas, ['Normativa', 'Facturación']);
      expect(a.metaTitulo, isNotEmpty);
      expect(a.metaDescripcion, isNotEmpty);
      expect(a.imagenAlt, isNotEmpty);
      expect(a.keywords, isNotEmpty);
      expect(a.faq, hasLength(6));
      expect(a.html, contains('<h2>'));
      expect(a.html, isNot(contains('<script')));
    });

    test('acepta listas y {articulos: [...]}', () {
      const uno = '{"titulo":"A","contenido_html":"<p>x</p>"}';
      expect(leerArticulosPreparados('[$uno,$uno]'), hasLength(2));
      expect(leerArticulosPreparados('{"articulos":[$uno]}'), hasLength(1));
    });

    test('acepta texto alrededor (```json … ```) y comillas tipográficas', () {
      final texto = File('test/blog/articulo_preparado.json').readAsStringSync();
      expect(leerArticulosPreparados('json\n```json\n$texto\n```'), hasLength(1));
      expect(leerArticulosPreparados('\u201Ctitulo\u201D'.isEmpty ? '' :
          '{\u201Ctitulo\u201D: "A", "contenido_html": "<p>x</p>"}'), hasLength(1));
    });

    test('avisa si el artículo está cortado', () {
      final texto = File('test/blog/articulo_preparado.json').readAsStringSync();
      expect(() => leerArticulosPreparados(texto.substring(0, 4000)),
          throwsA(isA<FormatException>().having((e) => e.message, 'mensaje', contains('cortado'))));
    });

    test('errores claros', () {
      expect(() => leerArticulosPreparados(''), throwsFormatException);
      expect(() => leerArticulosPreparados('hola'), throwsFormatException);
      expect(() => leerArticulosPreparados('{"titulo":"sin contenido"}'), throwsFormatException);
    });

    test('la entrada creada conserva SEO, alt y FAQ', () {
      final a = leerArticulosPreparados(
          File('test/blog/articulo_preparado.json').readAsStringSync()).single;
      final e = entradaDesdeImportado(a, categoriaId: 'cat1');
      expect(e.id, isEmpty);
      expect(e.estado, EstadoBlog.borrador);
      expect(e.categoriaId, 'cat1');
      expect(e.faq, hasLength(6));
      final m = e.toMap();
      expect(m['imagen_alt'], a.imagenAlt);
      expect((m['faq'] as List).first, containsPair('pregunta', isNotEmpty));
      final vuelta = EntradaBlog.fromMap({...m, 'id': 'x'});
      expect(vuelta.faq.length, 6);
      expect(vuelta.imagenAlt, a.imagenAlt);
      expect(vuelta.seoMetaDescription, a.metaDescripcion);
    });
  });

  test('revisarArticulo marca lo que falta', () {
    final puntos = revisarArticulo(
      titulo: '', slug: 'x', slugLibre: false, resumen: '', categoriaId: '',
      metaTitulo: '', metaDescripcion: '', tieneImagen: false, imagenAlt: '',
      palabras: 10, secciones: 0,
    );
    expect(puntos.where((p) => p.nivel == NivelRevision.error), hasLength(2));
    expect(puntos.any((p) => p.nivel == NivelRevision.ok), isFalse);
  });
}
