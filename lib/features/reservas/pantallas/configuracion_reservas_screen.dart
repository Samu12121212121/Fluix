import 'package:flutter/material.dart';

import '../../../core/utils/app_settings.dart';
import '../../../core/widgets/fluix_app_bar.dart';
import '../../../core/widgets/flux_toast.dart';
import '../widgets/paleta_reservas.dart';
import 'ajustes/ajustes_modelo.dart';
import 'ajustes/seccion_cierres.dart';
import 'ajustes/seccion_horario.dart';
import 'ajustes/seccion_reglas.dart';

/// Configuración de reservas: horario, cierres, reglas y canales.
///
/// Lo que se guarda aquí lo aplica el servidor a todas las reservas que
/// llegan de fuera (web, Explorar, WhatsApp) — ver ajustes_modelo.dart.
class ConfiguracionReservasScreen extends StatefulWidget {
  final String empresaId;
  /// Si se indica, va dentro del panel del dashboard (sin barra propia) y
  /// esto vuelve a la lista de reservas.
  final VoidCallback? onCerrar;
  /// Solo para pruebas: configuración ya cargada (sin Firestore).
  @visibleForTesting
  final AjustesReservas? ajustesPrueba;
  const ConfiguracionReservasScreen({super.key, required this.empresaId, this.onCerrar, this.ajustesPrueba});

  @override
  State<ConfiguracionReservasScreen> createState() => _ConfiguracionReservasScreenState();
}

class _ConfiguracionReservasScreenState extends State<ConfiguracionReservasScreen> {
  static const _secciones = [
    (Icons.schedule_rounded, 'Horario', 'Días y franjas'),
    (Icons.event_busy_rounded, 'Cierres', 'Vacaciones y festivos'),
    (Icons.rule_rounded, 'Reglas', 'Plazas, antelación, confirmación'),
    (Icons.public_rounded, 'Canales', 'Web, enlace y Explorar'),
  ];

  AjustesReservas? _a;
  String _guardada = '';
  int _seccion = 0;
  bool _guardando = false;
  String? _error;

