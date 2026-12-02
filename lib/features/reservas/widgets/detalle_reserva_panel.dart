import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/widgets/flux_toast.dart';
import '../../../services/email_service.dart';
import '../modelo/reserva_vista.dart';
import '../servicios/reservas_service.dart';
import 'form_reserva.dart';
import 'paleta_reservas.dart';
import 'tarjeta_reserva.dart' show pedirMotivoRechazo;

/// Contenido del detalle de una reserva. En ordenador va en el panel derecho
/// del módulo ([enPanel]); en móvil, dentro de DetalleReservaScreen.
class DetalleReservaPanel extends StatelessWidget {
  final ReservaVista reserva;
  final String empresaId;
  final bool enPanel;
  final VoidCallback? onCerrar;
  const DetalleReservaPanel({super.key, required this.reserva, required this.empresaId,
      this.enPanel = false, this.onCerrar});

  String get _alergenos {
    final d = reserva.datos;
    final det = (d['detalle_alergenos'] ?? d['alergenos_detalle'] ?? d['alergias_detalle'] ?? '').toString();
    if (det.isNotEmpty) return det;
    if (d['alergenos'] is String) return d['alergenos'] as String;
    return d['alergenos'] == true ? 'Sí (sin detalle)' : '';
  }

  static DateTime? _fecha(Object? v) => v is Timestamp ? v.toDate() : v is String ? DateTime.tryParse(v) : null;

  static String _relativo(DateTime f) {
    final dif = f.difference(DateTime.now());
    final m = dif.inMinutes.abs();
    final t = m < 60 ? '$m min' : m < 60 * 24 ? '${(m / 60).round()} h' : '${(m / 1440).round()} días';
    return dif.isNegative ? 'hace $t' : 'dentro de $t';
  }

