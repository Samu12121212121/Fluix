import 'package:flutter/material.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

// ═════════════════════════════════════════════════════════════════════════════
// HTML de los artículos del blog: detección, limpieza (lista blanca) y una
// vista previa nativa que se parece a cómo sale en la web (tablas incluidas).
// ═════════════════════════════════════════════════════════════════════════════

const _bloquesOk = {
  'p', 'h2', 'h3', 'h4', 'ul', 'ol', 'li', 'blockquote',
  'table', 'thead', 'tbody', 'tr', 'th', 'td',
};
const _enLineaOk = {'strong', 'b', 'em', 'i', 'u', 'a', 'small', 'br', 'img', 'code', 's', 'del'};
const _quitarConContenido = {'script', 'style', 'iframe', 'object', 'embed', 'noscript', 'template', 'svg', 'form'};

/// true si el contenido guardado es HTML (no Delta de Quill ni texto/Markdown).
bool esContenidoHtml(String contenido) {
  final c = contenido.trimLeft();
  if (c.isEmpty || c.startsWith('[')) return false;
  return RegExp(r'^<(p|h[1-6]|ul|ol|div|table|blockquote|section|article|figure)[\s>]',
          caseSensitive: false)
      .hasMatch(c);
}

/// Deja solo las etiquetas que la web sabe pintar, sin estilos ni scripts.
/// Los h1 pasan a h2 (el título del artículo ya es el h1 de la página) y los
/// enlaces externos llevan rel="noopener".
String limpiarHtmlBlog(String html) {
  final frag = html_parser.parseFragment(html);
  _limpiarNodo(frag);
  return frag.outerHtml.trim();
}

void _limpiarNodo(dom.Node n) {
  for (final hijo in [...n.nodes]) {
    if (hijo is dom.Comment) {
      hijo.remove();
      continue;
    }
    if (hijo is! dom.Element) continue;
    var el = hijo;
    final tag = el.localName ?? '';
    if (_quitarConContenido.contains(tag)) {
      el.remove();
      continue;
    }
    _limpiarNodo(el);
    if (tag == 'h1') {
      final h2 = dom.Element.tag('h2')..nodes.addAll([...el.nodes]);
      el.replaceWith(h2);
      el = h2;
    } else if (!_bloquesOk.contains(tag) && !_enLineaOk.contains(tag)) {
      // Etiqueta desconocida (div, span, section…): se queda su contenido.
      final padre = el.parentNode;
      if (padre != null) {
        for (final c in [...el.nodes]) {
          padre.insertBefore(c, el);
        }
      }
      el.remove();
      continue;
    }
    final attrs = Map<Object, String>.from(el.attributes);
    el.attributes.clear();
    if (el.localName == 'a') {
      final href = (attrs['href'] ?? '').trim();
      if (RegExp(r'^(https?:|mailto:|tel:|/|#|\?)', caseSensitive: false).hasMatch(href)) {
        el.attributes['href'] = href;
        if (href.toLowerCase().startsWith('http')) el.attributes['rel'] = 'noopener';
      }
    } else if (el.localName == 'img') {
      final src = (attrs['src'] ?? '').trim();
      if (!src.toLowerCase().startsWith('https://')) {
        el.remove();
        continue;
      }
      el.attributes['src'] = src;
      el.attributes['alt'] = attrs['alt'] ?? '';
    } else if ((el.localName == 'th' || el.localName == 'td')) {
      for (final k in ['colspan', 'rowspan']) {
        final v = attrs[k];
        if (v != null && RegExp(r'^\d{1,2}$').hasMatch(v)) el.attributes[k] = v;
      }
    }
  }
}

/// Texto sin etiquetas (para contar palabras o buscar).
String textoDeHtml(String html) =>
    html_parser.parseFragment(html).text?.replaceAll(RegExp(r'\s+'), ' ').trim() ?? '';

int palabrasDeHtml(String html) {
  final t = textoDeHtml(html);
  return t.isEmpty ? 0 : t.split(' ').length;
}

/// Títulos de sección (h2) del HTML, para la revisión SEO.
List<String> titulosH2(String html) => html_parser
    .parseFragment(html)
    .querySelectorAll('h2')
    .map((e) => e.text.trim())
    .where((t) => t.isNotEmpty)
    .toList();

// ── Vista previa nativa ──────────────────────────────────────────────────────

class BlogHtmlVista extends StatelessWidget {
  final String html;
  final Color colorEnlace;
  const BlogHtmlVista({super.key, required this.html, this.colorEnlace = const Color(0xFF15703A)});

  static const _texto = TextStyle(fontSize: 16, height: 1.7, color: Color(0xFF1F2937));

