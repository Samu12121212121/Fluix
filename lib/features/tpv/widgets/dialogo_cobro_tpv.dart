import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../services/tpv/terminal_fisica_service.dart';
import 'cobro_tpv_componentes.dart';

/// Diálogo de cobro común a todos los TPV: total, métodos de pago en una
/// línea, teclado numérico propio, cambio, mixto, dividir por personas,
/// terminal física y propina opcional.
///
/// Devuelve un mapa con `metodo` (efectivo, tarjeta, mixto, split, bizum…;
/// el datáfono integrado se devuelve como `tarjeta`), `importe_efectivo`,
/// `importe_tarjeta`, `importes` (desglose por método), `propina` y
/// `total_final`.
class DialogoCobroTpv extends StatefulWidget {
  final double total;
  final String empresaId;
  final bool mostrarPropina;

  /// Método seleccionado al abrir (p. ej. el botón «Tarjeta» de la tienda).
  final String metodoInicial;

  /// Métodos extra que se muestran siempre, aunque no estén en la
  /// configuración de cobro (p. ej. `bizum` en la tienda).
  final List<String> metodosFijos;

  /// Color de acento; por defecto el del tema.
  final Color? colorPrimario;

  const DialogoCobroTpv({
    super.key,
    required this.total,
    required this.empresaId,
    this.mostrarPropina = true,
    this.metodoInicial = 'efectivo',
    this.metodosFijos = const [],
    this.colorPrimario,
  });

  @override
  State<DialogoCobroTpv> createState() => _DialogoCobroTpvState();
}

class _DialogoCobroTpvState extends State<DialogoCobroTpv> {
  late String _metodo = widget.metodoInicial;
  final _entregaCtrl = TextEditingController();
  final _efectivoMixtoCtrl = TextEditingController();
  final _tarjetaMixtoCtrl = TextEditingController();
  double _cambio = 0;

  // Propina
  double _propina = 0.0;
  final _propinaCtrl = TextEditingController();

  // Métodos extra (Bizum, Transferencia, etc. desde config)
  List<({String id, String emoji, String label})> _metodosExtra = const [];

  // Split bill
  int _splitPersonas = 2;
  late List<TextEditingController> _splitCtrls;

  // Terminal física
  bool _terminalProcesando = false;
  String _terminalEstado = '';
  String? _terminalError;

  double get _totalFinal => widget.total + _propina;
  double get _efectivoMixto =>
      double.tryParse(_efectivoMixtoCtrl.text.replaceAll(',', '.')) ?? 0;
  double get _tarjetaMixto =>
      double.tryParse(_tarjetaMixtoCtrl.text.replaceAll(',', '.')) ?? 0;
  double get _restoMixto =>
      (_totalFinal - _efectivoMixto - _tarjetaMixto);

  @override
  void initState() {
    super.initState();
    final importe = (widget.total / _splitPersonas).toStringAsFixed(2).replaceAll('.', ',');
    _splitCtrls = List.generate(_splitPersonas, (_) => TextEditingController(text: importe));
    _metodosExtra = _candidatos.where((m) => widget.metodosFijos.contains(m.id)).toList();
    _cargarMetodosExtra();
  }

  static const _candidatos = [
    (id: 'bizum',         emoji: '📱', label: 'Bizum'),
    (id: 'transferencia', emoji: '🏦', label: 'Transferencia'),
    (id: 'cheque_regalo', emoji: '🎁', label: 'Cheque regalo'),
  ];

