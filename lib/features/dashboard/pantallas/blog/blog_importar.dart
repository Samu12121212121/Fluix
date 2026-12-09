import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../domain/modelos/seccion_web.dart';
import 'blog_html.dart';

// ═════════════════════════════════════════════════════════════════════════════
// Importar un artículo preparado (el JSON de los artículos SEO) en el editor:
// título, slug, resumen, contenido HTML, categoría, etiquetas, SEO, texto
// alternativo de la imagen, preguntas frecuentes y fecha prevista.
// ═════════════════════════════════════════════════════════════════════════════

class ArticuloImportado {
  final String titulo, slug, resumen, html, categoria, metaTitulo, metaDescripcion, imagenAlt;
  final List<String> etiquetas, keywords;
  final List<PreguntaBlog> faq;
  final DateTime? fecha;

  const ArticuloImportado({
    required this.titulo,
    required this.slug,
    required this.resumen,
    required this.html,
    required this.categoria,
    required this.metaTitulo,
    required this.metaDescripcion,
    required this.imagenAlt,
    required this.etiquetas,
    required this.keywords,
    required this.faq,
    this.fecha,
  });
}

/// Entrada nueva (sin guardar) con todo lo del artículo importado.
EntradaBlog entradaDesdeImportado(ArticuloImportado a, {String categoriaId = '', String tipo = 'articulo'}) =>
    EntradaBlog(
      id: '',
      titulo: a.titulo,
      slug: a.slug,
      resumen: a.resumen,
      contenido: a.html,
      estado: EstadoBlog.borrador,
      fechaPublicacion: a.fecha ?? DateTime.now(),
      etiquetas: a.etiquetas,
      categoriaId: categoriaId,
      tipo: tipo,
      seoMetaTitle: a.metaTitulo,
      seoMetaDescription: a.metaDescripcion,
      seoKeywords: a.keywords,
      imagenAlt: a.imagenAlt,
      faq: a.faq,
    );

List<String> _lista(dynamic v) =>
    v is List ? v.map((e) => '$e'.trim()).where((e) => e.isNotEmpty).toList() : <String>[];

String _txt(Map m, List<String> claves) {
  for (final k in claves) {
    final v = m[k];
    if (v is String && v.trim().isNotEmpty) return v.trim();
  }
  return '';
}

ArticuloImportado? _desdeMapa(Map m) {
  final titulo = _txt(m, ['titulo', 'title']);
  final html = _txt(m, ['contenido_html', 'contenido', 'html', 'content']);
  if (titulo.isEmpty || html.isEmpty) return null;
  var etiquetas = _lista(m['etiquetas'] ?? m['tags']);
  // En los artículos preparados la primera etiqueta es la categoría.
  var categoria = _txt(m, ['categoria', 'category']);
  if (categoria.isEmpty && etiquetas.isNotEmpty) {
    categoria = etiquetas.first;
    etiquetas = etiquetas.sublist(1);
  }
  final seo = m['seo'] is Map ? m['seo'] as Map : const {};
  final principal = _txt(m, ['keyword_principal']);
  final keywords = <String>{
    if (principal.isNotEmpty) principal,
    ..._lista(m['keywords'] ?? seo['keywords']),
  }.toList();
  return ArticuloImportado(
    titulo: titulo,
    slug: _txt(m, ['slug']),
    resumen: _txt(m, ['resumen', 'excerpt']),
    html: limpiarHtmlBlog(html),
    categoria: categoria,
    metaTitulo: _txt(m, ['meta_title']).isNotEmpty ? _txt(m, ['meta_title']) : _txt(seo, ['meta_title']),
    metaDescripcion: _txt(m, ['meta_description']).isNotEmpty
        ? _txt(m, ['meta_description'])
        : _txt(seo, ['meta_description']),
    imagenAlt: _txt(m, ['imagen_alt']),
    etiquetas: etiquetas,
    keywords: keywords,
    faq: PreguntaBlog.listaDesde(m['faq']),
    fecha: DateTime.tryParse(_txt(m, ['fecha_programada', 'fecha_publicacion', 'fecha']))?.toLocal(),
  );
}

dynamic _decodificar(String t) {
  try {
    return jsonDecode(t);
  } catch (_) {
    // Teclados y notas cambian comillas y espacios: se corrigen y se reintenta.
    return jsonDecode(t
        .replaceAll(RegExp('[\u201C\u201D\u201E]'), '"')
        .replaceAll('\u00A0', ' ')
        .replaceAll('\uFEFF', ''));
  }
}

