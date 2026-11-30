import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/widgets/flux_toast.dart';
import '../../reservas/modelo/reserva_vista.dart';
import '../../reservas/servicios/reservas_service.dart';

const _kBg = Color(0xFFF4F6FB);
const _kBorde = Color(0xFFDDE3ED);
const _kAccent = Color(0xFF00BFA5);
const _kTexto = Color(0xFF1E293B);
const _kMuted = Color(0xFF64748B);

/// «Mis reservas» del cliente en la app Explorar: próximas e historial, con
/// el estado que le da el negocio (pendiente → confirmada / rechazada) y la
/// opción de cancelar. Las de webs se ven aquí si se hicieron con su cuenta.
class MisReservasScreen extends StatefulWidget {
  /// Reserva a resaltar (p. ej. al abrir desde una notificación).
  final String? reservaId;
  const MisReservasScreen({super.key, this.reservaId});

  @override
  State<MisReservasScreen> createState() => _MisReservasScreenState();
}

class _MisReservasScreenState extends State<MisReservasScreen> {
  @override
  void initState() {
    super.initState();
    // Trae las reservas web hechas sin cuenta con el mismo email verificado
    ReservasService().vincularMisReservas();
  }

  @override
  Widget build(BuildContext context) {
    final reservaId = widget.reservaId;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: _kBg,
        appBar: AppBar(
          title: const Text('Mis reservas', style: TextStyle(fontWeight: FontWeight.w700)),
          backgroundColor: Colors.white,
          foregroundColor: _kTexto,
          elevation: 0,
          bottom: const TabBar(
            labelColor: _kAccent,
            indicatorColor: _kAccent,
            unselectedLabelColor: _kMuted,
            tabs: [Tab(text: 'Próximas'), Tab(text: 'Historial')],
          ),
        ),
        body: uid == null
            ? const _Vacio('Inicia sesión para ver tus reservas')
            : StreamBuilder<List<ReservaVista>>(
                stream: ReservasService().streamCliente(uid),
                builder: (context, snap) {
                  if (snap.hasError) return _Vacio('No se pudieron cargar tus reservas\n${snap.error}');
                  if (!snap.hasData) return const Center(child: CircularProgressIndicator(color: _kAccent));
                  final ahora = DateTime.now();
                  bool esProxima(ReservaVista r) =>
                      r.activa && (r.fechaHora == null || r.fechaHora!.isAfter(ahora));
                  final proximas = snap.data!.where(esProxima).toList()
                    ..sort((a, b) => (a.fechaHora ?? ahora).compareTo(b.fechaHora ?? ahora));
                  final historial = snap.data!.where((r) => !esProxima(r)).toList();
                  return TabBarView(children: [
                    _Lista(proximas, vacio: 'No tienes reservas próximas', resaltar: reservaId),
                    _Lista(historial, vacio: 'Aún no hay reservas pasadas', resaltar: reservaId),
                  ]);
                },
              ),
      ),
    );
  }
}

class _Lista extends StatelessWidget {
  final List<ReservaVista> reservas;
  final String vacio;
  final String? resaltar;
  const _Lista(this.reservas, {required this.vacio, this.resaltar});

  @override
  Widget build(BuildContext context) {
    if (reservas.isEmpty) return _Vacio(vacio);
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      itemCount: reservas.length,
      itemBuilder: (_, i) => _TarjetaCliente(reservas[i], resaltada: reservas[i].id == resaltar),
    );
  }
}

class _TarjetaCliente extends StatelessWidget {
  final ReservaVista r;
  final bool resaltada;
  const _TarjetaCliente(this.r, {this.resaltada = false});

  String get _textoEstado {
    if (r.estado == EstadoReserva.cancelada) {
      return r.canceladaPor == 'cliente' ? 'Cancelada por ti' : 'Cancelada por el negocio';
    }
    if (r.estado == EstadoReserva.pendiente) return 'Esperando confirmación';
    return EstadoReserva.etiqueta(r.estado);
  }