  bool get _cambios => _a != null && _a!.huella != _guardada;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    if (widget.ajustesPrueba != null) {
      _a = widget.ajustesPrueba;
      _guardada = _a!.huella;
      return;
    }
    try {
      final a = await AjustesReservas.cargar(widget.empresaId);
      if (mounted) setState(() { _a = a; _guardada = a.huella; });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _guardar() async {
    if (_a == null) return;
    setState(() => _guardando = true);
    try {
      await _a!.guardar(widget.empresaId);
      _guardada = _a!.huella;
      if (mounted) FluxToast.exito(context, 'Configuración guardada');
    } catch (e) {
      if (mounted) FluxToast.error(context, 'No se pudo guardar: $e');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<bool> _confirmarSalida() async {
    if (!_cambios) return true;
    final salir = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tienes cambios sin guardar'),
        content: const Text('¿Quieres guardarlos antes de salir?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Salir sin guardar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Seguir editando')),
        ],
      ),
    );
    return salir == true;
  }

  Future<void> _volver() async {
    if (!await _confirmarSalida()) return;
    if (widget.onCerrar != null) {
      widget.onCerrar!();
    } else if (mounted) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: AppSettings.darkMode,
      builder: (context, _, __) {
        final p = PaletaReservas.actual;
        final embebida = widget.onCerrar != null;
        return PopScope(
          canPop: !_cambios,
          onPopInvokedWithResult: (hecho, _) { if (!hecho) _volver(); },
          child: Scaffold(
            backgroundColor: p.fondo,
            appBar: embebida ? null : FluixAppBar(titulo: 'Configuración de reservas', showLeading: true),
            body: _error != null
                ? Center(child: Text('No se pudo cargar: $_error', style: TextStyle(color: p.secundario)))
                : _a == null
                    ? const Center(child: CircularProgressIndicator())
                    : Column(children: [
                        _cabecera(p, embebida),
                        Expanded(child: _cuerpo(p)),
                        if (_cambios) _barraCambios(p),
                      ]),
          ),
        );
      },
    );
  }

  Widget _cabecera(PaletaReservas p, bool embebida) => Container(
        color: p.superficie,
        padding: const EdgeInsets.fromLTRB(12, 10, 16, 12),
        child: Row(children: [
          if (embebida)
            IconButton(
              tooltip: 'Volver a reservas',
              icon: Icon(Icons.arrow_back_rounded, color: p.secundario),
              onPressed: _volver,
            ),
          const SizedBox(width: 4),
          Container(
            width: 40, height: 40,
            decoration: BoxDecoration(
              color: PaletaReservas.primario.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.tune_rounded, color: PaletaReservas.primario, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Configuración de reservas',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: p.texto)),
              const SizedBox(height: 2),
              Text(_a!.resumen, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: p.secundario)),
            ]),
          ),
        ]),
      );

  Widget _cuerpo(PaletaReservas p) {
    final contenido = switch (_seccion) {
      0 => SeccionHorario(a: _a!, onCambio: () => setState(() {})),
      1 => SeccionCierres(a: _a!, onCambio: () => setState(() {})),
      2 => SeccionReglas(a: _a!, onCambio: () => setState(() {})),
      _ => SeccionCanales(a: _a!, empresaId: widget.empresaId, onCambio: () => setState(() {})),
    };
    return LayoutBuilder(builder: (context, c) {
      final ancho = c.maxWidth >= 860;
      final lista = ListView(
        padding: EdgeInsets.fromLTRB(ancho ? 24 : 16, 16, ancho ? 24 : 16, 32),
        children: [
          Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 820), child: contenido)),
        ],
      );
      if (ancho) {
        return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            width: 240,
            decoration: BoxDecoration(color: p.superficie, border: Border(right: BorderSide(color: p.borde))),
            child: ListView(padding: const EdgeInsets.all(12), children: [
              for (var i = 0; i < _secciones.length; i++) _itemMenu(p, i),
            ]),
          ),
          Expanded(child: lista),
        ]);
      }
      return Column(children: [
        Container(
          color: p.superficie,
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            children: [
              for (var i = 0; i < _secciones.length; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    avatar: Icon(_secciones[i].$1, size: 16,
                        color: _seccion == i ? PaletaReservas.primario : p.secundario),
                    label: Text(_secciones[i].$2),
                    selected: _seccion == i,
                    showCheckmark: false,
                    selectedColor: PaletaReservas.primario.withValues(alpha: 0.14),
                    labelStyle: TextStyle(fontWeight: FontWeight.w700,
                        color: _seccion == i ? PaletaReservas.primario : p.texto),
                    onSelected: (_) => setState(() => _seccion = i),
                  ),
                ),
            ],
          ),
        ),
        Divider(height: 1, color: p.borde),
        Expanded(child: lista),
      ]);
    });
  }

  Widget _itemMenu(PaletaReservas p, int i) {
    final sel = _seccion == i;
    final s = _secciones[i];
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: sel ? PaletaReservas.primario.withValues(alpha: 0.10) : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => setState(() => _seccion = i),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(children: [
              Icon(s.$1, size: 20, color: sel ? PaletaReservas.primario : p.secundario),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(s.$2, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700,
                      color: sel ? PaletaReservas.primario : p.texto)),
                  Text(s.$3, style: TextStyle(fontSize: 11.5, color: p.secundario)),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _barraCambios(PaletaReservas p) => Container(
        decoration: BoxDecoration(
          color: p.superficie,
          border: Border(top: BorderSide(color: p.borde)),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 12, offset: const Offset(0, -2))],
        ),
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: SafeArea(
          top: false,
          child: Row(children: [
            const Icon(Icons.edit_note_rounded, color: Color(0xFFF59E0B)),
            const SizedBox(width: 8),
            Expanded(child: Text('Cambios sin guardar',
                style: TextStyle(fontWeight: FontWeight.w700, color: p.texto))),
            TextButton(
              onPressed: _guardando ? null : () async {
                final a = await AjustesReservas.cargar(widget.empresaId);
                if (mounted) setState(() { _a = a; _guardada = a.huella; });
              },
              child: const Text('Descartar'),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: _guardando ? null : _guardar,
              icon: _guardando
                  ? const SizedBox(width: 16, height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.check_rounded, size: 18),
              label: const Text('Guardar'),
              style: FilledButton.styleFrom(backgroundColor: PaletaReservas.primario),
            ),
          ]),
        ),
      );
}
