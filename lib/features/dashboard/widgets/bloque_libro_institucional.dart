import 'package:flutter/material.dart';
import '../../../services/contenido_web_service.dart';

/// Bloque del editor de catálogo web para libros institucionales.
///
/// Guarda en el documento de `catalogo_web`:
///   institucional      bool
///   campo_institucion  quién encarga el libro (se muestra como «Autoría»)
///   paginas_muestra    [url] en orden — páginas que se hojean en la web
///   contraportada_url  url — última cara del libro 3D
///
/// La portada es la imagen principal del libro (`imagen_url`): aquí se puede
/// subir también para tener las tres cosas juntas. La web (ficha del libro)
/// monta con todo esto un libro que se abre y se hojea.
class BloqueLibroInstitucional extends StatefulWidget {
  final String empresaId;
  final ContenidoWebService svc;
  final Color color;
  final bool institucional;
  final ValueChanged<bool> onInstitucional;
  final TextEditingController institucionCtrl;
  final List<String> paginas;
  final ValueChanged<List<String>> onPaginas;
  final String? contraportada;
  final ValueChanged<String?> onContraportada;
  final String? portada;
  final ValueChanged<String?> onPortada;

  const BloqueLibroInstitucional({
    super.key,
    required this.empresaId,
    required this.svc,
    required this.color,
    required this.institucional,
    required this.onInstitucional,
    required this.institucionCtrl,
    required this.paginas,
    required this.onPaginas,
    required this.contraportada,
    required this.onContraportada,
    required this.portada,
    required this.onPortada,
  });

  @override
  State<BloqueLibroInstitucional> createState() => _BloqueLibroInstitucionalState();
}

class _BloqueLibroInstitucionalState extends State<BloqueLibroInstitucional> {
  static const _carpeta = 'catalogo_web/muestra';
  // Las páginas se leen en la web: más resolución que una foto normal.
  static const double _ladoPagina = 1800;
  bool _subiendoPaginas = false;
  bool _subiendoContra = false;
  bool _subiendoPortada = false;
  String _progreso = '';