  @override
  Widget build(BuildContext context) {
    final p = PaletaReservas.actual;
    final r = reserva;
    final contenido = <Widget>[
      _cabecera(context, p),
      const SizedBox(height: 14),
      if (r.telefono != null || r.email != null) ...[_contacto(context, p), const SizedBox(height: 14)],
      _datos(p),
      if (_alergenos.isNotEmpty) ...[const SizedBox(height: 12), _aviso(p, Icons.warning_amber_rounded,
          const Color(0xFFF59E0B), 'Alergias o intolerancias', _alergenos)],
      if ((r.notas ?? '').isNotEmpty) ...[const SizedBox(height: 12),
          _aviso(p, Icons.notes_rounded, p.secundario, 'Notas', r.notas!)],
      if ((r.mensajeNegocio ?? '').isNotEmpty) ...[const SizedBox(height: 12),
          _aviso(p, Icons.chat_bubble_outline_rounded, PaletaReservas.primario, 'Mensaje enviado al cliente', r.mensajeNegocio!)],
      if (r.estado == EstadoReserva.cancelada) ...[const SizedBox(height: 12),
          _aviso(p, Icons.cancel_outlined, EstadoReserva.color(EstadoReserva.cancelada),
              r.canceladaPor == 'cliente' ? 'Cancelada por el cliente' : 'Cancelada',
              r.motivoCancelacion ?? 'Sin motivo indicado')],
      const SizedBox(height: 12),
      _sistema(p),
    ];

    final acciones = _acciones(context, p);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (enPanel)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 6, 0),
          child: Row(children: [
            Text('Detalle', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: p.texto)),
            const Spacer(),
            IconButton(icon: Icon(Icons.edit_outlined, color: p.secundario, size: 20), tooltip: 'Editar',
                onPressed: () => FormReserva.editar(context, empresaId: empresaId, reserva: r)),
            IconButton(icon: Icon(Icons.close_rounded, color: p.secundario, size: 20), tooltip: 'Cerrar',
                onPressed: onCerrar),
          ]),
        ),
      Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 16), children: contenido)),
      if (acciones.isNotEmpty)
        Container(
          decoration: BoxDecoration(color: p.superficie, border: Border(top: BorderSide(color: p.borde))),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: SafeArea(top: false, child: Column(mainAxisSize: MainAxisSize.min, children: acciones)),
        ),
    ]);
  }

  Widget _pastilla(String t, IconData i, Color c) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(i, size: 13, color: c),
          const SizedBox(width: 4),
          Text(t, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: c)),
        ]),
      );

  Widget _cabecera(BuildContext context, PaletaReservas p) {
    final r = reserva;
    final f = r.fechaHora;
    final fecha = f == null ? 'Sin fecha' : DateFormat("EEEE d 'de' MMMM · HH:mm", 'es').format(f);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 6, runSpacing: 6, children: [
        _pastilla(EstadoReserva.etiqueta(r.estado), EstadoReserva.icono(r.estado), EstadoReserva.color(r.estado)),
        _pastilla(CanalReserva.etiqueta(r.canal), CanalReserva.icono(r.canal), CanalReserva.color(r.canal)),
      ]),
      const SizedBox(height: 12),
      Text(r.nombre, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: p.texto)),
      const SizedBox(height: 4),
      Row(children: [
        Icon(Icons.event_rounded, size: 16, color: PaletaReservas.primario),
        const SizedBox(width: 6),
        Flexible(child: Text(fecha[0].toUpperCase() + fecha.substring(1),
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.texto))),
      ]),
      if (f != null)
        Padding(
          padding: const EdgeInsets.only(left: 22, top: 2),
          child: Text(_relativo(f), style: TextStyle(fontSize: 12, color: p.secundario)),
        ),
    ]);
  }

  Widget _contacto(BuildContext context, PaletaReservas p) {
    final tel = (reserva.telefono ?? '').replaceAll(RegExp(r'[^0-9+]'), '');
    Widget boton(IconData i, String t, Color c, Uri u) => Expanded(
          child: OutlinedButton.icon(
            onPressed: () => launchUrl(u, mode: LaunchMode.externalApplication),
            icon: Icon(i, size: 17, color: c),
            label: Text(t, style: TextStyle(color: p.texto, fontSize: 12.5)),
            style: OutlinedButton.styleFrom(side: BorderSide(color: p.borde),
                padding: const EdgeInsets.symmetric(vertical: 11),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
          ),
        );
    final wa = tel.startsWith('+') ? tel.substring(1) : (tel.length == 9 ? '34$tel' : tel);
    return Row(children: [
      if (tel.isNotEmpty) boton(Icons.call_rounded, 'Llamar', const Color(0xFF10B981), Uri.parse('tel:$tel')),
      if (tel.isNotEmpty) const SizedBox(width: 8),
      if (tel.isNotEmpty) boton(Icons.chat_rounded, 'WhatsApp', const Color(0xFF25D366), Uri.parse('https://wa.me/$wa')),
      if (tel.isNotEmpty && reserva.email != null) const SizedBox(width: 8),
      if (reserva.email != null) boton(Icons.mail_outline_rounded, 'Email', PaletaReservas.primario,
          Uri(scheme: 'mailto', path: reserva.email)),
    ]);
  }

  Widget _datos(PaletaReservas p) {
    final r = reserva;
    final filas = <(IconData, String, String)>[
      if ((r.personas ?? 0) > 0) (Icons.people_outline, 'Personas', '${r.personas}'),
      if ((r.servicio ?? '').isNotEmpty) (Icons.room_service_outlined, 'Servicio', r.servicio!),
      if ((r.profesional ?? '').isNotEmpty) (Icons.person_pin_outlined, 'Profesional', r.profesional!),
      if ((r.zona ?? '').isNotEmpty) (Icons.table_restaurant_outlined, 'Zona', r.zona![0].toUpperCase() + r.zona!.substring(1)),
      if (r.precio != null) (Icons.euro_outlined, 'Precio', '${r.precio!.toStringAsFixed(2)} €'),
      if ((r.telefono ?? '').isNotEmpty) (Icons.phone_outlined, 'Teléfono', r.telefono!),
      if ((r.email ?? '').isNotEmpty) (Icons.alternate_email, 'Email', r.email!),
    ];
    if (filas.isEmpty) return const SizedBox.shrink();
    return Container(
      decoration: BoxDecoration(color: p.franja, borderRadius: BorderRadius.circular(14)),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Column(children: [
        for (final f in filas)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(f.$1, size: 17, color: p.secundario),
              const SizedBox(width: 10),
              SizedBox(width: 92, child: Text(f.$2, style: TextStyle(fontSize: 13, color: p.secundario))),
              Expanded(child: SelectableText(f.$3,
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: p.texto))),
            ]),
          ),
      ]),
    );
  }

  Widget _aviso(PaletaReservas p, IconData i, Color c, String titulo, String texto) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: c.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: c.withValues(alpha: 0.25)),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(i, size: 18, color: c),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(titulo, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c)),
            const SizedBox(height: 3),
            Text(texto, style: TextStyle(fontSize: 13.5, color: p.texto)),
          ])),
        ]),
      );

  Widget _sistema(PaletaReservas p) {
    final d = reserva.datos;
    final creada = _fecha(d['fecha_creacion'] ?? d['created_at']);
    final mod = _fecha(d['fecha_modificacion']);
    final fmt = DateFormat('dd/MM/yyyy HH:mm');
    return Theme(
      data: ThemeData(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 4),
        title: Text('Información técnica', style: TextStyle(fontSize: 12.5, color: p.tenue)),
        iconColor: p.tenue,
        collapsedIconColor: p.tenue,
        childrenPadding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
        expandedAlignment: Alignment.centerLeft,
        children: [
          SelectableText(
            [
              'ID: ${reserva.ref.id}',
              if (creada != null) 'Creada: ${fmt.format(creada)}',
              if (mod != null) 'Modificada: ${fmt.format(mod)}',
              if (d['entrada_via'] == 'puerta_unica') 'Entrada: canal unificado' else 'Entrada: script antiguo',
            ].join('\n'),
            style: TextStyle(fontSize: 12, color: p.secundario, height: 1.6),
          ),
        ],
      ),
    );
  }

  // ── Acciones según el estado ─────────────────────────────────────────────
  List<Widget> _acciones(BuildContext context, PaletaReservas p) {
    final r = reserva;
    final pasada = r.fechaHora != null && r.fechaHora!.isBefore(DateTime.now());
    Future<void> estado(String e, String ok, {String? motivo}) async {
      try {
        await ReservasService().cambiarEstado(r.ref, e, motivo: motivo);
        if (context.mounted) FluxToast.exito(context, ok);
      } catch (err) {
        if (context.mounted) FluxToast.error(context, 'No se pudo cambiar: $err');
      }
    }
    Future<void> cancelar(String titulo) async {
      final m = await pedirMotivoRechazo(context, titulo: titulo);
      if (m != null) await estado(EstadoReserva.cancelada, 'Reserva cancelada · se avisa al cliente', motivo: m);
    }
    Widget fila(List<Widget> h) => Padding(padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [for (var i = 0; i < h.length; i++) ...[if (i > 0) const SizedBox(width: 8), Expanded(child: h[i])]]));
    final forma = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
    Widget lleno(String t, IconData i, Color c, VoidCallback f) => FilledButton.icon(onPressed: f,
        icon: Icon(i, size: 18), label: Text(t),
        style: FilledButton.styleFrom(backgroundColor: c, minimumSize: const Size(0, 46), shape: forma));
    Widget borde(String t, IconData i, Color c, VoidCallback f) => OutlinedButton.icon(onPressed: f,
        icon: Icon(i, size: 18, color: c), label: Text(t, style: TextStyle(color: c)),
        style: OutlinedButton.styleFrom(side: BorderSide(color: c.withValues(alpha: 0.5)),
            minimumSize: const Size(0, 46), shape: forma));
    final verde = EstadoReserva.color(EstadoReserva.confirmada);
    final rojo = EstadoReserva.color(EstadoReserva.cancelada);

    return [
      if (r.pendiente)
        fila([
          borde('Rechazar', Icons.close_rounded, rojo, () => cancelar('Rechazar reserva')),
          lleno('Aceptar', Icons.check_rounded, verde,
              () => estado(EstadoReserva.confirmada, 'Reserva confirmada · se avisa al cliente')),
        ]),
      if (r.estado == EstadoReserva.confirmada && pasada)
        fila([
          borde('No vino', Icons.person_off_outlined, EstadoReserva.color(EstadoReserva.noAsistio),
              () => estado(EstadoReserva.noAsistio, 'Marcada como no presentada')),
          lleno('Completada', Icons.task_alt_rounded, EstadoReserva.color(EstadoReserva.completada),
              () => estado(EstadoReserva.completada, 'Reserva completada')),
        ]),
      if (r.estado == EstadoReserva.confirmada && !pasada)
        fila([borde('Cancelar reserva', Icons.event_busy_outlined, rojo, () => cancelar('Cancelar reserva'))]),
      if (r.estado == EstadoReserva.confirmada && (r.email ?? '').isNotEmpty)
        TextButton.icon(
          onPressed: () async {
            try {
              await EmailService.enviarConfirmacionReservaManual(empresaId: empresaId, reservaId: r.ref.id);
              if (context.mounted) FluxToast.exito(context, 'Confirmación reenviada a ${r.email}');
            } catch (e) {
              if (context.mounted) FluxToast.error(context, 'No se pudo enviar: $e');
            }
          },
          icon: const Icon(Icons.forward_to_inbox_outlined, size: 18),
          label: const Text('Reenviar confirmación por email'),
        ),
    ];
  }
}
