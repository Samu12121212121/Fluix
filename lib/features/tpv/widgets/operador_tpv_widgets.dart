import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../services/tpv/operador_tpv_service.dart';

/// Franja superior del TPV: quién está cobrando y botón para cambiar
/// (el empleado elige su nombre y teclea su PIN).
class BarraOperadorTpv extends StatelessWidget {
  final String empresaId;
  final String nombreTitular;

  const BarraOperadorTpv({super.key, required this.empresaId, this.nombreTitular = ''});

  @override
  Widget build(BuildContext context) {
    final svc = OperadorTpvService.instancia;
    final esquema = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: svc,
      builder: (context, _) {
        final op = svc.operador;
        return Material(
          color: esquema.surfaceContainerHighest,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Row(children: [
              Icon(Icons.person_pin_outlined, size: 18, color: esquema.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  op != null
                      ? 'Cobra: ${op.nombre}'
                      : 'Cobra: ${nombreTitular.isEmpty ? 'encargado' : nombreTitular}',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              if (op != null)
                IconButton(
                  tooltip: 'Bloquear (vuelve a cobrar el encargado)',
                  icon: const Icon(Icons.lock_outline, size: 18),
                  onPressed: svc.soltar,
                ),
              TextButton.icon(
                icon: const Icon(Icons.dialpad, size: 18),
                label: const Text('Cambiar'),
                onPressed: () => mostrarIdentificacionTpv(context, empresaId),
              ),
            ]),
          ),
        );
      },
    );
  }
}

/// Elige empleado y pide su PIN. Devuelve true si se identificó.
Future<bool> mostrarIdentificacionTpv(BuildContext context, String empresaId) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (_) => _DialogoIdentificacion(empresaId: empresaId),
  );
  return r == true;
}

class _DialogoIdentificacion extends StatefulWidget {
  final String empresaId;
  const _DialogoIdentificacion({required this.empresaId});

  @override
  State<_DialogoIdentificacion> createState() => _DialogoIdentificacionState();
}

class _DialogoIdentificacionState extends State<_DialogoIdentificacion> {
  EmpleadoConPin? _elegido;
  String _pin = '';
  String? _error;

  void _pulsar(String d) {
    if (_pin.length >= 6) return;
    setState(() { _pin += d; _error = null; });
  }