/// Lee uno o varios artículos de un texto JSON. Lanza [FormatException] con
/// un mensaje para el usuario si no se puede.
List<ArticuloImportado> leerArticulosPreparados(String texto) {
  var t = texto.trim();
  if (t.isEmpty) throw const FormatException('Pega primero el artículo.');
  // Al copiar desde un chat o una nota suele venir texto alrededor
  // («json», ``` …): se coge desde la primera { hasta la última }.
  final ini = t.indexOf(RegExp(r'[\[{]'));
  final fin = t.lastIndexOf(RegExp(r'[\]}]'));
  if (ini > 0 && fin > ini) t = t.substring(ini, fin + 1);
  dynamic data;
  try {
    data = _decodificar(t);
  } catch (_) {
    final empieza = t.startsWith('{') || t.startsWith('[');
    final acaba = t.endsWith('}') || t.endsWith(']');
    if (empieza && !acaba) {
      throw const FormatException(
          'El artículo está cortado: falta el final. Vuelve a copiarlo entero '
          '(mejor con el botón «Copiar para Fluix»).');
    }
    if (!empieza) {
      throw const FormatException(
          'Falta el principio del artículo: tiene que empezar por {. Vuelve a copiarlo entero '
          '(mejor con el botón «Copiar para Fluix»).');
    }
    throw const FormatException(
        'No es un artículo preparado (JSON). Copia el bloque completo, de la primera { a la última }.');
  }
  final lista = data is List
      ? data
      : data is Map && data['articulos'] is List
          ? data['articulos'] as List
          : [data];
  final arts = lista.whereType<Map>().map(_desdeMapa).whereType<ArticuloImportado>().toList();
  if (arts.isEmpty) {
    throw const FormatException('Falta el título o el contenido del artículo.');
  }
  return arts;
}

/// Ventana para pegar el artículo. Devuelve el elegido o null si se cancela.
Future<ArticuloImportado?> pedirArticuloImportado(BuildContext context, Color color) {
  final ctrl = TextEditingController();
  String? error;
  List<ArticuloImportado>? varios;
  return showDialog<ArticuloImportado>(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, setD) {
      void leer() {
        try {
          final arts = leerArticulosPreparados(ctrl.text);
          if (arts.length == 1) {
            Navigator.pop(ctx, arts.first);
          } else {
            setD(() { varios = arts; error = null; });
          }
        } on FormatException catch (e) {
          setD(() => error = e.message);
        }
      }

      Future<void> pegar() async {
        final d = await Clipboard.getData(Clipboard.kTextPlain);
        if ((d?.text ?? '').isEmpty) {
          setD(() => error = 'El portapapeles está vacío. Copia el artículo y vuelve a pulsar «Pegar».');
          return;
        }
        ctrl.text = d!.text!;
        leer();
      }

      return AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(varios == null ? 'Importar artículo preparado' : 'Elige el artículo'),
        content: SizedBox(
          width: 560,
          child: varios != null
              ? ListView(shrinkWrap: true, children: [
                  for (final a in varios!)
                    ListTile(
                      leading: const Icon(Icons.article_outlined),
                      title: Text(a.titulo),
                      subtitle: Text(a.categoria.isEmpty ? 'Sin categoría' : a.categoria),
                      onTap: () => Navigator.pop(ctx, a),
                    ),
                ])
              : Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    'Copia el artículo completo (con el botón «Copiar para Fluix» del material; empieza por { y acaba por }) y pulsa «Pegar». '
                    'Se rellenan el título, el contenido, la categoría, las etiquetas, el SEO y las preguntas frecuentes.',
                    style: TextStyle(fontSize: 13.5, color: Colors.grey[700], height: 1.4),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: pegar,
                      icon: const Icon(Icons.content_paste_rounded),
                      label: const Text('Pegar del portapapeles'),
                      style: FilledButton.styleFrom(
                          backgroundColor: color, padding: const EdgeInsets.symmetric(vertical: 14)),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: ctrl,
                    minLines: 4,
                    maxLines: 8,
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                    decoration: InputDecoration(
                      hintText: 'O pégalo aquí a mano…',
                      border: const OutlineInputBorder(),
                      errorText: error,
                      errorMaxLines: 3,
                    ),
                  ),
                ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          if (varios == null)
            FilledButton(
              onPressed: leer,
              style: FilledButton.styleFrom(backgroundColor: color),
              child: const Text('Importar'),
            ),
        ],
      );
    }),
  ).whenComplete(ctrl.dispose);
}