  @override
  Widget build(BuildContext context) {
    final frag = html_parser.parseFragment(html);
    final hijos = <Widget>[];
    _bloques(frag.nodes, hijos);
    if (hijos.isEmpty) {
      return const Text('Sin contenido todavía.',
          style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 15));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: hijos);
  }

  void _bloques(List<dom.Node> nodos, List<Widget> out) {
    final suelto = <dom.Node>[];
    void vaciar() {
      if (suelto.isEmpty) return;
      final spans = _inline(suelto, _texto);
      suelto.clear();
      if (_vacio(spans)) return;
      out.add(_parrafo(spans));
    }

    for (final n in nodos) {
      if (n is dom.Element && (_bloquesOk.contains(n.localName) || n.localName == 'h1')) {
        vaciar();
        final w = _bloque(n);
        if (w != null) out.add(w);
      } else {
        suelto.add(n);
      }
    }
    vaciar();
  }

  Widget? _bloque(dom.Element e) {
    switch (e.localName) {
      case 'p':
        final spans = _inline(e.nodes, _texto);
        return _vacio(spans) ? null : _parrafo(spans);
      case 'h1':
      case 'h2':
        return _titulo(e, 24, 26);
      case 'h3':
        return _titulo(e, 19, 20);
      case 'h4':
        return _titulo(e, 17, 16);
      case 'ul':
      case 'ol':
        return _lista(e, e.localName == 'ol');
      case 'blockquote':
        final dentro = <Widget>[];
        _bloques(e.nodes, dentro);
        return Container(
          margin: const EdgeInsets.only(bottom: 16),
          padding: const EdgeInsets.fromLTRB(16, 4, 0, 4),
          decoration: const BoxDecoration(
              border: Border(left: BorderSide(color: Color(0xFF4ADE80), width: 4))),
          child: DefaultTextStyle.merge(
            style: const TextStyle(color: Color(0xFF566072)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: dentro),
          ),
        );
      case 'table':
        return _tabla(e);
      default:
        final spans = _inline(e.nodes, _texto);
        return _vacio(spans) ? null : _parrafo(spans);
    }
  }

  Widget _parrafo(List<InlineSpan> spans) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Text.rich(TextSpan(children: spans)),
      );

  Widget _titulo(dom.Element e, double size, double top) => Padding(
        padding: EdgeInsets.only(top: top, bottom: 8),
        child: Text.rich(TextSpan(
            children: _inline(e.nodes,
                TextStyle(fontSize: size, height: 1.3, fontWeight: FontWeight.w800,
                    color: const Color(0xFF0E1626))))),
      );

  Widget _lista(dom.Element e, bool numerada) {
    final items = e.children.where((c) => c.localName == 'li').toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, left: 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (var i = 0; i < items.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                width: 26,
                child: Text(numerada ? '${i + 1}.' : '•',
                    style: _texto.copyWith(fontWeight: FontWeight.w700)),
              ),
              Expanded(child: _contenidoLi(items[i])),
            ]),
          ),
      ]),
    );
  }

  Widget _contenidoLi(dom.Element li) {
    final anidadas = li.children.where((c) => c.localName == 'ul' || c.localName == 'ol').toList();
    final spans = _inline(li.nodes.where((n) => !anidadas.contains(n)).toList(), _texto);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text.rich(TextSpan(children: spans)),
      for (final l in anidadas) _lista(l, l.localName == 'ol'),
    ]);
  }

  Widget _tabla(dom.Element t) {
    final filas = t.querySelectorAll('tr');
    if (filas.isEmpty) return const SizedBox.shrink();
    final cols = filas.map((f) => f.children.length).fold<int>(0, (m, n) => n > m ? n : m);
    TableRow fila(dom.Element tr) {
      final celdas = tr.children.where((c) => c.localName == 'td' || c.localName == 'th').toList();
      return TableRow(
        decoration: BoxDecoration(
            color: celdas.isNotEmpty && celdas.first.localName == 'th'
                ? const Color(0xFFF5F7FA)
                : null),
        children: [
          for (var i = 0; i < cols; i++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: i < celdas.length
                  ? Text.rich(TextSpan(
                      children: _inline(
                          celdas[i].nodes,
                          TextStyle(
                              fontSize: 14,
                              height: 1.45,
                              color: const Color(0xFF1F2937),
                              fontWeight: celdas[i].localName == 'th' ? FontWeight.w700 : null))))
                  : const SizedBox.shrink(),
            ),
        ],
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 18, top: 4),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: cols * 120.0),
          child: Table(
            defaultColumnWidth: const IntrinsicColumnWidth(),
            border: TableBorder.all(color: const Color(0xFFE2E8F0)),
            children: filas.map(fila).toList(),
          ),
        ),
      ),
    );
  }

  bool _vacio(List<InlineSpan> s) => s.every((x) => x is TextSpan && (x.text ?? '').trim().isEmpty && (x.children ?? const []).isEmpty);

  List<InlineSpan> _inline(List<dom.Node> nodos, TextStyle base) {
    final out = <InlineSpan>[];
    for (final n in nodos) {
      if (n is dom.Text) {
        final t = n.text.replaceAll(RegExp(r'\s+'), ' ');
        if (t.isNotEmpty) out.add(TextSpan(text: t, style: base));
        continue;
      }
      if (n is! dom.Element) continue;
      switch (n.localName) {
        case 'br':
          out.add(TextSpan(text: '\n', style: base));
        case 'strong':
        case 'b':
          out.addAll(_inline(n.nodes, base.copyWith(fontWeight: FontWeight.w700)));
        case 'em':
        case 'i':
          out.addAll(_inline(n.nodes, base.copyWith(fontStyle: FontStyle.italic)));
        case 'u':
          out.addAll(_inline(n.nodes, base.copyWith(decoration: TextDecoration.underline)));
        case 's':
        case 'del':
          out.addAll(_inline(n.nodes, base.copyWith(decoration: TextDecoration.lineThrough)));
        case 'small':
          out.addAll(_inline(n.nodes,
              base.copyWith(fontSize: (base.fontSize ?? 16) * 0.85, color: const Color(0xFF6B7485))));
        case 'code':
          out.addAll(_inline(n.nodes,
              base.copyWith(fontFamily: 'monospace', backgroundColor: const Color(0xFFF3F4F6))));
        case 'a':
          out.addAll(_inline(n.nodes,
              base.copyWith(color: colorEnlace, decoration: TextDecoration.underline)));
        case 'img':
          final src = n.attributes['src'] ?? '';
          if (src.isNotEmpty) {
            out.add(WidgetSpan(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.network(src, fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined)),
                ),
              ),
            ));
          }
        default:
          out.addAll(_inline(n.nodes, base));
      }
    }
    return out;
  }
}