  void _aviso(String texto, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(texto),
      backgroundColor: error ? Colors.red : null,
      behavior: SnackBarBehavior.floating,
    ));
  }

  Future<void> _anadirPaginas() async {
    setState(() { _subiendoPaginas = true; _progreso = ''; });
    try {
      final urls = await widget.svc.subirMultiplesImagenes(
        widget.empresaId, _carpeta,
        maxLado: _ladoPagina,
        onProgreso: (hechas, total) {
          if (mounted) setState(() => _progreso = '$hechas/$total');
        },
      );
      if (urls.isEmpty) return;
      widget.onPaginas([...widget.paginas, ...urls]);
      _aviso('${urls.length} página${urls.length == 1 ? '' : 's'} añadida${urls.length == 1 ? '' : 's'}');
    } catch (e) {
      _aviso('Error al subir: $e', error: true);
    } finally {
      if (mounted) setState(() => _subiendoPaginas = false);
    }
  }

  Future<void> _subirContraportada() async {
    setState(() => _subiendoContra = true);
    try {
      final url = await widget.svc.subirImagenDesdeGaleria(
          widget.empresaId, _carpeta, maxLado: _ladoPagina);
      if (url != null) widget.onContraportada(url);
    } catch (e) {
      _aviso('Error al subir: $e', error: true);
    } finally {
      if (mounted) setState(() => _subiendoContra = false);
    }
  }

  Future<void> _subirPortada() async {
    setState(() => _subiendoPortada = true);
    try {
      final url = await widget.svc.subirImagenDesdeGaleria(
          widget.empresaId, 'catalogo_web', maxLado: _ladoPagina);
      if (url != null) widget.onPortada(url);
    } catch (e) {
      _aviso('Error al subir: $e', error: true);
    } finally {
      if (mounted) setState(() => _subiendoPortada = false);
    }
  }

  void _mover(int desde, int hasta) {
    final lista = [...widget.paginas];
    if (hasta < 0 || hasta >= lista.length) return;
    final p = lista.removeAt(desde);
    lista.insert(hasta, p);
    widget.onPaginas(lista);
  }

  void _quitar(int i) {
    final lista = [...widget.paginas]..removeAt(i);
    widget.onPaginas(lista);
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SwitchListTile(
        value: widget.institucional,
        onChanged: widget.onInstitucional,
        title: const Text('🏛 Libro institucional', style: TextStyle(fontSize: 13)),
        subtitle: Text(
          widget.institucional
              ? 'En la web: sin precio ni tienda, botón «Hablemos de tu proyecto» y libro para hojear'
              : 'Encargado por un ayuntamiento, asociación o colegio',
          style: TextStyle(fontSize: 11, color: Colors.grey[500])),
        contentPadding: EdgeInsets.zero,
        activeThumbColor: color,
      ),
      if (widget.institucional) ...[
        const Divider(height: 1),
        TextField(
          controller: widget.institucionCtrl,
          decoration: const InputDecoration(
            labelText: 'Institución que lo encarga',
            hintText: 'Ayuntamiento de Aldeire',
            border: InputBorder.none,
            contentPadding: EdgeInsets.symmetric(vertical: 10)),
        ),
        const Divider(height: 1),
        const SizedBox(height: 10),
        _titulo('Libro para hojear',
            'En la web se ve como un libro que se abre: portada, páginas y contraportada.'),
        const SizedBox(height: 10),
        Wrap(spacing: 24, runSpacing: 12, children: [
          _tapa(
            nombre: 'Portada',
            url: widget.portada,
            subiendo: _subiendoPortada,
            onSubir: _subirPortada,
            onQuitar: () => widget.onPortada(null),
          ),
          _tapa(
            nombre: 'Contraportada',
            url: widget.contraportada,
            subiendo: _subiendoContra,
            onSubir: _subirContraportada,
            onQuitar: () => widget.onContraportada(null),
          ),
        ]),
        const SizedBox(height: 16),
        _titulo('Páginas para hojear',
            'Puedes elegir varias a la vez. Se añaden en orden; muévelas con las flechas.'),
        const SizedBox(height: 8),
        if (widget.paginas.isNotEmpty)
          SizedBox(
            height: 162,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: widget.paginas.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (_, i) => _miniatura(i),
            ),
          ),
        const SizedBox(height: 6),
        _botonSubir(
          subiendo: _subiendoPaginas,
          textoSubiendo: _progreso.isEmpty ? 'Subiendo…' : 'Subiendo $_progreso…',
          texto: widget.paginas.isEmpty ? 'Añadir páginas' : 'Añadir más páginas',
          icono: Icons.add_photo_alternate_outlined,
          onTap: _anadirPaginas,
        ),
        const SizedBox(height: 10),
      ],
    ]);
  }

  Widget _titulo(String t, String ayuda) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(t, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600,
          color: Color(0xFF0F172A))),
      const SizedBox(height: 2),
      Text(ayuda, style: TextStyle(fontSize: 11, color: Colors.grey[500])),
    ],
  );

  Widget _miniatura(int i) {
    final ultimo = i == widget.paginas.length - 1;
    return Column(children: [
      Stack(children: [
        _imagen(widget.paginas[i], 80, 112),
        Positioned(
          top: 2, right: 2,
          child: InkWell(
            onTap: () => _quitar(i),
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
              child: const Icon(Icons.close, size: 14, color: Colors.red),
            ),
          ),
        ),
        Positioned(
          left: 4, bottom: 4,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(4)),
            child: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontSize: 11)),
          ),
        ),
      ]),
      Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(
          tooltip: 'Mover antes',
          visualDensity: VisualDensity.compact,
          iconSize: 18,
          onPressed: i == 0 ? null : () => _mover(i, i - 1),
          icon: const Icon(Icons.chevron_left),
        ),
        IconButton(
          tooltip: 'Mover después',
          visualDensity: VisualDensity.compact,
          iconSize: 18,
          onPressed: ultimo ? null : () => _mover(i, i + 1),
          icon: const Icon(Icons.chevron_right),
        ),
      ]),
    ]);
  }

  Widget _imagen(String? url, double w, double h) => ClipRRect(
    borderRadius: BorderRadius.circular(6),
    child: url != null && url.isNotEmpty
        ? Image.network(url, width: w, height: h, fit: BoxFit.cover,
            errorBuilder: (_, _, _) => _hueco(w, h))
        : _hueco(w, h),
  );

  Widget _hueco(double w, double h) => Container(
    width: w, height: h,
    color: widget.color.withValues(alpha: 0.08),
    child: Icon(Icons.menu_book_outlined, color: widget.color.withValues(alpha: 0.4)),
  );

  Widget _tapa({required String nombre, required String? url, required bool subiendo,
      required VoidCallback onSubir, required VoidCallback onQuitar}) {
    final hay = url != null && url.isNotEmpty;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      _imagen(url, 66, 92),
      const SizedBox(width: 10),
      Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(nombre, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        _botonSubir(
          subiendo: subiendo,
          texto: hay ? 'Cambiar' : 'Subir ${nombre.toLowerCase()}',
          icono: Icons.upload_rounded,
          onTap: onSubir,
        ),
        if (hay)
          TextButton(
            onPressed: onQuitar,
            style: TextButton.styleFrom(foregroundColor: Colors.red,
                padding: const EdgeInsets.symmetric(horizontal: 4), minimumSize: const Size(0, 32)),
            child: const Text('Quitar', style: TextStyle(fontSize: 12)),
          ),
      ]),
    ]);
  }

  Widget _botonSubir({required bool subiendo, required String texto,
      required IconData icono, required VoidCallback onTap, String textoSubiendo = 'Subiendo…'}) =>
      OutlinedButton.icon(
        onPressed: subiendo ? null : onTap,
        icon: subiendo
            ? const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2))
            : Icon(icono, size: 15),
        label: Text(subiendo ? textoSubiendo : texto, style: const TextStyle(fontSize: 12)),
        style: OutlinedButton.styleFrom(
          foregroundColor: widget.color,
          side: BorderSide(color: widget.color),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          minimumSize: Size.zero,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      );
}
