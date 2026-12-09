import 'package:flutter/material.dart';
import '../../../services/contenido_web_service.dart';
import '../../../domain/modelos/seccion_web.dart';

// ═════════════════════════════════════════════════════════════════════════════
// CATEGORÍAS DEL BLOG — ventana emergente para crear, renombrar, ordenar,
// borrar y (desde el editor) elegir la categoría de un artículo.
// Firestore: empresas/{empresaId}/blog_categorias/{catId}
// La web pinta cada categoría con su nombre y la filtra con ?categoria={slug}.
// ═════════════════════════════════════════════════════════════════════════════

/// Convierte un nombre en un slug de URL: «Ayudas y subvenciones» → «ayudas-y-subvenciones».
String slugCategoriaBlog(String nombre) => nombre
    .toLowerCase()
    .replaceAll(RegExp(r'[áàäâ]'), 'a')
    .replaceAll(RegExp(r'[éèëê]'), 'e')
    .replaceAll(RegExp(r'[íìïî]'), 'i')
    .replaceAll(RegExp(r'[óòöô]'), 'o')
    .replaceAll(RegExp(r'[úùüû]'), 'u')
    .replaceAll('ñ', 'n')
    .replaceAll('ç', 'c')
    .replaceAll(RegExp(r'[^a-z0-9\s-]'), '')
    .trim()
    .replaceAll(RegExp(r'[\s-]+'), '-')
    .replaceAll(RegExp(r'^-+|-+$'), '');

/// Error de nombre (vacío o repetido) o null si se puede usar.
String? _errorNombre(String nombre, List<CategoriaBlog> existentes, {String? exceptoId}) {
  final slug = slugCategoriaBlog(nombre);
  if (nombre.trim().isEmpty || slug.isEmpty) return 'Escribe un nombre para la categoría.';
  final repetida = existentes.any((c) =>
      c.id != exceptoId &&
      (c.slug == slug || c.nombre.trim().toLowerCase() == nombre.trim().toLowerCase()));
  return repetida ? 'Ya tienes una categoría con ese nombre.' : null;
}

/// Crea una categoría con [nombre] al final de la lista. Devuelve la creada.
Future<CategoriaBlog> crearCategoriaBlog(ContenidoWebService svc, String empresaId,
    String nombre, List<CategoriaBlog> existentes) async {
  final orden = existentes.fold<int>(0, (m, c) => c.orden > m ? c.orden : m) + 1;
  final nueva = CategoriaBlog(
      id: '', nombre: nombre.trim(), slug: slugCategoriaBlog(nombre), orden: orden);
  final id = await svc.guardarCategoria(empresaId, nueva);
  return CategoriaBlog(id: id, nombre: nueva.nombre, slug: nueva.slug, orden: orden);
}

/// Busca la categoría [nombre] (por nombre o slug) y la crea si no existe.
/// Devuelve la categoría, la lista actualizada y si se ha creado.
Future<({CategoriaBlog cat, List<CategoriaBlog> todas, bool creada})> categoriaParaImportar(
    ContenidoWebService svc, String empresaId, String nombre) async {
  final cats = await svc.obtenerCategorias(empresaId).first;
  final slug = slugCategoriaBlog(nombre);
  final hay = cats.where((c) =>
      c.slug == slug || c.nombre.trim().toLowerCase() == nombre.trim().toLowerCase()).firstOrNull;
  if (hay != null) return (cat: hay, todas: cats, creada: false);
  final nueva = await crearCategoriaBlog(svc, empresaId, nombre, cats);
  return (cat: nueva, todas: [...cats, nueva], creada: true);
}

/// Abre la ventana de categorías. Con [elegir] cada categoría se puede tocar
/// para asignarla: devuelve la elegida, o una con id vacío si se elige
/// «Sin categoría». Devuelve null si se cierra sin elegir.
Future<CategoriaBlog?> mostrarCategoriasBlog(
  BuildContext context, {
  required String empresaId,
  required ContenidoWebService svc,
  Color color = const Color(0xFF2563EB),
  bool elegir = false,
  String? seleccionadaId,
}) {
  return showDialog<CategoriaBlog>(
    context: context,
    builder: (_) => _DialogoCategorias(
      empresaId: empresaId,
      svc: svc,
      color: color,
      elegir: elegir,
      seleccionadaId: seleccionadaId,
    ),
  );
}

