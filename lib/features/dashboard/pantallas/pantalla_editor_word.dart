import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/providers/app_config_provider.dart';
import '../../../services/contenido_web_service.dart';
import '../../../domain/modelos/seccion_web.dart';
import 'package:flutter_quill_delta_from_html/flutter_quill_delta_from_html.dart';
import 'package:markdown/markdown.dart' as md;
import 'blog/blog_campos.dart';
import 'blog/blog_html.dart';
import 'blog/blog_importar.dart';
import 'pantalla_categorias_blog.dart';

// ── Embed builder para imágenes en Quill ─────────────────────────────────────
class _ImageEmbedBuilder extends EmbedBuilder {
  const _ImageEmbedBuilder();

  @override
  String get key => BlockEmbed.imageType;

  @override
  bool get expanded => false;

  @override
  Widget build(BuildContext context, EmbedContext embedContext) {
    final url = embedContext.node.value.data as String? ?? '';
    if (url.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.network(url, fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => Container(
              height: 80, color: const Color(0xFFF3F4F6),
              child: const Center(child: Icon(Icons.broken_image_outlined,
                  color: Color(0xFFD1D5DB))),
            )),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Editor Word — WYSIWYG, lo que escribes es lo que se publica
// ─────────────────────────────────────────────────────────────────────────────

class PantallaEditorWord extends StatefulWidget {
  final String empresaId;
  final ContenidoWebService svc;
  final EntradaBlog? entrada;
  final List<CategoriaBlog> categorias;
  final VoidCallback? onGuardado;
  final VoidCallback? onCancelar;

  const PantallaEditorWord({
    super.key,
    required this.empresaId,
    required this.svc,
    required this.categorias,
    this.entrada,
    this.onGuardado,
    this.onCancelar,
  });

  @override
  State<PantallaEditorWord> createState() => _PantallaEditorWordState();
}

class _PantallaEditorWordState extends State<PantallaEditorWord> {
  // ── Controladores ────────────────────────────────────────────────────────
  final _scrollCtrl        = ScrollController();
  final _editorScrollCtrl  = ScrollController();
  final _editorFocusNode   = FocusNode();
  // Nodo y scroll separados para la vista preview (nunca deben compartirse con el editor)
  final _previewFocusNode  = FocusNode();
  final _previewScrollCtrl = ScrollController();
  final _tituloCtrl   = TextEditingController();
  final _resumenCtrl  = TextEditingController();
  final _autorCtrl    = TextEditingController();
  final _slugCtrl     = TextEditingController();
  final _etiquetaCtrl = TextEditingController();
  final _videoUrlCtrl = TextEditingController();
  final _audioUrlCtrl = TextEditingController();
  late QuillController _quillCtrl;
  // SEO, imagen y preguntas frecuentes
  final _metaTituloCtrl = TextEditingController();
  final _metaDescCtrl   = TextEditingController();
  final _keywordCtrl    = TextEditingController();
  final _imagenAltCtrl  = TextEditingController();
  List<String>       _keywords = [];
  List<PreguntaBlog> _faq      = [];
  // Contenido en HTML (artículos importados o subidos desde fuera): se edita
  // como código y se ve tal cual sale en la web, sin perder tablas ni formato.
  bool  _modoHtml      = false;
  bool  _verCodigoHtml = false;
  final _htmlCtrl      = TextEditingController();
  // Categorías conocidas (las que llegan más las creadas desde aquí)
  late List<CategoriaBlog> _categorias = [...widget.categorias];

  // ── Estado ───────────────────────────────────────────────────────────────
  String?      _imagenUrl;
  List<String> _imagenes          = [];   // fotos del carrusel de portada
  int          _carouselPage      = 0;
  final        _portadaPageCtrl   = PageController();
  bool         _subiendoImgExtra  = false;
  bool         _subiendoAudio     = false;
  List<String> _etiquetas        = [];
  EstadoBlog   _estado           = EstadoBlog.borrador;
  String       _categoriaId      = '';
  String       _tipo             = 'articulo';
  DateTime     _fechaPublicacion = DateTime.now();
  String?      _autorId;
  String?      _libroId;
  bool         _preview          = false;
  bool         _guardando        = false;
  bool         _subiendoImg      = false;
  bool         _slugManual       = false;
  bool         _slugOk           = true;
  Timer?       _slugTimer;
  Timer?       _autoguardadoTimer;
  DateTime?    _ultimoAutoguardado;
  bool         _autoguardadoPendiente = false;
  String       _guardadoId           = '';
  // Estado y fecha tal como están guardados (para saber si hay que fijar fecha)
  EstadoBlog   _estadoGuardado       = EstadoBlog.borrador;
  bool         _fechaCambiada        = false;

  bool get _esNuevo => _guardadoId.isEmpty;
  int  get _palabras {
    if (_modoHtml) return palabrasDeHtml(_htmlCtrl.text);
    final txt = _quillCtrl.document.toPlainText().trim();
    return txt.isEmpty ? 0 : txt.split(RegExp(r'\s+')).length;
  }

  /// HTML que se publica en la web con el contenido actual.
  String get _htmlActual => _modoHtml
      ? limpiarHtmlBlog(_htmlCtrl.text)
      : _autoLinkVideo(_deltaToHtml(_quillCtrl.document.toDelta().toJson()),
          _videoUrlCtrl.text.trim().isEmpty ? null : _videoUrlCtrl.text.trim());
  int get _minLectura => (_palabras / 200).ceil().clamp(1, 99);

  // ═══════════════════════════════════════════════════════════════════════
  @override
  void initState() {
    super.initState();
    final contenido = widget.entrada?.contenido ?? '';
    _modoHtml = esContenidoHtml(contenido);
    if (_modoHtml) _htmlCtrl.text = contenido;
    _quillCtrl = _modoHtml ? QuillController.basic() : _inicializarQuill(contenido);

    _guardadoId = widget.entrada?.id ?? '';
    if (widget.entrada != null) {
      final e = widget.entrada!;
      _tituloCtrl.text  = e.titulo;
      _slugCtrl.text    = e.slug;
      _resumenCtrl.text = e.resumen;
      _autorCtrl.text   = e.autor;
      _etiquetas         = List.from(e.etiquetas);
      _imagenUrl         = e.imagenUrl;
      _imagenes          = List.from(e.imagenes);
      _videoUrlCtrl.text = e.videoUrl ?? '';
      _audioUrlCtrl.text = e.audioUrl ?? '';
      _estado            = e.estado;
      _categoriaId      = e.categoriaId;
      _autorId           = e.autorId;
      _libroId           = e.libroId;
      _tipo             = e.tipo.isEmpty ? 'articulo' : e.tipo;
      _fechaPublicacion = e.fechaPublicacion;
      _slugManual       = e.slug.isNotEmpty;
      _estadoGuardado   = e.estado;
      _metaTituloCtrl.text = e.seoMetaTitle;
      _metaDescCtrl.text   = e.seoMetaDescription;
      _keywords            = List.from(e.seoKeywords);
      _imagenAltCtrl.text  = e.imagenAlt;
      _faq                 = List.from(e.faq);
    }
    _ultimoTextoCtrl = _firmaCtrls;
    for (final c in [_resumenCtrl, _autorCtrl, _metaTituloCtrl, _metaDescCtrl,
                     _imagenAltCtrl, _htmlCtrl, _videoUrlCtrl, _audioUrlCtrl]) {
      c.addListener(_marcarCambios);
    }

    // Un artículo nuevo que ya llega relleno (importado) cuenta como cambio.
    if (_esNuevo && _tituloCtrl.text.trim().isNotEmpty) _autoguardadoPendiente = true;
    _tituloCtrl.addListener(_onTituloChanged);
    _slugCtrl.addListener(_onSlugChanged);
    _escucharQuill();
    // Autoguardado silencioso cada 45 segundos si hay cambios
    _autoguardadoTimer = Timer.periodic(const Duration(seconds: 45), (_) {
      if (mounted && _autoguardadoPendiente && _tituloCtrl.text.trim().isNotEmpty) {
        _autoguardar();
      }
    });
  }

  String _ultimoTextoCtrl = '';
  String get _firmaCtrls => [_resumenCtrl, _autorCtrl, _metaTituloCtrl, _metaDescCtrl,
      _imagenAltCtrl, _htmlCtrl, _videoUrlCtrl, _audioUrlCtrl].map((c) => c.text).join('\u0000');

  void _marcarCambios() {
    // Los listeners saltan también al mover el cursor: solo cuenta si cambia el texto.
    final firma = _firmaCtrls;
    if (firma == _ultimoTextoCtrl) return;
    _ultimoTextoCtrl = firma;
    if (mounted) setState(() => _autoguardadoPendiente = true);
  }

  // Solo los cambios del texto cuentan (mover el cursor no).
  StreamSubscription<DocChange>? _quillSub;
  void _escucharQuill() {
    _quillSub?.cancel();
    // Redibujar la barra (negrita activa, etc.) al mover el cursor.
    _quillCtrl.addListener(() { if (mounted) setState(() {}); });
    _quillSub = _quillCtrl.document.changes.listen((_) {
      if (mounted && !_autoguardadoPendiente) setState(() => _autoguardadoPendiente = true);
    });
  }

  QuillController _inicializarQuill(String? contenido) {
    if (contenido == null || contenido.trim().isEmpty) {
      return QuillController.basic();
    }
    // Intentar cargar como Delta JSON (artículos guardados con Quill)
    try {
      final json = jsonDecode(contenido);
      if (json is List) {
        final doc = Document.fromJson(json);
        return QuillController(
          document: doc,
          selection: const TextSelection.collapsed(offset: 0),
        );
      }
    } catch (_) {}
    // Markdown (artículos antiguos): se convierte con su formato.
    try {
      final html = md.markdownToHtml(contenido, extensionSet: md.ExtensionSet.gitHubWeb);
      final delta = HtmlToDelta().convert(limpiarHtmlBlog(html));
      if (delta.isNotEmpty) {
        return QuillController(
          document: Document.fromDelta(delta),
          selection: const TextSelection.collapsed(offset: 0),
        );
      }
    } catch (_) {}
    // Último recurso: texto plano legible
    final plain = _contenidoToPlainText(contenido);
    final doc = Document();
    if (plain.isNotEmpty) doc.insert(0, plain);
    return QuillController(
      document: doc,
      selection: const TextSelection.collapsed(offset: 0),
    );
  }

  static String _contenidoToPlainText(String input) {
    // Si parece HTML, convertir etiquetas a saltos de línea y eliminar tags
    if (input.contains('<')) {
      return input
          .replaceAll(RegExp(r'<script[^>]*>[\s\S]*?</script>', caseSensitive: false), '')
          .replaceAll(RegExp(r'<style[^>]*>[\s\S]*?</style>',   caseSensitive: false), '')
          .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
          .replaceAll(RegExp(r'</p>',      caseSensitive: false), '\n')
          .replaceAll(RegExp(r'</h[1-6]>', caseSensitive: false), '\n')
          .replaceAll(RegExp(r'</li>',     caseSensitive: false), '\n')
          .replaceAll(RegExp(r'</div>',    caseSensitive: false), '\n')
          .replaceAll(RegExp(r'</blockquote>', caseSensitive: false), '\n')
          .replaceAll(RegExp(r'<[^>]+>'), '')
          .replaceAll('&amp;',  '&')
          .replaceAll('&lt;',   '<')
          .replaceAll('&gt;',   '>')
          .replaceAll('&nbsp;', ' ')
          .replaceAll('&quot;', '"')
          .replaceAll('&#39;',  "'")
          .replaceAll('&apos;', "'")
          .replaceAll(RegExp(r'\n{3,}'), '\n\n')
          .trim();
    }
    // Si parece Markdown, limpiar marcadores
    return input
        .replaceAll('**', '')
        .replaceAll(RegExp(r'(?<!\w)_(?!\w)'), '')
        .replaceAll(RegExp(r'^#{1,3} ', multiLine: true), '')
        .replaceAll(RegExp(r'^> ', multiLine: true), '')
        .replaceAll(RegExp(r'^- ', multiLine: true), '')
        .replaceAll('---', '')
        .trim();
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    _editorScrollCtrl.dispose();
    _editorFocusNode.dispose();
    _previewFocusNode.dispose();
    _previewScrollCtrl.dispose();
    _tituloCtrl.dispose();
    _resumenCtrl.dispose();
    _autorCtrl.dispose();
    _slugCtrl.dispose();
    _etiquetaCtrl.dispose();
    _videoUrlCtrl.dispose();
    _audioUrlCtrl.dispose();
    _quillSub?.cancel();
    _quillCtrl.dispose();
    _metaTituloCtrl.dispose();
    _metaDescCtrl.dispose();
    _keywordCtrl.dispose();
    _imagenAltCtrl.dispose();
    _htmlCtrl.dispose();
    _portadaPageCtrl.dispose();
    _slugTimer?.cancel();
    _autoguardadoTimer?.cancel();
    super.dispose();
  }

  void _onTituloChanged() {
    if (!_slugManual) {
      final s = widget.svc.slugFromTituloPublic(_tituloCtrl.text);
      if (_slugCtrl.text != s) _slugCtrl.text = s;
    }
    if (mounted) setState(() => _autoguardadoPendiente = true);
  }

  void _onSlugChanged() {
    _slugTimer?.cancel();
    _slugTimer = Timer(const Duration(milliseconds: 600), () async {
      if (_slugCtrl.text.isEmpty) return;
      final ok = await widget.svc.slugDisponible(
          widget.empresaId, _slugCtrl.text,
          excludeId: _guardadoId.isEmpty ? null : _guardadoId);
      if (mounted) setState(() => _slugOk = ok);
    });
  }

  // ── Imagen ───────────────────────────────────────────────────────────────

  Future<void> _subirPortada() async {
    setState(() => _subiendoImg = true);
    final url = await widget.svc.subirImagenDesdeGaleria(widget.empresaId, 'blog/portadas');
    if (mounted) setState(() { if (url != null) _imagenUrl = url; _subiendoImg = false; });
  }

  Future<void> _subirFotoCarrusel() async {
    setState(() => _subiendoImgExtra = true);
    final url = await widget.svc.subirImagenDesdeGaleria(widget.empresaId, 'blog/portadas');
    if (mounted) setState(() {
      if (url != null) _imagenes.add(url);
      _subiendoImgExtra = false;
    });
  }

  Future<void> _insertarImagenEnContenido() async {
    final url = await widget.svc.subirImagenDesdeGaleria(widget.empresaId, 'blog/imagenes');
    if (url != null && mounted) {
      final idx = _quillCtrl.selection.baseOffset;
      _quillCtrl.document.insert(idx, BlockEmbed.image(url));
    }
  }

  // ── Guardar ──────────────────────────────────────────────────────────────

  /// Sale del editor. Borradores y programados se guardan solos; un artículo
  /// publicado con cambios pregunta antes, porque guardar lo cambia en la web.
  Future<void> _salirConBorrador(BuildContext context) async {
    final titulo = _tituloCtrl.text.trim();
    final hayCambios = _autoguardadoPendiente || _fechaCambiada;
    if (titulo.isNotEmpty && hayCambios) {
      if (_estadoGuardado == EstadoBlog.publicado) {
        final r = await showDialog<String>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Tienes cambios sin guardar'),
            content: const Text('Este artículo está publicado. Si guardas, los cambios salen ya en la web.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, 'seguir'), child: const Text('Seguir editando')),
              TextButton(onPressed: () => Navigator.pop(ctx, 'descartar'),
                  child: const Text('Descartar', style: TextStyle(color: Colors.red))),
              FilledButton(onPressed: () => Navigator.pop(ctx, 'guardar'), child: const Text('Guardar y salir')),
            ],
          ),
        );
        if (r == null || r == 'seguir' || !context.mounted) return;
        if (r == 'guardar') {
          final ok = await _guardar(context, cerrar: false);
          if (!ok) return;
        }
      } else {
        await _autoguardar(); // silencioso — no muestra snackbar
      }
    }
    if (widget.onCancelar != null) {
      widget.onCancelar!();
    } else if (context.mounted) {
      Navigator.pop(context);
    }
  }

  EntradaBlog _construirEntrada(EstadoBlog estado) {
    final videoUrl = _videoUrlCtrl.text.trim();
    final audioUrl = _audioUrlCtrl.text.trim();
    final slug = _slugCtrl.text.trim().isEmpty
        ? widget.svc.slugFromTituloPublic(_tituloCtrl.text)
        : _slugCtrl.text.trim();
    return EntradaBlog(
      id:                 _guardadoId,
      titulo:             _tituloCtrl.text.trim(),
      slug:               slug,
      resumen:            _resumenCtrl.text.trim(),
      contenido:          _modoHtml
          ? limpiarHtmlBlog(_htmlCtrl.text)
          : jsonEncode(_quillCtrl.document.toDelta().toJson()),
      imagenUrl:          _imagenUrl,
      imagenes:           _imagenes,
      estado:             estado,
      fechaPublicacion:   _fechaPublicacion,
      etiquetas:          _etiquetas,
      autor:              _autorCtrl.text.trim(),
      categoriaId:        _categoriaId,
      tipo:               _tipo,
      destacado:          widget.entrada?.destacado ?? false,
      visitas:            widget.entrada?.visitas ?? 0,
      videoUrl:           videoUrl.isEmpty ? null : videoUrl,
      audioUrl:           audioUrl.isEmpty ? null : audioUrl,
      autorId:            _autorId,
      libroId:            _libroId,
      seoMetaTitle:       _metaTituloCtrl.text.trim(),
      seoMetaDescription: _metaDescCtrl.text.trim(),
      seoKeywords:        _keywords,
      imagenAlt:          _imagenAltCtrl.text.trim(),
      faq:                _faq,
    );
  }

  /// Guardado silencioso de borradores y programados (nunca de publicados:
  /// esos cambios saldrían en la web sin que el usuario lo decida).
  Future<void> _autoguardar() async {
    if (_guardando || _estado == EstadoBlog.publicado) return;
    if (_tituloCtrl.text.trim().isEmpty) return;
    try {
      final fijar = _fechaCambiada || _esNuevo;
      final savedId = await widget.svc.guardarEntradaBlog(
          widget.empresaId, _construirEntrada(_estado),
          htmlContent: _htmlActual, fijarFecha: fijar);
      if (mounted) {
        if (_guardadoId.isEmpty && savedId.isNotEmpty) _guardadoId = savedId;
        setState(() {
          _autoguardadoPendiente = false;
          _ultimoAutoguardado = DateTime.now();
          _estadoGuardado = _estado;
          if (fijar) _fechaCambiada = false;
        });
      }
    } catch (_) {} // silencioso
  }

  /// Guarda con el estado elegido. [publicar] publica ya; [programarPara]
  /// deja el artículo programado para esa fecha. Devuelve true si guardó.
  Future<bool> _guardar(BuildContext context,
      {bool publicar = false, DateTime? programarPara, bool cerrar = true}) async {
    final messenger = ScaffoldMessenger.of(context);
    void error(String t) => messenger.showSnackBar(
        SnackBar(content: Text(t), backgroundColor: Colors.red, behavior: SnackBarBehavior.floating));
    if (_tituloCtrl.text.trim().isEmpty) {
      error('El artículo necesita un título');
      return false;
    }
    if (_slugCtrl.text.trim().isEmpty) {
      _slugCtrl.text = widget.svc.slugFromTituloPublic(_tituloCtrl.text);
    }
    setState(() => _guardando = true);
    final estadoAntes = _estado, fechaAntes = _fechaPublicacion;
    try {
      // Comprobar la dirección justo antes de guardar (no fiarse del aviso)
      final libre = await widget.svc.slugDisponible(widget.empresaId, _slugCtrl.text.trim(),
          excludeId: _guardadoId.isEmpty ? null : _guardadoId);
      if (!libre) {
        if (mounted) setState(() => _slugOk = false);
        error('Ya hay otro artículo con la dirección «${_slugCtrl.text.trim()}». Cámbiala en Configurar → Dirección.');
        return false;
      }
      var fijar = _fechaCambiada || _esNuevo;
      if (programarPara != null) {
        _estado = EstadoBlog.programado;
        _fechaPublicacion = programarPara;
        fijar = true;
      } else if (publicar) {
        // Un borrador o programado que se publica ahora sale con la fecha de
        // hoy, salvo que el usuario haya puesto otra a mano.
        if (_estadoGuardado != EstadoBlog.publicado && !_fechaCambiada) {
          _fechaPublicacion = DateTime.now();
        }
        fijar = fijar || _estadoGuardado != EstadoBlog.publicado;
        _estado = EstadoBlog.publicado;
      } else if (_estado == EstadoBlog.programado && !_fechaPublicacion.isAfter(DateTime.now())) {
        error('La fecha programada ya ha pasado. Elige otra o publica ahora.');
        return false;
      }
      final savedId = await widget.svc.guardarEntradaBlog(
          widget.empresaId, _construirEntrada(_estado),
          htmlContent: _htmlActual, fijarFecha: fijar);
      if (!mounted) return true;
      setState(() {
        if (_guardadoId.isEmpty && savedId.isNotEmpty) _guardadoId = savedId;
        _autoguardadoPendiente = false;
        _ultimoAutoguardado = DateTime.now();
        _estadoGuardado = _estado;
        _fechaCambiada = false;
        _slugOk = true;
      });
      messenger.showSnackBar(SnackBar(
        content: Text(switch (_estado) {
          EstadoBlog.publicado  => '✅ Publicado — ya sale en la web',
          EstadoBlog.programado => '🕐 Programado: se publicará el ${fechaHoraLegible(_fechaPublicacion)}',
          EstadoBlog.borrador   => '✅ Borrador guardado',
        }),
        backgroundColor: Colors.green,
        behavior: SnackBarBehavior.floating,
      ));
      // Al publicar o programar se vuelve a la lista; el borrador sigue abierto.
      if (cerrar && _estado != EstadoBlog.borrador) widget.onGuardado?.call();
      return true;
    } catch (e) {
      _estado = estadoAntes;
      _fechaPublicacion = fechaAntes;
      error('No se ha podido guardar: $e');
      return false;
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  /// Rellena el editor con un artículo preparado (JSON).
  Future<void> _importar(BuildContext context, Color color) async {
    final hayAlgo = _tituloCtrl.text.trim().isNotEmpty || _palabras > 0;
    if (hayAlgo) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('¿Sustituir el contenido?'),
          content: const Text('Lo que hay ahora en el editor se cambiará por el artículo importado.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sustituir')),
          ],
        ),
      );
      if (ok != true || !context.mounted) return;
    }
    final a = await pedirArticuloImportado(context, color);
    if (a == null || !mounted) return;
    String? catAviso;
    var catId = _categoriaId;
    if (a.categoria.isNotEmpty) {
      try {
        final r = await categoriaParaImportar(widget.svc, widget.empresaId, a.categoria);
        catId = r.cat.id;
        _categorias = r.todas;
        if (r.creada) catAviso = 'Categoría «${a.categoria}» creada';
      } catch (e) {
        catAviso = 'No se pudo poner la categoría «${a.categoria}»: elígela en Configurar';
      }
    }
    if (!mounted || !context.mounted) return;
    setState(() {
      _tituloCtrl.text = a.titulo;
      if (a.slug.isNotEmpty) {
        _slugManual = true;
        _slugCtrl.text = a.slug;
      }
      _resumenCtrl.text = a.resumen;
      _modoHtml = true;
      _verCodigoHtml = false;
      _htmlCtrl.text = a.html;
      _categoriaId = catId;
      _etiquetas = [...a.etiquetas];
      _metaTituloCtrl.text = a.metaTitulo;
      _metaDescCtrl.text = a.metaDescripcion;
      _keywords = [...a.keywords];
      _imagenAltCtrl.text = a.imagenAlt;
      _faq = [...a.faq];
      if (a.fecha != null) {
        _fechaPublicacion = a.fecha!;
        _fechaCambiada = true;
      }
      _autoguardadoPendiente = true;
    });
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('Artículo importado.${catAviso != null ? ' $catAviso.' : ''} '
          'Añade la imagen destacada y publícalo o prográmalo.'),
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 6),
    ));
  }

  /// Pasa el contenido HTML al editor visual (las tablas quedan como texto).
  Future<void> _pasarAVisual(BuildContext context) async {
    final tieneTablas = _htmlCtrl.text.contains('<table');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Pasar al editor visual'),
        content: Text(tieneTablas
            ? 'El editor visual no tiene tablas: se convertirán en texto normal. '
              'Si quieres conservarlas, sigue editando en HTML.'
            : 'Podrás editar el texto con la barra de formato. Algún detalle (letra pequeña) puede cambiar.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Pasar')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final delta = HtmlToDelta().convert(limpiarHtmlBlog(_htmlCtrl.text));
    final viejo = _quillCtrl;
    setState(() {
      _quillCtrl = QuillController(
        document: delta.isEmpty ? Document() : Document.fromDelta(delta),
        selection: const TextSelection.collapsed(offset: 0),
      );
      _modoHtml = false;
      _autoguardadoPendiente = true;
    });
    _escucharQuill();
    WidgetsBinding.instance.addPostFrameCallback((_) => viejo.dispose());
  }

  // ── Delta → HTML (para web, sin dependencias externas) ──────────────────

  static String _deltaToHtml(List<dynamic> ops) {
    final buf        = StringBuffer();
    final lineBuf    = StringBuffer();
    bool  inUl       = false;
    bool  inOl       = false;

    void flushLine(Map<String, dynamic>? blockAttrs) {
      final content = lineBuf.toString();
      lineBuf.clear();
      final header    = blockAttrs?['header'];
      final listType  = blockAttrs?['list'];
      final blockquote = blockAttrs?['blockquote'];

      if (listType == 'bullet') {
        if (!inUl) { if (inOl) { buf.write('</ol>'); inOl = false; } buf.write('<ul>'); inUl = true; }
        buf.write('<li>$content</li>');
      } else if (listType == 'ordered') {
        if (!inOl) { if (inUl) { buf.write('</ul>'); inUl = false; } buf.write('<ol>'); inOl = true; }
        buf.write('<li>$content</li>');
      } else {
        if (inUl) { buf.write('</ul>'); inUl = false; }
        if (inOl) { buf.write('</ol>'); inOl = false; }
        if (header == 1)       buf.write('<h1 style="font-size:2em;font-weight:800;margin:1em 0 .4em">$content</h1>');
        else if (header == 2)  buf.write('<h2 style="font-size:1.5em;font-weight:700;margin:.9em 0 .35em">$content</h2>');
        else if (header == 3)  buf.write('<h3 style="font-size:1.2em;font-weight:600;margin:.8em 0 .3em">$content</h3>');
        else if (blockquote == true)
          buf.write('<blockquote style="border-left:3px solid #d1d5db;padding:8px 16px;color:#6b7280;margin:12px 0;font-style:italic">$content</blockquote>');
        else if (content.isNotEmpty)
          buf.write('<p style="margin:0 0 1.4em;line-height:1.8">$content</p>');
      }
    }

    for (final op in ops) {
      if (op is! Map) continue;
      final insert = op['insert'];
      final attrs  = (op['attributes'] as Map?)?.cast<String, dynamic>();

      if (insert is Map) {
        // Imágenes embebidas
        final img = insert['image'];
        if (img is String && img.startsWith('http')) {
          lineBuf.write('<img src="${img.replaceAll('"', '&quot;')}" alt="" style="max-width:100%;border-radius:6px;margin:8px 0">');
        }
        continue;
      }
      if (insert is! String) continue;

      if (insert == '\n') {
        flushLine(attrs);
      } else {
        var text = insert.replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;');
        if (attrs?['bold']      == true) text = '<strong>$text</strong>';
        if (attrs?['italic']    == true) text = '<em>$text</em>';
        if (attrs?['strike']    == true) text = '<del>$text</del>';
        if (attrs?['underline'] == true) text = '<u>$text</u>';
        if (attrs?['small']     == true) text = '<small>$text</small>';
        if (attrs?['code']      == true)
          text = '<code style="background:#f3f4f6;padding:2px 5px;border-radius:3px;font-size:.9em">$text</code>';
        final link = attrs?['link'];
        if (link is String && link.trim().isNotEmpty) {
          final href = link.trim().replaceAll('&', '&amp;').replaceAll('"', '&quot;').replaceAll('<', '&lt;');
          // Enlaces de fuera: pestaña nueva y rel="noopener". Los de la propia web, normales.
          text = href.toLowerCase().startsWith('http')
              ? '<a href="$href" target="_blank" rel="noopener">$text</a>'
              : '<a href="$href">$text</a>';
        }
        lineBuf.write(text);
      }
    }
    // Vaciar buffer restante
    flushLine(null);
    if (inUl) buf.write('</ul>');
    if (inOl) buf.write('</ol>');
    return buf.toString();
  }

  // Reemplaza frases tipo "podéis ver el vídeo aquí" con un <a> al videoUrl
  static String _autoLinkVideo(String html, String? videoUrl) {
    if (videoUrl == null || videoUrl.isEmpty) return html;
    const _patrones = [
      'podéis ver el vídeo aquí',
      'podeis ver el video aqui',
      'podéis ver el video aquí',
      'ver el vídeo aquí',
      'ver el video aquí',
      'ver el video aqui',
      'ver el vídeo',
      'ver el video',
      '(ver vídeo)',
      '(ver video)',
    ];
    var result = html;
    for (final p in _patrones) {
      result = result.replaceAllMapped(
        RegExp(RegExp.escape(p), caseSensitive: false),
        (m) {
          final matched = m.group(0)!;
          // No doble-enlazar si ya está dentro de <a
          final start = result.lastIndexOf('<a ', m.start);
          final close = result.lastIndexOf('</a>', m.start);
          if (start > close) return matched; // ya dentro de un <a>
          return '<a href="$videoUrl" target="_blank" rel="noopener">$matched</a>';
        },
      );
    }
    return result;
  }

  // ─────────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final color = context.watch<AppConfigProvider>().colorPrimario;

    final body = Column(children: [
      _topBar(context, color),
      if (!_preview) _modoHtml ? _barraHtml(context, color) : _toolbar(color),
      const Divider(height: 1, color: Color(0xFFE5E7EB)),
      Expanded(
        child: _preview ? _buildPreview() : _buildPagina(color),
      ),
      _statusBar(color),
    ]);

    if (widget.onGuardado != null || widget.onCancelar != null) {
      // PopScope prevents accidental dismissal via iOS swipe-back or Android
      // predictive-back when embedded. Back is handled explicitly by _topBar.
      return PopScope(
        canPop: false,
        child: LayoutBuilder(builder: (_, c) {
          final h = c.maxHeight.isInfinite ? null : c.maxHeight;
          return SizedBox(width: double.infinity, height: h,
              child: ColoredBox(color: const Color(0xFFF0F2F5), child: body));
        }),
      );
    }
    return Scaffold(backgroundColor: const Color(0xFFF0F2F5), body: body);
  }

  // ── Top bar ───────────────────────────────────────────────────────────────

  Widget _topBar(BuildContext context, Color color) {
    final titulo = _tituloCtrl.text.trim();
    final estrecho = MediaQuery.sizeOf(context).width < 720;
    return Container(
      height: 50,
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(children: [
        GestureDetector(
          onTap: () => _salirConBorrador(context),
          child: const Row(children: [
            Icon(Icons.arrow_back_ios_new_rounded, size: 13, color: Color(0xFF6B7280)),
            SizedBox(width: 4),
            Text('Blog', style: TextStyle(fontSize: 13, color: Color(0xFF6B7280))),
          ]),
        ),
        const Padding(padding: EdgeInsets.symmetric(horizontal: 6),
            child: Icon(Icons.chevron_right, size: 15, color: Color(0xFFD1D5DB))),
        Expanded(
          child: Text(titulo.isEmpty ? (_esNuevo ? 'Nuevo artículo' : 'Sin título') : titulo,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600,
                  color: Color(0xFF111827)),
              overflow: TextOverflow.ellipsis),
        ),
        if (!estrecho) ...[_estadoBadge(), const SizedBox(width: 8)],
        _barBtn(
          icon: Icons.download_rounded,
          label: 'Importar',
          compacto: estrecho,
          onTap: () => _importar(context, color),
        ),
        const SizedBox(width: 6),
        _barBtn(
          icon: _preview ? Icons.edit_note_rounded : Icons.visibility_outlined,
          label: _preview ? 'Editar' : 'Vista previa',
          compacto: estrecho,
          onTap: () {
            if (!_preview) {
              // Entrando en preview: liberar el foco del editor
              _editorFocusNode.unfocus();
            }
            setState(() => _preview = !_preview);
            if (_preview == false) {
              // Volviendo a edición: restaurar el foco limpio
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _editorFocusNode.requestFocus();
              });
            }
          },
        ),
        const SizedBox(width: 6),
        _barBtn(
          icon: Icons.tune_rounded,
          label: 'Configurar',
          compacto: estrecho,
          onTap: () => _mostrarConfiguracion(context, color),
        ),
        const SizedBox(width: 8),
        _publishButton(context, color),
      ]),
    );
  }

  Widget _estadoBadge() {
    final (bg, fg, label) = switch (_estado) {
      EstadoBlog.publicado  => (const Color(0xFFDCFCE7), const Color(0xFF059669), 'Publicado'),
      EstadoBlog.programado => (const Color(0xFFEFF6FF), const Color(0xFF2563EB), 'Programado'),
      _                     => (const Color(0xFFFEF3C7), const Color(0xFFD97706), 'Borrador'),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Text(label,
          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: fg)),
    );
  }

  Widget _barBtn({required IconData icon, required String label,
      required VoidCallback onTap, bool compacto = false}) =>
      Tooltip(
        message: label,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(7),
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: compacto ? 7 : 9, vertical: 6),
            decoration: BoxDecoration(
              border: Border.all(color: const Color(0xFFE5E7EB)),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 16, color: const Color(0xFF374151)),
              if (!compacto) ...[
                const SizedBox(width: 4),
                Text(label, style: const TextStyle(fontSize: 12, color: Color(0xFF374151))),
              ],
            ]),
          ),
        ),
      );

  Widget _publishButton(BuildContext context, Color color) =>
      PopupMenuButton<String>(
        onSelected: (v) async {
          if (v == 'publicar') _guardar(context, publicar: true);
          if (v == 'borrador') {
            setState(() => _estado = EstadoBlog.borrador);
            _guardar(context);
          }
          if (v == 'programar') {
            final fecha = await elegirFechaHora(context, _fechaPublicacion,
                futura: true, titulo: 'Se publicará el…');
            if (fecha != null && context.mounted) {
              _guardar(context, programarPara: fecha);
            }
          }
        },
        itemBuilder: (_) => [
          PopupMenuItem(value: 'publicar', child: Row(children: [
            const Icon(Icons.publish_rounded, size: 15, color: Color(0xFF059669)),
            const SizedBox(width: 8),
            Text(_estadoGuardado == EstadoBlog.publicado ? 'Guardar cambios (publicado)' : 'Publicar ahora',
                style: TextStyle(fontSize: 13, color: Color(0xFF059669), fontWeight: FontWeight.w600)),
          ])),
          PopupMenuItem(value: 'programar', child: Row(children: [
            const Icon(Icons.schedule_rounded, size: 15, color: Color(0xFF2563EB)),
            const SizedBox(width: 8),
            Text(_estado == EstadoBlog.programado
                    ? 'Cambiar fecha programada (${fechaHoraLegible(_fechaPublicacion)})'
                    : 'Programar publicación…',
                style: TextStyle(fontSize: 13, color: Color(0xFF2563EB))),
          ])),
          PopupMenuItem(value: 'borrador', child: Row(children: [
            const Icon(Icons.save_outlined, size: 15, color: Color(0xFF6B7280)),
            const SizedBox(width: 8),
            Text(_estadoGuardado == EstadoBlog.borrador ? 'Guardar borrador' : 'Pasar a borrador (quitar de la web)',
                style: const TextStyle(fontSize: 13)),
          ])),
        ],
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(8)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (_guardando)
              const SizedBox(width: 12, height: 12,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
            else
              const Icon(Icons.publish_rounded, size: 14, color: Colors.white),
            const SizedBox(width: 6),
            Text(_estadoGuardado == EstadoBlog.publicado ? 'Actualizar' : 'Publicar',
                style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700)),
            const SizedBox(width: 3),
            const Icon(Icons.arrow_drop_down, size: 16, color: Colors.white),
          ]),
        ),
      );

  // ── Helpers de estado y toggle de formato ────────────────────────────────

  /// Devuelve true si el atributo está activo en la selección/cursor actual.
  bool _isAttrActive(Attribute attr) {
    final style = _quillCtrl.getSelectionStyle();
    final current = style.attributes[attr.key];
    if (current == null) return false;
    // Para listas: ol y ul comparten clave 'list', comparar por valor
    return current.value == attr.value;
  }

  /// Toggle explícito: aplica si no está, quita si ya está.
  void _toggle(Attribute attr) {
    if (_isAttrActive(attr)) {
      _quillCtrl.formatSelection(Attribute.clone(attr, null));
    } else {
      _quillCtrl.formatSelection(attr);
    }
  }

  String get _currentBlockType {
    final style = _quillCtrl.getSelectionStyle();
    final bq = style.attributes[Attribute.blockQuote.key];
    if (bq != null && bq.value == true) return 'Cita';
    final header = style.attributes[Attribute.header.key];
    if (header == null || header.value == null) return 'Párrafo';
    return switch (header.value) {
      1 => 'Título 1',
      2 => 'Título 2',
      3 => 'Título 3',
      _ => 'Párrafo',
    };
  }

  void _applyFormat(VoidCallback fn) {
    fn();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _editorFocusNode.requestFocus();
    });
  }

  // ── Toolbar WYSIWYG ───────────────────────────────────────────────────────

  // Barra del modo artículo preparado (HTML). El editor visual no sabe
  // representar tablas ni algunos formatos, por eso se conserva el HTML tal cual.
  Widget _barraHtml(BuildContext context, Color color) => Container(
    color: const Color(0xFFF0FDF4),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    child: Row(children: [
      const Icon(Icons.verified_outlined, size: 16, color: Color(0xFF15803D)),
      const SizedBox(width: 6),
      const Expanded(child: Text(
        'Artículo con formato completo (tablas, listas, enlaces). Se publica tal cual.',
        style: TextStyle(fontSize: 12, color: Color(0xFF166534)),
        maxLines: 2, overflow: TextOverflow.ellipsis)),
      const SizedBox(width: 8),
      SegmentedButton<bool>(
        style: const ButtonStyle(visualDensity: VisualDensity.compact),
        showSelectedIcon: false,
        segments: const [
          ButtonSegment(value: false, label: Text('Vista', style: TextStyle(fontSize: 12))),
          ButtonSegment(value: true, label: Text('Código', style: TextStyle(fontSize: 12))),
        ],
        selected: {_verCodigoHtml},
        onSelectionChanged: (v) => setState(() => _verCodigoHtml = v.first),
      ),
      const SizedBox(width: 6),
      PopupMenuButton<String>(
        tooltip: 'Más opciones',
        icon: const Icon(Icons.more_vert, size: 18),
        onSelected: (_) => _pasarAVisual(context),
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'visual', child: Text('Pasar al editor visual',
              style: TextStyle(fontSize: 13))),
        ],
      ),
    ]),
  );

  Widget _contenidoHtml() => _verCodigoHtml
      ? TextField(
          controller: _htmlCtrl,
          maxLines: null,
          minLines: 12,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5, height: 1.5),
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            hintText: '<p>Contenido del artículo…</p>',
            helperText: 'Al guardar se limpia: solo se conservan etiquetas seguras.',
          ),
        )
      : BlogHtmlVista(html: limpiarHtmlBlog(_htmlCtrl.text));

  Widget _toolbar(Color color) => Container(
    height: 36,
    color: Colors.white,
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: [
        // Tipo de bloque — muestra el tipo actual
        PopupMenuButton<String>(
          tooltip: 'Tipo de bloque',
          onSelected: (tipo) => _applyFormat(() {
            if (tipo == 'Párrafo') {
              _quillCtrl.formatSelection(Attribute.clone(Attribute.header, null));
              _quillCtrl.formatSelection(Attribute.clone(Attribute.blockQuote, null));
            } else if (tipo == 'Cita') {
              _toggle(Attribute.blockQuote);
            } else {
              final a = switch (tipo) {
                'Título 1' => Attribute.h1,
                'Título 2' => Attribute.h2,
                'Título 3' => Attribute.h3,
                _          => Attribute.header,
              };
              _quillCtrl.formatSelection(a);
            }
          }),
          itemBuilder: (_) => ['Párrafo','Título 1','Título 2','Título 3','Cita']
              .map((t) => PopupMenuItem(value: t,
                  child: Text(t, style: const TextStyle(fontSize: 13))))
              .toList(),
          child: _dropBtn(_currentBlockType),
        ),
        _vsep(),
        _tb(Icons.format_bold,          'Negrita',
            () => _applyFormat(() => _toggle(Attribute.bold)),
            isActive: _isAttrActive(Attribute.bold)),
        _tb(Icons.format_italic,        'Cursiva',
            () => _applyFormat(() => _toggle(Attribute.italic)),
            isActive: _isAttrActive(Attribute.italic)),
        _tb(Icons.format_strikethrough, 'Tachado',
            () => _applyFormat(() => _toggle(Attribute.strikeThrough)),
            isActive: _isAttrActive(Attribute.strikeThrough)),
        _tb(Icons.format_underline,     'Subrayado',
            () => _applyFormat(() => _toggle(Attribute.underline)),
            isActive: _isAttrActive(Attribute.underline)),
        _vsep(),
        _tb(Icons.format_quote,         'Cita',
            () => _applyFormat(() => _toggle(Attribute.blockQuote)),
            isActive: _isAttrActive(Attribute.blockQuote)),
        _tb(Icons.format_list_bulleted, 'Lista viñetas',
            () => _applyFormat(() => _toggle(Attribute.ul)),
            isActive: _isAttrActive(Attribute.ul)),
        _tb(Icons.format_list_numbered, 'Lista numerada',
            () => _applyFormat(() => _toggle(Attribute.ol)),
            isActive: _isAttrActive(Attribute.ol)),
        _vsep(),
        Builder(builder: (ctx) =>
            _tb(Icons.link_rounded, 'Insertar enlace',
                () => _mostrarDialogoEnlace(ctx),
                isActive: _isAttrActive(Attribute.link))),
        _tb(Icons.add_photo_alternate_outlined, 'Insertar imagen', _insertarImagenEnContenido),
        _vsep(),
        _tb(Icons.undo_rounded, 'Deshacer', () => _applyFormat(() => _quillCtrl.undo())),
        _tb(Icons.redo_rounded, 'Rehacer',  () => _applyFormat(() => _quillCtrl.redo())),
      ]),
    ),
  );

  Widget _vsep() => Container(width: 1, height: 16,
      margin: const EdgeInsets.symmetric(horizontal: 4),
      color: const Color(0xFFE5E7EB));

  Widget _tb(IconData icon, String tip, VoidCallback fn, {bool isActive = false}) => Tooltip(
    message: tip,
    child: InkWell(
      onTap: fn,
      borderRadius: BorderRadius.circular(5),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
        decoration: isActive
            ? BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(5),
              )
            : null,
        child: Icon(icon, size: 17,
            color: isActive ? const Color(0xFF2563EB) : const Color(0xFF374151)),
      ),
    ),
  );

  Widget _dropBtn(String label) => Container(
    margin: const EdgeInsets.only(right: 2),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      border: Border.all(color: const Color(0xFFE5E7EB)),
      borderRadius: BorderRadius.circular(5),
    ),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Text(label, style: const TextStyle(fontSize: 11, color: Color(0xFF374151))),
      const SizedBox(width: 3),
      const Icon(Icons.arrow_drop_down, size: 13, color: Color(0xFF9CA3AF)),
    ]),
  );

  // ── Página de escritura (estilo Word) ─────────────────────────────────────

  Widget _buildPagina(Color color) => SingleChildScrollView(
    controller: _scrollCtrl,
    padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 740),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            boxShadow: [BoxShadow(
                color: Colors.black.withValues(alpha: 0.08),
                blurRadius: 18, offset: const Offset(0, 2))],
          ),
          child: Padding(
            padding: MediaQuery.sizeOf(context).width < 600
                ? const EdgeInsets.fromLTRB(16, 20, 16, 24)
                : const EdgeInsets.fromLTRB(48, 36, 48, 48),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              // 1. Meta row (tipo · autor · fecha)
              _metaRow(color),
              const SizedBox(height: 20),
              // 2. Título — primero, como en Nazarí
              TextField(
                controller: _tituloCtrl,
                maxLines: null,
                style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800,
                    height: 1.2, color: Color(0xFF111827)),
                decoration: const InputDecoration(
                  border: InputBorder.none, contentPadding: EdgeInsets.zero,
                  hintText: 'Título del artículo',
                  hintStyle: TextStyle(fontSize: 30, fontWeight: FontWeight.w800,
                      height: 1.2, color: Color(0xFFE5E7EB)),
                ),
              ),
              const SizedBox(height: 10),
              // 3. Subtítulo / resumen
              TextField(
                controller: _resumenCtrl,
                maxLines: null,
                style: const TextStyle(fontSize: 16, height: 1.6,
                    color: Color(0xFF6B7280), fontStyle: FontStyle.italic),
                decoration: const InputDecoration(
                  border: InputBorder.none, contentPadding: EdgeInsets.zero,
                  hintText: 'Añade un subtítulo o resumen breve…',
                  hintStyle: TextStyle(fontSize: 16, height: 1.6,
                      color: Color(0xFFE5E7EB), fontStyle: FontStyle.italic),
                ),
              ),
              const SizedBox(height: 20),
              // 4. Imagen de portada — después del título
              _portadaWidget(color),
              const SizedBox(height: 20),
              Divider(color: Colors.grey[200], height: 1),
              const SizedBox(height: 28),
              // 5. Contenido: HTML preparado o WYSIWYG (Quill)
              if (_modoHtml) _contenidoHtml() else
              // GestureDetector asegura que el foco llega al editor en Windows desktop
              GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () {
                  if (!_editorFocusNode.hasFocus) {
                    _editorFocusNode.requestFocus();
                  }
                },
                child: QuillEditor(
                  controller: _quillCtrl,
                  scrollController: _editorScrollCtrl,
                  focusNode: _editorFocusNode,
                  config: QuillEditorConfig(
                    scrollable: false,
                    autoFocus: false,
                    expands: false,
                    padding: EdgeInsets.zero,
                    placeholder: 'Empieza a escribir...',
                    enableInteractiveSelection: true,
                    detectWordBoundary: true,
                    embedBuilders: const [_ImageEmbedBuilder()],
                    customStyles: DefaultStyles(
                      paragraph: DefaultTextBlockStyle(
                        TextStyle(fontSize: 16, height: 1.9, color: Color(0xFF1F2937)),
                        HorizontalSpacing(0, 0),
                        VerticalSpacing(0, 12),
                        VerticalSpacing(0, 0),
                        null,
                      ),
                      h1: DefaultTextBlockStyle(
                        TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: Color(0xFF111827)),
                        HorizontalSpacing(0, 0),
                        VerticalSpacing(12, 6),
                        VerticalSpacing(0, 0),
                        null,
                      ),
                      h2: DefaultTextBlockStyle(
                        TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Color(0xFF111827)),
                        HorizontalSpacing(0, 0),
                        VerticalSpacing(10, 5),
                        VerticalSpacing(0, 0),
                        null,
                      ),
                      h3: DefaultTextBlockStyle(
                        TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: Color(0xFF374151)),
                        HorizontalSpacing(0, 0),
                        VerticalSpacing(8, 4),
                        VerticalSpacing(0, 0),
                        null,
                      ),
                    ),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    ),
  );

  Widget _portadaWidget(Color color) {
    final todas = [
      if (_imagenUrl != null) _imagenUrl!,
      ..._imagenes,
    ];
    return Column(children: [
      // ── Carrusel ──────────────────────────────────────────────────────
      if (todas.isEmpty)
        GestureDetector(
          onTap: _subiendoImg ? null : _subirPortada,
          child: Container(
            height: 60,
            decoration: BoxDecoration(
              color: const Color(0xFFF8F9FA),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: const Color(0xFFE5E7EB)),
            ),
            child: _subiendoImg
                ? Center(child: CircularProgressIndicator(color: color, strokeWidth: 2))
                : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(Icons.add_photo_alternate_outlined, size: 17,
                        color: color.withValues(alpha: 0.45)),
                    const SizedBox(width: 8),
                    Text('Añadir fotos al carrusel',
                        style: TextStyle(fontSize: 12,
                            color: color.withValues(alpha: 0.55))),
                  ]),
          ),
        )
      else if (todas.length == 1)
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Image.network(todas.first, height: 200,
              width: double.infinity, fit: BoxFit.cover),
        )
      else
        SizedBox(
          height: 200,
          child: Stack(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: PageView.builder(
                controller: _portadaPageCtrl,
                itemCount: todas.length,
                onPageChanged: (i) => setState(() => _carouselPage = i),
                itemBuilder: (_, i) => Image.network(
                  todas[i], fit: BoxFit.cover, width: double.infinity,
                  errorBuilder: (_, __, ___) =>
                      Container(color: const Color(0xFFF3F4F6)),
                ),
              ),
            ),
            // Dots
            Positioned(bottom: 10, left: 0, right: 0,
              child: Row(mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(todas.length, (i) => AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: i == _carouselPage ? 18 : 7, height: 7,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    color: i == _carouselPage ? Colors.white : Colors.white54,
                    borderRadius: BorderRadius.circular(4)),
                )),
              )),
            // Contador
            Positioned(top: 8, right: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                    color: Colors.black54, borderRadius: BorderRadius.circular(12)),
                child: Text('${_carouselPage + 1}/${todas.length}',
                    style: const TextStyle(color: Colors.white, fontSize: 11,
                        fontWeight: FontWeight.w600)),
              )),
          ]),
        ),
      const SizedBox(height: 8),
      // ── Barra de gestión de fotos ──────────────────────────────────────
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFFF8F9FA),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: const Color(0xFFE5E7EB)),
        ),
        child: Row(children: [
          Text('Fotos carrusel',
              style: TextStyle(fontSize: 10, color: color,
                  fontWeight: FontWeight.w700, letterSpacing: .2)),
          const SizedBox(width: 10),
          // Thumbnails
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                // Portada
                if (_imagenUrl != null)
                  _thumbWithX(_imagenUrl!, onRemove: () => setState(() {
                    if (_imagenes.isNotEmpty) {
                      _imagenUrl = _imagenes.removeAt(0);
                    } else {
                      _imagenUrl = null;
                    }
                    _carouselPage = 0;
                  })),
                // Extras
                ..._imagenes.asMap().entries.map((e) =>
                  _thumbWithX(e.value, onRemove: () =>
                      setState(() { _imagenes.removeAt(e.key); if (_carouselPage >= ([_imagenUrl, ..._imagenes].length)) _carouselPage = 0; }))),
                // Botón +
                GestureDetector(
                  onTap: (_subiendoImg || _subiendoImgExtra) ? null : _subirFotoCarrusel,
                  child: Container(
                    width: 38, height: 38,
                    margin: const EdgeInsets.only(left: 4),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.07),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: color.withValues(alpha: 0.25)),
                    ),
                    child: (_subiendoImg || _subiendoImgExtra)
                        ? Center(child: SizedBox(width: 14, height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2, color: color)))
                        : Icon(Icons.add_photo_alternate_outlined, color: color, size: 17),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  todas.isEmpty ? 'Toca + para añadir' : '${todas.length} foto${todas.length == 1 ? '' : 's'}',
                  style: const TextStyle(fontSize: 10, color: Color(0xFF9CA3AF)),
                ),
              ]),
            ),
          ),
        ]),
      ),
    ]);
  }

  Widget _thumbWithX(String url, {required VoidCallback onRemove}) {
    return Stack(clipBehavior: Clip.none, children: [
      Container(
        margin: const EdgeInsets.only(right: 5),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: Image.network(url, width: 38, height: 38, fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(width: 38, height: 38,
                  color: const Color(0xFFF3F4F6))),
        ),
      ),
      Positioned(top: -5, right: 0,
        child: GestureDetector(
          onTap: onRemove,
          child: Container(width: 14, height: 14,
            decoration: const BoxDecoration(color: Colors.red, shape: BoxShape.circle),
            child: const Icon(Icons.close, size: 8, color: Colors.white)),
        )),
    ]);
  }

  Widget _portadaBtn(IconData icon, VoidCallback onTap) => GestureDetector(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(6)),
      child: Icon(icon, size: 14, color: Colors.white),
    ),
  );

  Widget _metaRow(Color color) {
    const tipoLabels = {
      'articulo':'Artículo','noticia':'Noticia','entrevista':'Entrevista','resena':'Reseña',
    };
    final fecha = '${_fechaPublicacion.day} ${_mesLabel(_fechaPublicacion.month)} ${_fechaPublicacion.year}';
    return Wrap(children: [
      Text((tipoLabels[_tipo] ?? 'Artículo').toUpperCase(),
          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: color, letterSpacing: .6)),
      if (_autorCtrl.text.isNotEmpty) ...[
        Text('  ·  ', style: TextStyle(fontSize: 10, color: Colors.grey[400])),
        Text(_autorCtrl.text, style: const TextStyle(fontSize: 10, color: Color(0xFF9CA3AF))),
      ],
      Text('  ·  ', style: TextStyle(fontSize: 10, color: Colors.grey[400])),
      Text(fecha, style: const TextStyle(fontSize: 10, color: Color(0xFF9CA3AF))),
    ]);
  }

  // ── Preview ───────────────────────────────────────────────────────────────

  Widget _buildPreview() {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 740),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 18, offset: const Offset(0, 2))],
            ),
            child: Padding(
              padding: MediaQuery.sizeOf(context).width < 600
                  ? const EdgeInsets.fromLTRB(16, 20, 16, 24)
                  : const EdgeInsets.fromLTRB(48, 36, 48, 48),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _metaRow(context.read<AppConfigProvider>().colorPrimario),
                const SizedBox(height: 20),
                if (_tituloCtrl.text.isNotEmpty)
                  Text(_tituloCtrl.text,
                      style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800,
                          height: 1.2, color: Color(0xFF111827))),
                if (_resumenCtrl.text.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(_resumenCtrl.text,
                      style: const TextStyle(fontSize: 16, height: 1.6,
                          color: Color(0xFF6B7280), fontStyle: FontStyle.italic)),
                ],
                const SizedBox(height: 20),
                if (_imagenUrl != null)
                  Semantics(
                    label: _imagenAltCtrl.text.trim().isEmpty ? null : _imagenAltCtrl.text.trim(),
                    image: true,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: Image.network(_imagenUrl!, height: 200,
                          width: double.infinity, fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                    ),
                  ),
                const SizedBox(height: 20),
                Divider(color: Colors.grey[200], height: 1),
                const SizedBox(height: 28),
                // Vista previa del contenido renderizado
                // ⚠️ Usa controladores SEPARADOS del editor para no contaminar el foco
                if (_modoHtml) BlogHtmlVista(html: _htmlActual) else
                QuillEditor(
                  controller: _quillCtrl,
                  scrollController: _previewScrollCtrl,
                  focusNode: _previewFocusNode,
                  config: const QuillEditorConfig(
                    scrollable: false,
                    autoFocus: false,
                    expands: false,
                    padding: EdgeInsets.zero,
                    showCursor: false,
                    enableInteractiveSelection: true,
                    embedBuilders: [_ImageEmbedBuilder()],
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  // ── Status bar ────────────────────────────────────────────────────────────

  Widget _statusBar(Color color) {
    String autoguardadoLabel = '';
    if (_ultimoAutoguardado != null) {
      final mins = DateTime.now().difference(_ultimoAutoguardado!).inMinutes;
      autoguardadoLabel = mins == 0 ? 'Guardado' : 'Guardado hace ${mins}min';
    } else if (_autoguardadoPendiente) {
      autoguardadoLabel = 'Sin guardar';
    }
    return Container(
      height: 28,
      color: const Color(0xFFF8F9FA),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(children: [
        Text('$_palabras palabras',
            style: const TextStyle(fontSize: 10.5, color: Color(0xFF9CA3AF))),
        _dot(),
        Text('$_minLectura min',
            style: const TextStyle(fontSize: 10.5, color: Color(0xFF9CA3AF))),
        if (_slugCtrl.text.isNotEmpty) ...[
          _dot(),
          Text('/${_slugCtrl.text}',
              style: const TextStyle(fontSize: 10.5, color: Color(0xFFB0BEC5), fontFamily: 'monospace')),
        ],
        const Spacer(),
        if (autoguardadoLabel.isNotEmpty) ...[
          Text(autoguardadoLabel,
              style: TextStyle(fontSize: 10, color: _autoguardadoPendiente && _ultimoAutoguardado == null
                  ? const Color(0xFFD97706)
                  : const Color(0xFF10B981))),
          _dot(),
        ],
        Text(_estado == EstadoBlog.publicado ? '● Publicado' : _estado == EstadoBlog.programado ? '⏱ Programado' : '○ Borrador',
            style: TextStyle(fontSize: 10.5,
                color: _estado == EstadoBlog.publicado ? const Color(0xFF059669)
                    : _estado == EstadoBlog.programado ? const Color(0xFF2563EB)
                    : const Color(0xFFD97706),
                fontWeight: FontWeight.w600)),
      ]),
    );
  }

  Widget _dot() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8),
    child: Container(width: 3, height: 3,
        decoration: const BoxDecoration(color: Color(0xFFD1D5DB), shape: BoxShape.circle)),
  );

  // ── Panel de configuración ────────────────────────────────────────────────

  void _mostrarConfiguracion(BuildContext context, Color color) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => DraggableScrollableSheet(
        initialChildSize: 0.88,
        maxChildSize: 0.97,
        minChildSize: 0.4,
        expand: false,
        builder: (ctx, scroll) => StatefulBuilder(
          builder: (ctx2, setSheetState) {
          // La hoja es un árbol aparte: el setState de la pantalla no la
          // redibuja. Este setState local actualiza la pantalla y la hoja
          // (si no, p. ej. las etiquetas se guardaban pero no aparecían).
          void setState(VoidCallback fn) {
            this.setState(() { fn(); _autoguardadoPendiente = true; });
            if (ctx2.mounted) setSheetState(() {});
          }
          final publicado = _estadoGuardado == EstadoBlog.publicado;
          return Container(
            decoration: const BoxDecoration(
              color: Color(0xFFF8F9FA),
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Column(children: [
              Container(margin: const EdgeInsets.only(top: 10, bottom: 2),
                  width: 40, height: 4,
                  decoration: BoxDecoration(color: Colors.grey[300],
                      borderRadius: BorderRadius.circular(2))),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 14, 8),
                child: Row(children: [
                  const Expanded(child: Text('Configurar artículo',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
                  if (!publicado) ...[
                    TextButton(onPressed: () { Navigator.pop(ctx2); _guardar(context); },
                        child: Text(_estado == EstadoBlog.programado ? 'Guardar' : 'Guardar borrador')),
                    const SizedBox(width: 4),
                  ],
                  FilledButton(
                    onPressed: () { Navigator.pop(ctx2); _guardar(context, publicar: true); },
                    style: FilledButton.styleFrom(backgroundColor: color,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8)),
                    child: Text(publicado ? 'Guardar cambios' : 'Publicar ya'),
                  ),
                ]),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView(
                  controller: scroll,
                  padding: const EdgeInsets.all(16),
                  children: [
                    // Revisión antes de publicar
                    RevisionArticulo(puntos: revisarArticulo(
                      titulo: _tituloCtrl.text,
                      slug: _slugCtrl.text,
                      slugLibre: _slugOk,
                      resumen: _resumenCtrl.text,
                      categoriaId: _categoriaId,
                      metaTitulo: _metaTituloCtrl.text,
                      metaDescripcion: _metaDescCtrl.text,
                      tieneImagen: _imagenUrl != null || _imagenes.isNotEmpty,
                      imagenAlt: _imagenAltCtrl.text,
                      palabras: _palabras,
                      secciones: titulosH2(_htmlActual).length,
                    )),
                    const SizedBox(height: 18),
                    // Publicación: estado y fecha con hora
                    _cfgLabel('Publicación'),
                    _cfgEstado(ctx2, color, setState),
                    const SizedBox(height: 18),
                    // Categoría (pop-up para elegir, crear y ordenar)
                    _cfgLabel('Categoría'),
                    _selectorVinculado(
                      ctx2,
                      label: _categorias.where((c) => c.id == _categoriaId)
                              .map((c) => c.nombre).firstOrNull ??
                          (_categoriaId.isEmpty ? 'Sin categoría · toca para elegir o crear' : 'Categoría borrada · elige otra'),
                      seleccionado: _categoriaId.isNotEmpty,
                      onTap: () async {
                        final c = await mostrarCategoriasBlog(ctx2,
                            empresaId: widget.empresaId, svc: widget.svc, color: color,
                            elegir: true, seleccionadaId: _categoriaId);
                        if (c == null) return;
                        setState(() {
                          _categoriaId = c.id;
                          if (c.id.isNotEmpty && !_categorias.any((x) => x.id == c.id)) {
                            _categorias = [..._categorias, c];
                          }
                        });
                      },
                      onClear: () => setState(() => _categoriaId = ''),
                    ),
                    const SizedBox(height: 18),
                    // Tipo
                    _cfgLabel('Tipo de contenido'),
                    Wrap(spacing: 6, runSpacing: 6,
                      children: {'articulo':'Artículo','noticia':'Noticia',
                                 'entrevista':'Entrevista','resena':'Reseña'}.entries.map((t) =>
                        ChoiceChip(
                          label: Text(t.value),
                          selected: _tipo == t.key,
                          onSelected: (_) => setState(() => _tipo = t.key),
                          selectedColor: color.withValues(alpha: 0.15),
                        )).toList(),
                    ),
                    const SizedBox(height: 16),
                    // Autor
                    _cfgLabel('Autor'),
                    TextField(
                      controller: _autorCtrl,
                      onChanged: (_) => setState(() {}),
                      decoration: _cfgDeco('Nombre del autor'),
                    ),
                    const SizedBox(height: 16),
                    // Autor vinculado (colección autores)
                    if (_tipo == 'entrevista' || _tipo == 'noticia') ...[
                      _cfgLabel('Autor vinculado'),
                      StreamBuilder<List<Map<String, dynamic>>>(
                        stream: widget.svc.obtenerAutores(widget.empresaId),
                        builder: (_, snap) {
                          final autores = snap.data ?? [];
                          final selNombre = _autorId == null ? null
                              : autores.where((a) => a['id']?.toString() == _autorId).map((a) => a['nombre']?.toString() ?? _autorId!).firstOrNull;
                          return _selectorVinculado(
                            ctx2,
                            label: selNombre ?? 'Seleccionar autor…',
                            seleccionado: _autorId != null,
                            onTap: () => _abrirSelectorGenerico(
                              ctx2, 'Autor', autores, 'nombre', _autorId,
                              onSelect: (id, nombre) => setState(() { _autorId = id; _autorCtrl.text = nombre; }),
                              onClear: () => setState(() { _autorId = null; }),
                            ),
                            onClear: () => setState(() { _autorId = null; }),
                          );
                        },
                      ),
                      const SizedBox(height: 16),
                      // Libro vinculado (colección libros)
                      _cfgLabel('Libro vinculado'),
                      StreamBuilder<List<Map<String, dynamic>>>(
                        stream: widget.svc.obtenerLibros(widget.empresaId),
                        builder: (_, snap) {
                          // Normalizar: algunos libros tienen 'nombre', otros 'titulo'
                          final libros = (snap.data ?? []).map((l) {
                            final t = (l['titulo'] as String? ?? '').trim();
                            final n = (l['nombre'] as String? ?? '').trim();
                            return t.isNotEmpty ? l : {...l, 'titulo': n.isNotEmpty ? n : (l['id'] ?? '')};
                          }).toList();
                          final selTitulo = _libroId == null ? null
                              : libros.where((l) => l['id']?.toString() == _libroId)
                                  .map((l) => l['titulo']?.toString() ?? _libroId!).firstOrNull;
                          return _selectorVinculado(
                            ctx2,
                            label: selTitulo ?? 'Seleccionar libro…',
                            seleccionado: _libroId != null,
                            onTap: () => _abrirSelectorGenerico(
                              ctx2, 'Libro', libros, 'titulo', _libroId,
                              onSelect: (id, titulo) => setState(() { _libroId = id; }),
                              onClear: () => setState(() { _libroId = null; }),
                            ),
                            onClear: () => setState(() { _libroId = null; }),
                          );
                        },
                      ),
                      const SizedBox(height: 16),
                    ],
                    // Etiquetas
                    _cfgLabel('Etiquetas'),
                    TextField(
                      controller: _etiquetaCtrl,
                      decoration: _cfgDeco('Escribe y pulsa Enter para añadir'),
                      onSubmitted: (v) {
                        final tag = v.trim().toLowerCase();
                        if (tag.isNotEmpty && !_etiquetas.contains(tag)) {
                          setState(() => _etiquetas.add(tag));
                        }
                        _etiquetaCtrl.clear();
                      },
                    ),
                    if (_etiquetas.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Wrap(spacing: 6, runSpacing: 6,
                        children: _etiquetas.map((t) => Chip(
                          label: Text('#$t', style: const TextStyle(fontSize: 11.5)),
                          onDeleted: () => setState(() => _etiquetas.remove(t)),
                          deleteIconColor: Colors.grey[500],
                          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                        )).toList(),
                      ),
                    ],
                    const SizedBox(height: 18),
                    ..._cfgSeo(color, setState),
                    const SizedBox(height: 18),
                    // Texto alternativo de la imagen destacada
                    _cfgLabel('Texto alternativo de la imagen destacada'),
                    TextField(
                      controller: _imagenAltCtrl,
                      maxLength: 125,
                      onChanged: (_) => setState(() {}),
                      decoration: _cfgDeco('Describe la imagen: «Recepcionista de clínica usando Fluix en la tablet»')
                          .copyWith(helperText: 'Lo leen Google y los lectores de pantalla.'),
                    ),
                    const SizedBox(height: 12),
                    // Preguntas frecuentes
                    _cfgLabel('Preguntas frecuentes (salen al final y en Google)'),
                    EditorFaq(faq: _faq, color: color,
                        onChanged: (l) => setState(() => _faq = l)),
                    const SizedBox(height: 18),
                    // Vídeo
                    _cfgLabel('URL del vídeo (YouTube, Vimeo…)'),
                    TextField(
                      controller: _videoUrlCtrl,
                      onChanged: (_) => setState(() {}),
                      decoration: _cfgDeco('https://www.youtube.com/watch?v=...'),
                    ),
                    if (_videoUrlCtrl.text.trim().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        _videoUrlCtrl.text.contains('youtube') || _videoUrlCtrl.text.contains('youtu.be')
                            ? '✓ YouTube detectado · se usará como portada si no hay imagen'
                            : _videoUrlCtrl.text.contains('vimeo') ? '✓ Vimeo detectado' : '✓ Vídeo externo',
                        style: const TextStyle(fontSize: 10.5, color: Color(0xFF16A34A)),
                      ),
                    ],
                    const SizedBox(height: 16),
                    // Audio
                    _cfgLabel('Audio'),
                    if (_audioUrlCtrl.text.trim().isNotEmpty) ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0FDF4),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFF86EFAC)),
                        ),
                        child: Row(children: [
                          const Icon(Icons.audiotrack_rounded, size: 14, color: Color(0xFF16A34A)),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              _audioUrlCtrl.text.trim().split('/').last.split('?').first,
                              style: const TextStyle(fontSize: 11, color: Color(0xFF15803D)),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          GestureDetector(
                            onTap: () => setState(() => _audioUrlCtrl.clear()),
                            child: const Icon(Icons.close, size: 14, color: Color(0xFF9CA3AF)),
                          ),
                        ]),
                      ),
                    ],
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _subiendoAudio ? null : () async {
                          setState(() => _subiendoAudio = true);
                          final url = await widget.svc.subirArchivo(
                            widget.empresaId,
                            'blog/audios',
                            ['mp3', 'm4a', 'ogg', 'wav', 'aac'],
                          );
                          if (mounted) setState(() {
                            if (url != null) _audioUrlCtrl.text = url;
                            _subiendoAudio = false;
                          });
                        },
                        icon: _subiendoAudio
                            ? const SizedBox(width: 13, height: 13,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.upload_file_rounded, size: 15),
                        label: Text(_subiendoAudio ? 'Subiendo…' : 'Subir audio (.mp3, .m4a…)'),
                        style: FilledButton.styleFrom(
                          backgroundColor: color,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _audioUrlCtrl,
                      onChanged: (_) => setState(() {}),
                      decoration: _cfgDeco('O pega una URL de Ivoox, SoundCloud…'),
                    ),
                    const SizedBox(height: 16),
                    // Slug
                    _cfgLabel('Dirección del artículo (URL)'),
                    TextField(
                      controller: _slugCtrl,
                      decoration: _cfgDeco('url-del-articulo').copyWith(
                        prefixText: '/',
                        prefixStyle: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 13),
                        suffixIcon: _slugOk
                            ? const Icon(Icons.check_circle_outline, color: Color(0xFF059669), size: 18)
                            : const Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 18),
                      ),
                      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[a-z0-9\-]'))],
                      onChanged: (_) => setState(() => _slugManual = true),
                    ),
                    if (!_slugOk)
                      const Padding(
                        padding: EdgeInsets.only(top: 4),
                        child: Text('Ya hay otro artículo con esta dirección: cámbiala.',
                            style: TextStyle(fontSize: 11, color: Colors.orange)),
                      ),
                    if (publicado)
                      const Padding(
                        padding: EdgeInsets.only(top: 4),
                        child: Text('Ojo: si cambias la dirección de un artículo publicado, los enlaces antiguos dejarán de funcionar.',
                            style: TextStyle(fontSize: 11, color: Color(0xFF6B7280))),
                      ),
                    const SizedBox(height: 32),
                  ],
                ),
              ),
            ]),
          );
          },
        ),
      ),
    );
  }

  Widget _cfgEstado(BuildContext ctx, Color color, void Function(VoidCallback) setState) {
    final (txt, col, ico) = switch (_estadoGuardado) {
      EstadoBlog.publicado  => ('Publicado en la web', const Color(0xFF059669), Icons.public),
      EstadoBlog.programado => ('Programado', const Color(0xFF2563EB), Icons.schedule_rounded),
      EstadoBlog.borrador   => ('Borrador (no sale en la web)', const Color(0xFF6B7280), Icons.edit_note_rounded),
    };
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFE5E7EB))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(ico, size: 16, color: col),
          const SizedBox(width: 6),
          Text(txt, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: col)),
        ]),
        const SizedBox(height: 10),
        InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () async {
            final d = await elegirFechaHora(ctx, _fechaPublicacion,
                titulo: _estado == EstadoBlog.programado ? 'Se publicará el…' : 'Fecha del artículo');
            if (d != null) setState(() { _fechaPublicacion = d; _fechaCambiada = true; });
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(border: Border.all(color: const Color(0xFFE5E7EB)),
                borderRadius: BorderRadius.circular(8)),
            child: Row(children: [
              const Icon(Icons.event_outlined, size: 16, color: Color(0xFF9CA3AF)),
              const SizedBox(width: 8),
              Expanded(child: Text(fechaHoraLegible(_fechaPublicacion),
                  style: const TextStyle(fontSize: 13, color: Color(0xFF374151)))),
              const Text('Cambiar', style: TextStyle(fontSize: 12, color: Color(0xFF2563EB))),
            ]),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          _estado == EstadoBlog.programado
              ? 'Se publicará sola a esa hora (puede tardar unos minutos).'
              : _estadoGuardado == EstadoBlog.publicado
                  ? 'Es la fecha que se muestra en el artículo.'
                  : 'Para que salga solo en una fecha, usa Publicar → Programar.',
          style: const TextStyle(fontSize: 11, color: Color(0xFF6B7280)),
        ),
      ]),
    );
  }

  List<Widget> _cfgSeo(Color color, void Function(VoidCallback) setState) {
    final metaT = _metaTituloCtrl.text.trim();
    final metaD = _metaDescCtrl.text.trim();
    void anadirKeyword(String v) {
      final k = v.trim().toLowerCase();
      if (k.isNotEmpty && !_keywords.contains(k)) setState(() => _keywords.add(k));
      _keywordCtrl.clear();
    }
    return [
      const Divider(height: 1),
      const SizedBox(height: 14),
      const Text('SEO · cómo aparece en Google',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF111827))),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: _cfgLabel('Título para Google (meta title)')),
        contadorCaracteres(metaT.length, min: 30, max: 60),
      ]),
      TextField(
        controller: _metaTituloCtrl,
        onChanged: (_) => setState(() {}),
        decoration: _cfgDeco('Si lo dejas vacío se usa el título del artículo'),
      ),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: _cfgLabel('Descripción para Google (meta description)')),
        contadorCaracteres(metaD.length, min: 120, max: 160),
      ]),
      TextField(
        controller: _metaDescCtrl,
        maxLines: 3, minLines: 2,
        onChanged: (_) => setState(() {}),
        decoration: _cfgDeco('Si la dejas vacía se usa el resumen'),
      ),
      const SizedBox(height: 12),
      _cfgLabel('Palabras clave (la primera es la principal)'),
      TextField(
        controller: _keywordCtrl,
        decoration: _cfgDeco('Escribe y pulsa Enter').copyWith(
          suffixIcon: IconButton(icon: const Icon(Icons.add, size: 18),
              onPressed: () => anadirKeyword(_keywordCtrl.text)),
        ),
        onSubmitted: anadirKeyword,
      ),
      if (_keywords.isNotEmpty) ...[
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (var i = 0; i < _keywords.length; i++)
            Chip(
              avatar: i == 0 ? Icon(Icons.star_rounded, size: 14, color: color) : null,
              label: Text(_keywords[i], style: const TextStyle(fontSize: 11.5)),
              onDeleted: () => setState(() => _keywords.removeAt(i)),
              deleteIconColor: Colors.grey[500],
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
        ]),
      ],
      const SizedBox(height: 12),
      VistaGoogle(
        titulo: metaT.isNotEmpty ? metaT : _tituloCtrl.text.trim(),
        descripcion: metaD.isNotEmpty ? metaD : _resumenCtrl.text.trim(),
        slug: _slugCtrl.text.trim(),
      ),
      const SizedBox(height: 14),
      const Divider(height: 1),
    ];
  }

  Widget _cfgLabel(String label) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600,
        color: Color(0xFF374151), letterSpacing: .2)),
  );

  InputDecoration _cfgDeco(String? hint) => InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(color: Color(0xFFD1D5DB), fontSize: 13),
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: Color(0xFFE5E7EB))),
    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: Color(0xFFE5E7EB))),
    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: Color(0xFF6B7280))),
    filled: true, fillColor: Colors.white,
  );

  // ── Selector vinculado (autor / libro) ───────────────────────────────────

  Widget _selectorVinculado(
    BuildContext ctx, {
    required String label,
    required bool seleccionado,
    required VoidCallback onTap,
    required VoidCallback onClear,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: seleccionado
              ? const Color(0xFFF0FDF4)
              : Colors.white,
          border: Border.all(
            color: seleccionado
                ? const Color(0xFF86EFAC)
                : const Color(0xFFE5E7EB),
          ),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(children: [
          Icon(
            seleccionado ? Icons.check_circle_rounded : Icons.search_rounded,
            size: 15,
            color: seleccionado ? const Color(0xFF16A34A) : const Color(0xFF9CA3AF),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                color: seleccionado
                    ? const Color(0xFF15803D)
                    : const Color(0xFF9CA3AF),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          if (seleccionado)
            GestureDetector(
              onTap: onClear,
              child: const Icon(Icons.close_rounded, size: 14, color: Color(0xFF9CA3AF)),
            ),
        ]),
      ),
    );
  }

  Future<void> _abrirSelectorGenerico(
    BuildContext context,
    String titulo,
    List<Map<String, dynamic>> items,
    String campoLabel,
    String? seleccionadoId, {
    required void Function(String id, String label) onSelect,
    required VoidCallback onClear,
  }) async {
    final ctrl = TextEditingController();
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          final q = ctrl.text.toLowerCase();
          final filtrados = q.isEmpty
              ? items
              : items.where((a) =>
                  (a[campoLabel]?.toString() ?? '').toLowerCase().contains(q))
                  .toList();
          return SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.7,
            child: Column(children: [
              const SizedBox(height: 12),
              Container(width: 40, height: 4,
                  decoration: BoxDecoration(color: Colors.grey[300],
                      borderRadius: BorderRadius.circular(2))),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Vincular $titulo',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 10),
                  TextField(
                    controller: ctrl,
                    autofocus: true,
                    onChanged: (_) => setModal(() {}),
                    decoration: InputDecoration(
                      hintText: 'Buscar…',
                      prefixIcon: const Icon(Icons.search_rounded, size: 18),
                      suffixIcon: ctrl.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded, size: 16),
                              onPressed: () { ctrl.clear(); setModal(() {}); })
                          : null,
                      filled: true,
                      fillColor: const Color(0xFFF8F9FB),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: Color(0xFF2563EB))),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      isDense: true,
                    ),
                  ),
                ]),
              ),
              const Divider(height: 1),
              Expanded(child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 4),
                children: [
                  ListTile(
                    leading: Icon(Icons.close_rounded, size: 18, color: Colors.grey[400]),
                    title: Text('— Sin $titulo vinculado —',
                        style: const TextStyle(fontSize: 13, color: Colors.grey)),
                    onTap: () { onClear(); Navigator.pop(ctx); },
                  ),
                  ...filtrados.map((item) {
                    final id = item['id']?.toString() ?? '';
                    final label = item[campoLabel]?.toString() ?? '';
                    final isSelected = seleccionadoId == id;
                    return ListTile(
                      leading: Icon(Icons.check_circle_outline_rounded,
                          size: 18,
                          color: isSelected ? const Color(0xFF2563EB) : Colors.grey[300]),
                      title: Text(label, style: TextStyle(
                        fontSize: 13,
                        fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                      )),
                      selected: isSelected,
                      selectedTileColor: const Color(0xFF2563EB).withValues(alpha: 0.06),
                      onTap: () { onSelect(id, label); Navigator.pop(ctx); },
                    );
                  }),
                  if (filtrados.isEmpty)
                    Padding(padding: const EdgeInsets.all(24),
                      child: Center(child: Text('Sin resultados',
                          style: const TextStyle(color: Colors.grey, fontSize: 13)))),
                ],
              )),
            ]),
          );
        },
      ),
    );
  }

  // ── Diálogo enlace ────────────────────────────────────────────────────────

  void _mostrarDialogoEnlace(BuildContext context) {
    // Guardar selección antes de que el diálogo robe el foco
    final savedSel = _quillCtrl.selection;
    final haySeleccion = savedSel.isValid && savedSel.start != savedSel.end;

    final textoCtrl = TextEditingController(
      text: haySeleccion
          ? _quillCtrl.document.getPlainText(savedSel.start, savedSel.end - savedSel.start)
          : '',
    );
    final urlCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Insertar enlace'),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: textoCtrl,
            decoration: const InputDecoration(labelText: 'Texto del enlace'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: urlCtrl,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'URL', hintText: 'https://...'),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              final url   = urlCtrl.text.trim();
              final texto = textoCtrl.text.trim();
              if (url.isEmpty) return;

              if (haySeleccion) {
                // Aplicar enlace a la selección guardada
                _quillCtrl.updateSelection(savedSel, ChangeSource.local);
                _quillCtrl.formatSelection(LinkAttribute(url));
              } else if (texto.isNotEmpty) {
                // Insertar texto nuevo con el enlace
                final pos = savedSel.isValid ? savedSel.baseOffset
                    : _quillCtrl.document.length - 1;
                _quillCtrl.document.insert(pos, texto);
                _quillCtrl.updateSelection(
                    TextSelection(baseOffset: pos, extentOffset: pos + texto.length),
                    ChangeSource.local);
                _quillCtrl.formatSelection(LinkAttribute(url));
                _quillCtrl.updateSelection(
                    TextSelection.collapsed(offset: pos + texto.length),
                    ChangeSource.local);
              }

              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _editorFocusNode.requestFocus();
              });
            },
            child: const Text('Insertar'),
          ),
        ],
      ),
    );
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  String _mesLabel(int m) {
    const meses = ['enero','febrero','marzo','abril','mayo','junio',
                   'julio','agosto','septiembre','octubre','noviembre','diciembre'];
    return meses[m - 1];
  }
}
