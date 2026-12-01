import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/widgets/flux_toast.dart';
import '../modelo/reserva_vista.dart';
import '../pantallas/detalle_reserva_screen.dart';
import '../servicios/reservas_service.dart';
import 'paleta_reservas.dart';
import 'presentacion_reservas.dart';

/// Tarjeta de una reserva (cualquier canal). Si está pendiente muestra
/// «Aceptar» / «Rechazar» sin tener que abrir el detalle.
class TarjetaReserva extends StatelessWidget {
  final ReservaVista reserva;
  final String empresaId;
  final bool compact;

  const TarjetaReserva({
    super.key,
    required this.reserva,
    required this.empresaId,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final r = reserva;
    final color = EstadoReserva.color(r.estado);
    final fecha = r.fechaHora ?? DateTime.now();
    final canalColor = CanalReserva.color(r.canal);
    final p = PaletaReservas.actual;

    final seleccionada = SeleccionReservaScope.maybeOf(context)?.seleccionada == r.ref.id;

    return Card(
      color: seleccionada ? PaletaReservas.primario.withValues(alpha: 0.08) : p.superficie,
      surfaceTintColor: Colors.transparent,
      margin: const EdgeInsets.only(bottom: 8),
      elevation: compact ? 0.5 : 1.5,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: seleccionada ? PaletaReservas.primario : color.withValues(alpha: 0.25),
            width: seleccionada ? 1.5 : 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () {
          final sel = SeleccionReservaScope.maybeOf(context);
          if (sel != null) return sel.onSeleccionar(r.ref.id);
          Navigator.push(context, MaterialPageRoute(
            builder: (_) => DetalleReservaScreen.deReserva(r, empresaId: empresaId),
          ));
        },
        child: Padding(
          padding: EdgeInsets.all(compact ? 10 : 14),
          child: Column(children: [
            Row(children: [
              SizedBox(
                width: 46,
                child: Column(children: [
                  Text(DateFormat('HH:mm').format(fecha),
                      style: TextStyle(fontWeight: FontWeight.bold,
                          fontSize: compact ? 12 : 14, color: color)),
                  if (!compact)
                    Text(DateFormat('d MMM', 'es').format(fecha),
                        style: TextStyle(fontSize: 10, color: Colors.grey[500])),
                ]),
              ),
              Container(width: 3, height: compact ? 36 : 52,
                  decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(
                      child: Text(r.nombre,
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: p.texto),
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                    _Etiqueta(
                      icono: CanalReserva.icono(r.canal),
                      texto: CanalReserva.etiqueta(r.canal),
                      color: canalColor,
                    ),
                  ]),
                  if (r.servicio != null)
                    Text(r.servicio!, style: TextStyle(color: p.secundario, fontSize: 12),
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                  if (!compact)
                    Wrap(spacing: 10, children: [
                      if (r.profesional != null) _dato(Icons.person_pin, r.profesional!),
                      if (r.personas != null && r.personas! > 0)
                        _dato(Icons.people, '${r.personas} ${r.personas == 1 ? "persona" : "personas"}'),
                      if (r.telefono != null) _dato(Icons.phone, r.telefono!),
                    ]),
                ]),
              ),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                if (r.precio != null)
                  Text('€${r.precio!.toStringAsFixed(2)}',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: p.texto)),
                const SizedBox(height: 4),
                Tooltip(
                  message: EstadoReserva.etiqueta(r.estado),
                  child: Icon(EstadoReserva.icono(r.estado), color: color, size: 18),
                ),
              ]),
            ]),
            if (r.pendiente && !compact) ...[
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _rechazar(context),
                    icon: const Icon(Icons.close, size: 16),
                    label: const Text('Rechazar'),
                    style: OutlinedButton.styleFrom(foregroundColor: EstadoReserva.color(EstadoReserva.cancelada)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _aceptar(context),
                    icon: const Icon(Icons.check, size: 16),
                    label: const Text('Aceptar'),
                    style: FilledButton.styleFrom(backgroundColor: EstadoReserva.color(EstadoReserva.confirmada)),
                  ),
                ),
              ]),
            ],
          ]),
        ),
      ),
    );
  }

  static Widget _dato(IconData i, String t) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(i, size: 11, color: const Color(0xFF1976D2)),
        const SizedBox(width: 3),
        Text(t, style: const TextStyle(fontSize: 11, color: Color(0xFF1976D2), fontWeight: FontWeight.w600)),
      ]);

  Future<void> _aceptar(BuildContext context) async {
    try {
      await ReservasService().cambiarEstado(reserva.ref, EstadoReserva.confirmada);
      if (context.mounted) FluxToast.exito(context, 'Reserva confirmada · se avisa al cliente');
    } catch (e) {
      if (context.mounted) FluxToast.error(context, 'No se pudo confirmar: $e');
    }
  }

  Future<void> _rechazar(BuildContext context) async {
    final motivo = await pedirMotivoRechazo(context);
    if (motivo == null) return;
    try {
      await ReservasService().cambiarEstado(reserva.ref, EstadoReserva.cancelada, motivo: motivo);
      if (context.mounted) FluxToast.info(context, 'Reserva rechazada · se avisa al cliente');
    } catch (e) {
      if (context.mounted) FluxToast.error(context, 'No se pudo rechazar: $e');
    }
  }
}

/// Diálogo para el motivo de rechazo/cancelación (llega al cliente).
/// Devuelve null si se cancela el diálogo.
Future<String?> pedirMotivoRechazo(BuildContext context, {String titulo = 'Rechazar reserva'}) {
  final ctrl = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(titulo),
      content: TextField(
        controller: ctrl,
        maxLines: 3,
        maxLength: 300,
        decoration: const InputDecoration(
          labelText: 'Motivo (lo verá el cliente)',
          hintText: 'Ej: No hay disponibilidad a esa hora',
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Volver')),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
          style: FilledButton.styleFrom(backgroundColor: EstadoReserva.color(EstadoReserva.cancelada)),
          child: const Text('Confirmar'),
        ),
      ],
    ),
  );
}

class _Etiqueta extends StatelessWidget {
  final IconData icono;
  final String texto;
  final Color color;
  const _Etiqueta({required this.icono, required this.texto, required this.color});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icono, size: 11, color: color),
          const SizedBox(width: 3),
          Text(texto, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: color)),
        ]),
      );
}