  void _borrar() {
    if (_pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  void _validar() {
    final e = _elegido;
    if (e == null || _pin.length < 4) return;
    final r = OperadorTpvService.instancia
        .identificar(empresaId: widget.empresaId, empleado: e, pin: _pin);
    switch (r) {
      case ResultadoPin.correcto:
        Navigator.pop(context, true);
      case ResultadoPin.incorrecto:
        HapticFeedback.heavyImpact();
        setState(() { _pin = ''; _error = 'PIN incorrecto'; });
      case ResultadoPin.bloqueado:
        setState(() {
          _pin = '';
          _error = 'Demasiados intentos. Espera un minuto.';
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_elegido == null ? '¿Quién cobra?' : 'PIN de ${_elegido!.nombre}'),
      content: SizedBox(
        width: 320,
        child: _elegido == null ? _lista() : _teclado(),
      ),
      actions: [
        if (_elegido != null)
          TextButton(
            onPressed: () => setState(() { _elegido = null; _pin = ''; _error = null; }),
            child: const Text('Atrás'),
          ),
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
      ],
    );
  }

  Widget _lista() => StreamBuilder<List<EmpleadoConPin>>(
        stream: OperadorTpvService.empleadosConPin(widget.empresaId),
        builder: (context, snap) {
          if (snap.hasError) {
            return const Text('No se pudo cargar el equipo. Solo el titular o un '
                'encargado puede abrir esta lista.');
          }
          if (!snap.hasData) {
            return const SizedBox(height: 80, child: Center(child: CircularProgressIndicator()));
          }
          final lista = snap.data!;
          if (lista.isEmpty) {
            return const Text('Nadie tiene PIN de cobro todavía. Cada empleado lo fija '
                'en su perfil (Mi portal → PIN de cobro del TPV), o el encargado '
                'desde la ficha del empleado.');
          }
          return ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 360),
            child: ListView(shrinkWrap: true, children: [
              for (final e in lista)
                ListTile(
                  leading: CircleAvatar(
                    child: Text(e.nombre.isEmpty ? '?' : e.nombre.characters.first.toUpperCase()),
                  ),
                  title: Text(e.nombre.isEmpty ? 'Empleado' : e.nombre),
                  onTap: () => setState(() => _elegido = e),
                ),
            ]),
          );
        },
      );

  Widget _teclado() {
    Widget tecla(String t, {VoidCallback? onTap, IconData? icono}) => Padding(
          padding: const EdgeInsets.all(4),
          child: SizedBox(
            width: 72,
            height: 56,
            child: OutlinedButton(
              onPressed: onTap ?? () => _pulsar(t),
              child: icono != null ? Icon(icono) : Text(t, style: const TextStyle(fontSize: 22)),
            ),
          ),
        );
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Text(_pin.isEmpty ? '— — — —' : '●' * _pin.length,
          style: const TextStyle(fontSize: 26, letterSpacing: 6)),
      SizedBox(
        height: 24,
        child: _error == null
            ? null
            : Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
      ),
      for (final fila in const [['1', '2', '3'], ['4', '5', '6'], ['7', '8', '9']])
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [for (final t in fila) tecla(t)]),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        tecla('', icono: Icons.backspace_outlined, onTap: _borrar),
        tecla('0'),
        tecla('', icono: Icons.check, onTap: _pin.length >= 4 ? _validar : null),
      ]),
    ]);
  }
}

/// Diálogo para fijar el PIN de cobro de un empleado (el propio empleado,
/// o el titular/encargado para su equipo).
Future<void> mostrarDialogoFijarPinTpv(
  BuildContext context, {
  required String empresaId,
  required String uid,
  required String nombre,
}) async {
  final pin1 = TextEditingController();
  final pin2 = TextEditingController();
  String? error;
  bool guardando = false;
  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSt) => AlertDialog(
        title: const Text('PIN de cobro del TPV'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Con este PIN, ${nombre.isEmpty ? 'el empleado' : nombre} cobra en las '
              'pantallas del TPV y la venta queda a su nombre. De 4 a 6 cifras.'),
          const SizedBox(height: 12),
          TextField(
            controller: pin1,
            obscureText: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
            decoration: const InputDecoration(labelText: 'PIN nuevo', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: pin2,
            obscureText: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
            decoration: const InputDecoration(labelText: 'Repite el PIN', border: OutlineInputBorder()),
          ),
          if (error != null) ...[
            const SizedBox(height: 8),
            Text(error!, style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
          ],
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(
            onPressed: guardando
                ? null
                : () async {
                    if (!OperadorTpvService.pinValido(pin1.text)) {
                      setSt(() => error = 'El PIN debe tener entre 4 y 6 cifras.');
                      return;
                    }
                    if (pin1.text != pin2.text) {
                      setSt(() => error = 'Los PIN no coinciden.');
                      return;
                    }
                    setSt(() { guardando = true; error = null; });
                    try {
                      await OperadorTpvService.fijarPin(
                          empresaId: empresaId, uid: uid, nombre: nombre, pin: pin1.text);
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context)
                            .showSnackBar(const SnackBar(content: Text('PIN de cobro guardado')));
                      }
                    } catch (e) {
                      setSt(() { guardando = false; error = 'No se pudo guardar: $e'; });
                    }
                  },
            child: const Text('Guardar'),
          ),
        ],
      ),
    ),
  );
  unawaited(Future<void>.delayed(const Duration(milliseconds: 400), () {
    pin1.dispose();
    pin2.dispose();
  }));
}
