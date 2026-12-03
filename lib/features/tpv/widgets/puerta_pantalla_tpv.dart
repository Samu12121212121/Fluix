import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../services/tpv/operador_tpv_service.dart';
import '../../../services/tpv/pantalla_tpv_service.dart';
import 'operador_tpv_widgets.dart';

/// Controla la licencia del TPV por pantallas antes de mostrar el TPV.
///
/// Pide plaza al servidor al entrar, manda un latido cada minuto y libera la
/// plaza al salir. Si no hay plaza, enseña quién tiene abiertas las demás y
/// deja cerrarlas. Sin conexión deja trabajar (el TPV funciona offline).
class PuertaPantallaTpv extends StatefulWidget {
  final String empresaId;
  final Widget child;
  final PantallaTpvService? servicio;

  const PuertaPantallaTpv({
    super.key,
    required this.empresaId,
    required this.child,
    this.servicio,
  });

  @override
  State<PuertaPantallaTpv> createState() => _PuertaPantallaTpvState();
}

class _PuertaPantallaTpvState extends State<PuertaPantallaTpv> with WidgetsBindingObserver {
  late final PantallaTpvService _svc = widget.servicio ?? PantallaTpvService();
  EstadoPantallaTpv? _estado;
  Timer? _timer;
  bool _ocupada = false;
  bool _trabajando = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _abrir();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    OperadorTpvService.instancia.soltar();
    if (_ocupada) _svc.cerrar(widget.empresaId);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Al volver a primer plano, renovar enseguida (la plaza pudo caducar).
    if (state == AppLifecycleState.resumed && _ocupada) _latido();
  }

  Future<void> _abrir() async {
    setState(() => _trabajando = true);
    final e = await _svc.abrir(widget.empresaId);
    if (!mounted) return;
    _aplicar(e);
    setState(() => _trabajando = false);
  }

  Future<void> _latido() async {
    final e = await _svc.latido(widget.empresaId);
    if (!mounted) return;
    _aplicar(e);
  }

  void _aplicar(EstadoPantallaTpv e) {
    _ocupada = e.ok;
    _timer?.cancel();
    if (e.ok) {
      _timer = Timer.periodic(PantallaTpvService.intervaloLatido, (_) => _latido());
    } else {
      OperadorTpvService.instancia.soltar();
    }
    setState(() => _estado = e);
  }

  Future<void> _cerrarOtras() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cerrar las otras pantallas'),
        content: const Text(
            'Las demás pantallas del TPV se cerrarán y esta ocupará una plaza. '
            'Quien esté cobrando en ellas perderá la venta que no haya guardado.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Cerrarlas')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _trabajando = true);
    try {
      await _svc.cerrarOtras(widget.empresaId);
      await _abrir();
    } catch (e) {
      if (!mounted) return;
      setState(() => _trabajando = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = _estado;
    if (e == null) {
      return const SizedBox.expand(child: Center(child: CircularProgressIndicator()));
    }
    if (e.ok) return widget.child;
    return _Bloqueo(
      estado: e,
      trabajando: _trabajando,
      onReintentar: _abrir,
      onCerrarOtras: e.motivo == 'limite' ? _cerrarOtras : null,
    );
  }
}

class _Bloqueo extends StatelessWidget {
  final EstadoPantallaTpv estado;
  final bool trabajando;
  final VoidCallback onReintentar;
  final VoidCallback? onCerrarOtras;

  const _Bloqueo({
    required this.estado,
    required this.trabajando,
    required this.onReintentar,
    this.onCerrarOtras,
  });

  (IconData, String, String) get _textos => switch (estado.motivo) {
        'limite' => (
            Icons.desktop_access_disabled_outlined,
            'Todas las pantallas del TPV están en uso',
            'Tu empresa tiene contratadas ${estado.limite} '
                '${estado.limite == 1 ? 'pantalla' : 'pantallas'} a la vez. '
                'Cierra el TPV en otro dispositivo o ciérralo desde aquí.',
          ),
        'cerrada' => (
            Icons.logout_rounded,
            'Esta pantalla se cerró desde otro dispositivo',
            'Alguien cerró las demás pantallas del TPV. Puedes volver a abrirla '
                'si queda una plaza libre.',
          ),
        'sin_permiso' => (
            Icons.lock_outline_rounded,
            'Solo el titular o un encargado abre el TPV',
            'Los empleados cobran con su PIN en una pantalla que haya abierto el encargado.',
          ),
        _ => (
            Icons.point_of_sale_outlined,
            'El TPV no está contratado',
            'Tu empresa no tiene pantallas del TPV. Habla con Fluix para contratarlas.',
          ),
      };

  @override
  Widget build(BuildContext context) {
    final (icono, titulo, texto) = _textos;
    final hora = DateFormat('HH:mm');
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icono, size: 56, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 16),
            Text(titulo, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(texto, textAlign: TextAlign.center),
            if (estado.abiertas.isNotEmpty) ...[
              const SizedBox(height: 16),
              Card(
                child: Column(children: [
                  for (final p in estado.abiertas)
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.tablet_mac_outlined),
                      title: Text(p.usuario.isEmpty ? 'Pantalla' : p.usuario),
                      subtitle: Text([
                        if (p.dispositivo.isNotEmpty) p.dispositivo,
                        if (p.ultimoLatido != null) 'activa a las ${hora.format(p.ultimoLatido!.toLocal())}',
                      ].join(' · ')),
                    ),
                ]),
              ),
            ],
            const SizedBox(height: 20),
            if (trabajando)
              const CircularProgressIndicator()
            else
              Wrap(spacing: 12, runSpacing: 8, alignment: WrapAlignment.center, children: [
                if (estado.motivo != 'sin_licencia' && estado.motivo != 'sin_permiso')
                  OutlinedButton.icon(
                    onPressed: onReintentar,
                    icon: const Icon(Icons.refresh),
                    label: Text(estado.motivo == 'cerrada' ? 'Volver a abrir' : 'Reintentar'),
                  ),
                if (onCerrarOtras != null)
                  FilledButton.icon(
                    onPressed: onCerrarOtras,
                    icon: const Icon(Icons.close_fullscreen),
                    label: const Text('Cerrar las otras pantallas'),
                  ),
              ]),
          ]),
        ),
      ),
    );
  }
}

/// TPV con licencia por pantallas y franja de «quién cobra» (PIN).
/// Úsalo en todos los sitios que abren un TPV.
Widget envolverTpvConLicencia({
  required String empresaId,
  required Widget tpv,
  String nombreTitular = '',
}) {
  return PuertaPantallaTpv(
    empresaId: empresaId,
    child: Column(children: [
      BarraOperadorTpv(empresaId: empresaId, nombreTitular: nombreTitular),
      Expanded(child: tpv),
    ]),
  );
}