/// Ventana pequeña para crear una categoría (o renombrar [cat]).
/// Devuelve la categoría guardada, con su id, o null si se cancela.
Future<CategoriaBlog?> abrirFormularioCategoriaBlog(
  BuildContext context, {
  required String empresaId,
  required ContenidoWebService svc,
  required List<CategoriaBlog> existentes,
  required Color color,
  CategoriaBlog? cat,
}) {
  final ctrl = TextEditingController(text: cat?.nombre ?? '');
  String? error;
  var guardando = false;
  return showDialog<CategoriaBlog>(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, setD) {
      Future<void> guardar() async {
        final e = _errorNombre(ctrl.text, existentes, exceptoId: cat?.id);
        if (e != null) return setD(() => error = e);
        setD(() { guardando = true; error = null; });
        try {
          final CategoriaBlog res;
          if (cat == null) {
            res = await crearCategoriaBlog(svc, empresaId, ctrl.text, existentes);
          } else {
            res = cat.copyWith(nombre: ctrl.text.trim(), slug: slugCategoriaBlog(ctrl.text));
            await svc.guardarCategoria(empresaId, res);
          }
          if (ctx.mounted) Navigator.pop(ctx, res);
        } catch (e) {
          debugPrint('[blog] Error guardando categoría: $e');
          setD(() { guardando = false; error = 'No se ha podido guardar. Revisa la conexión.'; });
        }
      }

      return AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(cat == null ? 'Nueva categoría' : 'Renombrar categoría'),
        content: SizedBox(
          width: 380,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextField(
              controller: ctrl,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: 'Nombre (p. ej. Normativa, Hostelería…)',
                border: const OutlineInputBorder(),
                errorText: error,
              ),
              onChanged: (_) => setD(() => error = null),
              onSubmitted: (_) => guardando ? null : guardar(),
            ),
            const SizedBox(height: 8),
            Text('En la web: blog?categoria=${slugCategoriaBlog(ctrl.text)}',
                style: TextStyle(fontSize: 12, color: Colors.grey[600])),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(
            onPressed: guardando ? null : guardar,
            style: FilledButton.styleFrom(backgroundColor: color),
            child: Text(cat == null ? 'Crear' : 'Guardar'),
          ),
        ],
      );
    }),
  ).whenComplete(ctrl.dispose);
}

class _DialogoCategorias extends StatefulWidget {
  final String empresaId;
  final ContenidoWebService svc;
  final Color color;
  final bool elegir;
  final String? seleccionadaId;

  const _DialogoCategorias({
    required this.empresaId,
    required this.svc,
    required this.color,
    required this.elegir,
    this.seleccionadaId,
  });

  @override
  State<_DialogoCategorias> createState() => _DialogoCategoriasState();
}

class _DialogoCategoriasState extends State<_DialogoCategorias> {
  late final Stream<List<CategoriaBlog>> _stream =
      widget.svc.obtenerCategorias(widget.empresaId);
  final _nuevaCtrl = TextEditingController();
  final _renCtrl = TextEditingController();
  String? _error;
  String? _editando;   // id de la categoría que se está renombrando
  String? _borrando;   // id de la que pide confirmación para borrar
  bool _ocupado = false;

  @override
  void dispose() {
    _nuevaCtrl.dispose();
    _renCtrl.dispose();
    super.dispose();
  }