  Future<void> _cargarMetodosExtra() async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('empresas').doc(widget.empresaId)
          .collection('configuracion').doc('tpv_cobro').get();
      if (!mounted) return;
      if (!doc.exists) return;
      final habilitados = (doc.data()?['metodos_habilitados'] as List?)
          ?.map((e) => e.toString()).toSet() ?? {};
      final custom = (doc.data()?['metodos_custom'] as List?)
          ?.map((e) => e.toString()).toList() ?? const <String>[];
      setState(() => _metodosExtra = [
            ..._candidatos.where((m) =>
                habilitados.contains(m.id) || widget.metodosFijos.contains(m.id)),
            for (var i = 0; i < custom.length; i++)
              (id: 'custom_$i', emoji: '', label: custom[i]),
          ]);
    } catch (_) {}
  }

  Future<void> _iniciarCobroTerminal() async {
    setState(() { _terminalProcesando = true; _terminalEstado = 'procesando'; _terminalError = null; });
    final resultado = await TerminalFisicaService().cobrar(
      _totalFinal,
      descripcion: 'Venta TPV ${_totalFinal.toStringAsFixed(2)}€',
    );
    if (!mounted) return;
    if (resultado.esManual) {
      setState(() { _terminalProcesando = false; _terminalEstado = 'manual'; });
    } else if (resultado.exito) {
      setState(() { _terminalProcesando = false; _terminalEstado = 'exito'; });
    } else {
      setState(() { _terminalProcesando = false; _terminalEstado = 'error'; _terminalError = resultado.error; });
    }
  }

  void _setSplitPersonas(int n) {
    for (final c in _splitCtrls) c.dispose();
    final importe = (_totalFinal / n).toStringAsFixed(2).replaceAll('.', ',');
    setState(() {
      _activo = null;
      _splitPersonas = n;
      _splitCtrls = List.generate(n, (_) => TextEditingController(text: importe));
    });
  }

  double get _totalSplit => _splitCtrls.fold(0.0, (s, c) => s + (double.tryParse(c.text.replaceAll(',', '.')) ?? 0));

  @override
  void dispose() {
    _entregaCtrl.dispose();
    _propinaCtrl.dispose();
    _efectivoMixtoCtrl.dispose();
    _tarjetaMixtoCtrl.dispose();
    for (final c in _splitCtrls) c.dispose();
    super.dispose();
  }

  void _calcularCambio(String val) {
    final entrega = double.tryParse(val.replaceAll(',', '.')) ?? 0;
    setState(() =>
    _cambio = (entrega - _totalFinal).clamp(0, double.infinity));
  }

  void _autoRellenarTarjeta() {
    final ef = _efectivoMixto;
    if (ef >= 0 && ef <= _totalFinal) {
      _ponerImporte(_tarjetaMixtoCtrl, _totalFinal - ef);
    }
  }

  void _autoRellenarEfectivo() {
    final ta = _tarjetaMixto;
    if (ta >= 0 && ta <= _totalFinal) {
      _ponerImporte(_efectivoMixtoCtrl, _totalFinal - ta);
    }
  }

  // ── Teclado numérico propio ─────────────────────────────────────────────
  // Los importes se escriben con este teclado: en la tablet no aparece el
  // teclado del sistema (que tapaba y aplastaba el diálogo) y siempre es
  // numérico. Un teclado físico sigue funcionando.
  TextEditingController? _activo;

  TextEditingController? get _campoPorDefecto => switch (_metodo) {
        'efectivo' => _entregaCtrl,
        'mixto' => _efectivoMixtoCtrl,
        'split' => _splitCtrls.isNotEmpty ? _splitCtrls.first : null,
        _ => widget.mostrarPropina ? _propinaCtrl : null,
      };

  TextEditingController? get _campoActivo {
    final a = _activo;
    if (a == null) return _campoPorDefecto;
    final valido = identical(a, _propinaCtrl) ||
        (identical(a, _entregaCtrl) && _metodo == 'efectivo') ||
        ((identical(a, _efectivoMixtoCtrl) || identical(a, _tarjetaMixtoCtrl)) && _metodo == 'mixto') ||
        (_metodo == 'split' && _splitCtrls.any((c) => identical(c, a)));
    return valido ? a : _campoPorDefecto;
  }

  static double _num(String v) => double.tryParse(v.replaceAll(',', '.')) ?? 0;

  void _alCambiar(TextEditingController c) {
    if (identical(c, _propinaCtrl)) {
      _propina = _num(c.text);
      _calcularCambio(_entregaCtrl.text);
    } else if (identical(c, _entregaCtrl)) {
      _calcularCambio(c.text);
    } else {
      setState(() {});
    }
  }

  void _ponerImporte(TextEditingController c, double v) {
    final t = v.toStringAsFixed(2).replaceAll('.', ',');
    c.value = TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
    _alCambiar(c);
  }

  void _tecla(String k) {
    final c = _campoActivo;
    if (c == null) return;
    var t = c.text;
    if (k == 'borrar') {
      if (t.isNotEmpty) t = t.substring(0, t.length - 1);
    } else if (k == 'C') {
      t = '';
    } else if (k == ',') {
      if (t.contains(',') || t.contains('.')) return;
      t = t.isEmpty ? '0,' : '$t,';
    } else {
      final sep = t.contains(',') ? ',' : (t.contains('.') ? '.' : null);
      if (sep != null && t.split(sep)[1].length >= 2) return;
      t = t == '0' ? k : '$t$k';
    }
    c.value = TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
    _alCambiar(c);
  }

  Widget _campoImporte(TextEditingController c, String label, IconData icono,
      {bool autofocus = false}) {
    final base = Theme.of(context).colorScheme;
    final cs = widget.colorPrimario == null
        ? base
        : base.copyWith(primary: widget.colorPrimario);
    final activo = identical(_campoActivo, c);
    return TextField(
      controller: c,
      autofocus: autofocus,
      keyboardType: TextInputType.none,
      showCursor: true,
      onTap: () => setState(() => _activo = c),
      onChanged: (_) => _alCambiar(c),
      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icono, size: 20),
        suffixText: '€',
        isDense: true,
        filled: true,
        fillColor: activo ? cs.primary.withValues(alpha: 0.06) : null,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(
              color: activo ? cs.primary : cs.outlineVariant, width: activo ? 1.6 : 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: cs.primary, width: 1.6),
        ),
      ),
    );
  }

  Widget _chipsImporte(List<(String, double)> opciones, TextEditingController c) =>
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final (label, v) in opciones)
          ActionChip(
            label: Text(label, style: const TextStyle(fontSize: 12)),
            visualDensity: VisualDensity.compact,
            onPressed: () => setState(() {
              _activo = c;
              _ponerImporte(c, v);
            }),
          ),
      ]);

  @override
  Widget build(BuildContext context) {
    final color = widget.colorPrimario;
    if (color == null) return _construir(context);
    final base = Theme.of(context);
    return Theme(
      data: base.copyWith(colorScheme: base.colorScheme.copyWith(primary: color)),
      child: Builder(builder: _construir),
    );
  }

  Widget _construir(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fmt = NumberFormat.currency(locale: 'es_ES', symbol: '€', decimalDigits: 2);
    final pantalla = MediaQuery.sizeOf(context);
    final dosColumnas = pantalla.width >= 760;
    final mostrarTeclado = _campoPorDefecto != null;
    final anchoContenido = dosColumnas
        ? 700.0
        : (pantalla.width - 32 - 40).clamp(260.0, 380.0);
    final anchoIzq = dosColumnas && mostrarTeclado ? anchoContenido - 260 : anchoContenido;

    const iconosExtra = {
      'bizum': Icons.qr_code,
      'transferencia': Icons.account_balance,
      'cheque_regalo': Icons.card_giftcard,
    };
    final metodos = <(String, String, IconData)>[
      ('efectivo', 'Efectivo', Icons.payments_outlined),
      ('tarjeta', 'Tarjeta', Icons.credit_card),
      ('mixto', 'Mixto', Icons.swap_horiz),
      ('split', 'Dividir', Icons.group_outlined),
      ('terminal', 'Terminal', Icons.credit_score),
      for (final m in _metodosExtra) (m.id, m.label, iconosExtra[m.id] ?? Icons.payment),
    ];

    final izquierda = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── Total ──────────────────────────────────────────────────────────
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: cs.primary.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: cs.primary.withValues(alpha: 0.25)),
          ),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Total a cobrar',
                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                if (_propina > 0)
                  Text('${fmt.format(widget.total)} + ${fmt.format(_propina)} propina',
                      style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
              ]),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(fmt.format(_totalFinal),
                  style: TextStyle(
                      fontSize: 28, fontWeight: FontWeight.w800, color: cs.primary)),
            ),
          ]),
        ),
        const SizedBox(height: 14),
        // ── Método de pago ─────────────────────────────────────────────────
        Builder(builder: (_) {
          // AlertDialog mide el ancho intrínseco: aquí no vale LayoutBuilder.
          final porFila = anchoIzq >= 400 ? 5 : 3;
          final ancho = ((anchoIzq - (porFila - 1) * 8) / porFila).floorToDouble();
          return Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (id, label, icono) in metodos)
              SizedBox(
                width: ancho,
                child: PagoChipTpv(
                  label: label,
                  icon: icono,
                  selected: _metodo == id,
                  onTap: () => setState(() {
                    _metodo = id;
                    _activo = null;
                    if (id == 'terminal') {
                      _terminalEstado = '';
                      _terminalError = null;
                    }
                  }),
                ),
              ),
          ]);
        }),
        const SizedBox(height: 14),
        if (_metodo == 'efectivo') ...[
          _campoImporte(_entregaCtrl, 'Entrega el cliente', Icons.payments_outlined),
          const SizedBox(height: 6),
          _chipsImporte([
            ('Exacto', _totalFinal),
            ('5 €', 5), ('10 €', 10), ('20 €', 20), ('50 €', 50),
          ], _entregaCtrl),
          if (_cambio > 0) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFF2F8F6B).withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(children: [
                const Expanded(
                  child: Text('Cambio a devolver',
                      style: TextStyle(color: Color(0xFF1F6B4F), fontWeight: FontWeight.w600)),
                ),
                Text(fmt.format(_cambio),
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, color: Color(0xFF1F6B4F), fontSize: 20)),
              ]),
            ),
          ],
        ],
        if (_metodo == 'mixto') ...[
          Row(children: [
            Expanded(child: _campoImporte(_efectivoMixtoCtrl, 'Efectivo', Icons.payments_outlined)),
            IconButton(
              tooltip: 'Poner el resto',
              icon: const Icon(Icons.south, size: 18),
              onPressed: _autoRellenarEfectivo,
            ),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: _campoImporte(_tarjetaMixtoCtrl, 'Tarjeta', Icons.credit_card)),
            IconButton(
              tooltip: 'Poner el resto',
              icon: const Icon(Icons.south, size: 18),
              onPressed: _autoRellenarTarjeta,
            ),
          ]),
          const SizedBox(height: 8),
          EstadoRepartoTpv(
            ok: _restoMixto.abs() < 0.01,
            texto: _restoMixto.abs() < 0.01
                ? '${fmt.format(_efectivoMixto)} efectivo + ${fmt.format(_tarjetaMixto)} tarjeta'
                : _restoMixto > 0
                    ? 'Faltan ${fmt.format(_restoMixto)} por asignar'
                    : 'Sobran ${fmt.format(-_restoMixto)}',
          ),
        ],
        if (_metodo == 'tarjeta')
          Row(children: [
            Icon(Icons.info_outline, size: 16, color: cs.onSurfaceVariant),
            const SizedBox(width: 6),
            Expanded(
              child: Text('Cobra ${fmt.format(_totalFinal)} en el datáfono y confirma.',
                  style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
            ),
          ]),
        if (_metodosExtra.any((m) => m.id == _metodo))
          Row(children: [
            Icon(Icons.info_outline, size: 16, color: cs.onSurfaceVariant),
            const SizedBox(width: 6),
            Expanded(
              child: Text('Comprueba que has recibido ${fmt.format(_totalFinal)} y confirma.',
                  style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
            ),
          ]),
        if (_metodo == 'split') ...[
          Row(children: [
            Text('Personas', style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
            const SizedBox(width: 8),
            Expanded(
              child: Wrap(spacing: 6, children: [
                for (final n in [2, 3, 4, 5, 6])
                  ChoiceChip(
                    label: Text('$n'),
                    selected: _splitPersonas == n,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => _setSplitPersonas(n),
                  ),
              ]),
            ),
          ]),
          const SizedBox(height: 10),
          for (var i = 0; i < _splitPersonas; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _campoImporte(_splitCtrls[i], 'Persona ${i + 1}', Icons.person_outline),
            ),
          EstadoRepartoTpv(
            ok: (_totalSplit - _totalFinal).abs() < 0.01,
            texto: (_totalSplit - _totalFinal).abs() < 0.01
                ? 'La suma cuadra: ${fmt.format(_totalSplit)}'
                : 'Faltan ${fmt.format(_totalFinal - _totalSplit)} por repartir',
          ),
        ],
        if (_metodo == 'terminal')
          UiTerminalFisicaTpv(
            total: _totalFinal,
            estado: _terminalEstado,
            error: _terminalError,
            procesando: _terminalProcesando,
            onIniciarCobro: _iniciarCobroTerminal,
            onConfirmarManual: () => setState(() => _terminalEstado = 'exito'),
            onRechazar: () => setState(() { _terminalEstado = 'error'; _terminalError = 'Pago rechazado'; }),
          ),
        // ── Propina ─────────────────────────────────────────────────────────
        if (widget.mostrarPropina) ...[
          const SizedBox(height: 14),
          _campoImporte(_propinaCtrl, 'Propina (opcional)', Icons.volunteer_activism_outlined),
          const SizedBox(height: 6),
          _chipsImporte([('Sin propina', 0), ('1 €', 1), ('2 €', 2), ('5 €', 5)], _propinaCtrl),
        ],
      ],
    );

    return AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      titlePadding: const EdgeInsets.fromLTRB(20, 14, 8, 0),
      contentPadding: const EdgeInsets.fromLTRB(20, 10, 20, 4),
      actionsPadding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
      title: Row(children: [
        const Expanded(
          child: Text('Cobrar', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
        ),
        IconButton(
          tooltip: 'Cancelar',
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.pop(context),
        ),
      ]),
      content: SizedBox(
        width: anchoContenido,
        child: dosColumnas
            ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: izquierda),
                if (mostrarTeclado) ...[
                  const SizedBox(width: 20),
                  SizedBox(width: 240, child: TecladoImporteTpv(onTecla: _tecla)),
                ],
              ])
            : Column(mainAxisSize: MainAxisSize.min, children: [
                izquierda,
                if (mostrarTeclado) ...[
                  const SizedBox(height: 12),
                  TecladoImporteTpv(onTecla: _tecla),
                ],
              ]),
      ),
      actions: [
        SizedBox(
          width: double.infinity,
          height: 52,
          child: FilledButton(
            onPressed: _metodo == 'terminal' && _terminalEstado != 'exito' ? null : _confirmar,
            child: Text('Cobrar ${fmt.format(_totalFinal)}',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          ),
        ),
      ],
    );
  }

  void _confirmar() {
    double efectivo = 0, tarjeta = 0;
    if (_metodo == 'efectivo') {
      efectivo = _totalFinal;
    } else if (_metodo == 'tarjeta' || _metodo == 'terminal') {
      tarjeta = _totalFinal;
    } else if (_metodo == 'split') {
      if ((_totalSplit - _totalFinal).abs() > 0.01) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Los importes por persona no suman el total')),
        );
        return;
      }
      efectivo = _totalFinal;
    } else if (_metodo == 'mixto') {
      efectivo = _efectivoMixto;
      tarjeta = _tarjetaMixto;
      if ((efectivo + tarjeta - _totalFinal).abs() > 0.01) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Efectivo + tarjeta no suman el total')),
        );
        return;
      }
    }
    final esExtra = _metodosExtra.any((m) => m.id == _metodo);
    Navigator.pop(context, {
      // El datáfono integrado es un cobro con tarjeta.
      'metodo': _metodo == 'terminal' ? 'tarjeta' : _metodo,
      'importe_efectivo': efectivo,
      'importe_tarjeta': tarjeta,
      'propina': _propina,
      'total_final': _totalFinal,
      if (_metodo == 'split') ...{
        'split_personas': _splitPersonas,
        'split_importes': _splitCtrls.map((c) => _num(c.text)).toList(),
      },
      // Desglose real por método, para el cierre de caja.
      'importes': <String, double>{
        if (esExtra) _metodo: _totalFinal,
        if (!esExtra && efectivo > 0) 'efectivo': efectivo,
        if (!esExtra && tarjeta > 0) 'tarjeta': tarjeta,
      },
    });
  }
}