  @override
  Widget build(BuildContext context) {
    final color = EstadoReserva.color(r.estado);
    final fecha = r.fechaHora;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: resaltada ? _kAccent : _kBorde, width: resaltada ? 2 : 1),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Text(r.negocioNombre ?? 'Reserva',
                  style: const TextStyle(color: _kTexto, fontSize: 16, fontWeight: FontWeight.w700)),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(EstadoReserva.icono(r.estado), size: 14, color: color),
                const SizedBox(width: 4),
                Text(_textoEstado, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700)),
              ]),
            ),
          ]),
          const SizedBox(height: 10),
          if (fecha != null)
            _fila(Icons.event, _cap(DateFormat("EEEE d 'de' MMMM · HH:mm", 'es').format(fecha))),
          if (r.servicio != null) _fila(Icons.spa_outlined, r.servicio!),
          if (r.profesional != null) _fila(Icons.person_outline, r.profesional!),
          if (r.personas != null && r.personas! > 0)
            _fila(Icons.people_outline, '${r.personas} ${r.personas == 1 ? 'persona' : 'personas'}'),
          if (r.estado == EstadoReserva.confirmada && r.mensajeNegocio != null)
            _nota(Icons.chat_bubble_outline, r.mensajeNegocio!, EstadoReserva.color(EstadoReserva.confirmada)),
          if (r.estado == EstadoReserva.cancelada && r.motivoCancelacion != null && r.canceladaPor != 'cliente')
            _nota(Icons.info_outline, 'Motivo: ${r.motivoCancelacion}', color),
          if (r.pendiente)
            _nota(Icons.hourglass_top, 'Te avisaremos en cuanto el negocio la confirme.', color),
          if (r.cancelablePorCliente) ...[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                onPressed: () => _cancelar(context),
                icon: const Icon(Icons.event_busy, size: 16),
                label: const Text('Cancelar reserva'),
                style: OutlinedButton.styleFrom(foregroundColor: EstadoReserva.color(EstadoReserva.cancelada)),
              ),
            ),
          ],
        ]),
      ),
    );
  }

  static String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  Widget _fila(IconData i, String t) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(children: [
          Icon(i, size: 15, color: _kMuted),
          const SizedBox(width: 8),
          Expanded(child: Text(t, style: const TextStyle(color: _kTexto, fontSize: 13))),
        ]),
      );

  Widget _nota(IconData i, String t, Color c) => Container(
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: c.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(10)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(i, size: 15, color: c),
          const SizedBox(width: 8),
          Expanded(child: Text(t, style: TextStyle(color: c, fontSize: 12, height: 1.3))),
        ]),
      );

  Future<void> _cancelar(BuildContext context) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancelar reserva'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Avisaremos a ${r.negocioNombre ?? 'el negocio'} de que no podrás ir.'),
          const SizedBox(height: 12),
          TextField(
            controller: ctrl,
            maxLength: 300,
            maxLines: 2,
            decoration: const InputDecoration(labelText: 'Motivo (opcional)'),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Volver')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: EstadoReserva.color(EstadoReserva.cancelada)),
            child: const Text('Cancelar reserva'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ReservasService().cancelarComoCliente(r.ref, motivo: ctrl.text);
      if (context.mounted) FluxToast.info(context, 'Reserva cancelada. Hemos avisado al negocio.');
    } catch (e) {
      if (context.mounted) FluxToast.error(context, 'No se pudo cancelar: $e');
    }
  }
}

class _Vacio extends StatelessWidget {
  final String texto;
  const _Vacio(this.texto);

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.event_note, size: 56, color: Colors.grey[300]),
            const SizedBox(height: 12),
            Text(texto, textAlign: TextAlign.center, style: const TextStyle(color: _kMuted, fontSize: 14)),
          ]),
        ),
      );
}