  void _aviso(String t, {bool error = false}) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
      content: Text(t),
      backgroundColor: error ? Colors.red : null,
      behavior: SnackBarBehavior.floating,
    ));
  }

  Future<void> _tarea(Future<void> Function() f) async {
    if (_ocupado) return;
    setState(() => _ocupado = true);
    try {
      await f();
    } catch (e) {
      _aviso('$e'.replaceFirst('Exception: ', ''), error: true);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _crear(List<CategoriaBlog> cats) async {
    final e = _errorNombre(_nuevaCtrl.text, cats);
    if (e != null) return setState(() => _error = e);
    await _tarea(() async {
      final c = await crearCategoriaBlog(widget.svc, widget.empresaId, _nuevaCtrl.text, cats);
      _nuevaCtrl.clear();
      if (!mounted) return;
      setState(() => _error = null);
      // Desde el editor, la recién creada queda asignada al artículo.
      if (widget.elegir) Navigator.pop(context, c);
    });
  }

  Future<void> _renombrar(CategoriaBlog c, List<CategoriaBlog> cats) async {
    final e = _errorNombre(_renCtrl.text, cats, exceptoId: c.id);
    if (e != null) return setState(() => _error = e);
    await _tarea(() async {
      await widget.svc.guardarCategoria(widget.empresaId,
          c.copyWith(nombre: _renCtrl.text.trim(), slug: slugCategoriaBlog(_renCtrl.text)));
      if (mounted) setState(() { _editando = null; _error = null; });
    });
  }

  Future<void> _mover(List<CategoriaBlog> cats, int i, int d) => _tarea(() async {
        final lista = [...cats];
        final c = lista.removeAt(i);
        lista.insert(i + d, c);
        for (var k = 0; k < lista.length; k++) {
          if (lista[k].orden != k + 1) {
            await widget.svc.guardarCategoria(widget.empresaId, lista[k].copyWith(orden: k + 1));
          }
        }
      });

  Future<void> _borrar(CategoriaBlog c) => _tarea(() async {
        await widget.svc.eliminarCategoria(widget.empresaId, c.id);
        if (mounted) setState(() => _borrando = null);
      });

  @override
  Widget build(BuildContext context) {
    final alto = MediaQuery.sizeOf(context).height;
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 520, maxHeight: alto * 0.85),
        child: StreamBuilder<List<CategoriaBlog>>(
          stream: _stream,
          builder: (context, snap) {
            final cats = snap.data ?? const <CategoriaBlog>[];
            return Column(mainAxisSize: MainAxisSize.min, children: [
              _cabecera(),
              _crearFila(cats),
              const Divider(height: 1),
              Flexible(child: _lista(snap, cats)),
            ]);
          },
        ),
      ),
    );
  }

  Widget _cabecera() => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 8, 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.elegir ? 'Elige la categoría' : 'Categorías del blog',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text('Cada categoría sale en el blog de tu web como un filtro.',
                  style: TextStyle(fontSize: 13, color: Colors.grey[600])),
            ]),
          ),
          IconButton(
            tooltip: 'Cerrar',
            icon: const Icon(Icons.close_rounded),
            onPressed: () => Navigator.pop(context),
          ),
        ]),
      );

  Widget _crearFila(List<CategoriaBlog> cats) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: TextField(
                controller: _nuevaCtrl,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  hintText: 'Nueva categoría (p. ej. Hostelería)',
                  isDense: true,
                  prefixIcon: const Icon(Icons.add_rounded, size: 20),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onChanged: (_) { if (_error != null) setState(() => _error = null); },
                onSubmitted: (_) => _crear(cats),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: _ocupado ? null : () => _crear(cats),
              style: FilledButton.styleFrom(
                backgroundColor: widget.color,
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: const Text('Crear'),
            ),
          ]),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 12.5)),
            ),
        ]),
      );

  Widget _lista(AsyncSnapshot<List<CategoriaBlog>> snap, List<CategoriaBlog> cats) {
    if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.symmetric(vertical: 6),
      children: [
        if (widget.elegir)
          _filaElegible(
            titulo: 'Sin categoría',
            sub: 'El artículo sale solo en «Todas»',
            seleccionada: (widget.seleccionadaId ?? '').isEmpty,
            onTap: () => Navigator.pop(context,
                const CategoriaBlog(id: '', nombre: '', slug: '')),
          ),
        if (cats.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
            child: Text(
              'Todavía no hay categorías. Escribe un nombre arriba y pulsa Crear.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey[600], fontSize: 13.5),
            ),
          ),
        for (var i = 0; i < cats.length; i++) _fila(cats, i),
      ],
    );
  }

  Widget _filaElegible({
    required String titulo,
    required String sub,
    required bool seleccionada,
    required VoidCallback onTap,
  }) =>
      ListTile(
        onTap: onTap,
        leading: Icon(seleccionada ? Icons.radio_button_checked : Icons.radio_button_off,
            color: seleccionada ? widget.color : Colors.grey[400]),
        title: Text(titulo, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(sub, style: TextStyle(fontSize: 12, color: Colors.grey[500])),
      );

  Widget _fila(List<CategoriaBlog> cats, int i) {
    final c = cats[i];
    if (_editando == c.id) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 6, 12, 6),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: _renCtrl,
              autofocus: true,
              decoration: InputDecoration(
                isDense: true,
                labelText: 'Nuevo nombre',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onSubmitted: (_) => _renombrar(c, cats),
            ),
          ),
          IconButton(
            tooltip: 'Guardar',
            icon: Icon(Icons.check_rounded, color: widget.color),
            onPressed: _ocupado ? null : () => _renombrar(c, cats),
          ),
          IconButton(
            tooltip: 'Cancelar',
            icon: const Icon(Icons.close_rounded),
            onPressed: () => setState(() { _editando = null; _error = null; }),
          ),
        ]),
      );
    }
    if (_borrando == c.id) {
      return Container(
        color: const Color(0xFFFEF2F2),
        padding: const EdgeInsets.fromLTRB(20, 8, 12, 8),
        child: Row(children: [
          Expanded(
            child: Text('¿Borrar «${c.nombre}»? Solo se puede si no tiene artículos.',
                style: const TextStyle(fontSize: 13.5)),
          ),
          TextButton(onPressed: () => setState(() => _borrando = null), child: const Text('No')),
          FilledButton(
            onPressed: _ocupado ? null : () => _borrar(c),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Borrar'),
          ),
        ]),
      );
    }
    final sel = widget.elegir && widget.seleccionadaId == c.id;
    return InkWell(
      onTap: widget.elegir ? () => Navigator.pop(context, c) : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 2, 8, 2),
        child: Row(children: [
          if (widget.elegir)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Icon(sel ? Icons.radio_button_checked : Icons.radio_button_off,
                  color: sel ? widget.color : Colors.grey[400]),
            )
          else
            Column(mainAxisSize: MainAxisSize.min, children: [
              _flecha(Icons.keyboard_arrow_up_rounded, 'Subir',
                  i == 0 ? null : () => _mover(cats, i, -1)),
              _flecha(Icons.keyboard_arrow_down_rounded, 'Bajar',
                  i == cats.length - 1 ? null : () => _mover(cats, i, 1)),
            ]),
          const SizedBox(width: 4),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(c.nombre, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                Text('blog?categoria=${c.slug}',
                    style: TextStyle(fontSize: 11.5, color: Colors.grey[500])),
              ]),
            ),
          ),
          IconButton(
            tooltip: 'Renombrar',
            icon: Icon(Icons.edit_outlined, size: 20, color: widget.color),
            onPressed: () => setState(() {
              _editando = c.id;
              _borrando = null;
              _renCtrl.text = c.nombre;
            }),
          ),
          IconButton(
            tooltip: 'Borrar',
            icon: const Icon(Icons.delete_outline, size: 20, color: Colors.red),
            onPressed: () => setState(() { _borrando = c.id; _editando = null; }),
          ),
        ]),
      ),
    );
  }

  Widget _flecha(IconData icon, String tip, VoidCallback? onTap) => SizedBox(
        width: 32,
        height: 24,
        child: IconButton(
          tooltip: tip,
          padding: EdgeInsets.zero,
          iconSize: 20,
          icon: Icon(icon),
          onPressed: _ocupado ? null : onTap,
        ),
      );
}
