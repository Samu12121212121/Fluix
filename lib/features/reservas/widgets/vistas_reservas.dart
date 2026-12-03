import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../modelo/reserva_vista.dart';
import 'paleta_reservas.dart';
import 'tarjeta_reserva.dart';

DateTime _dia(DateTime d) => DateTime(d.year, d.month, d.day);

String _cap(String s) => s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

List<ReservaVista> _delDia(List<ReservaVista> todas, DateTime dia) =>
    todas.where((r) => r.fechaHora != null && _dia(r.fechaHora!) == dia).toList();

class ChipContador extends StatelessWidget {
  final String texto;
  final Color color;
  final Color? colorTexto;
  const ChipContador(this.texto, this.color, {super.key, this.colorTexto});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: colorTexto != null ? color : color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(texto,
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: colorTexto ?? color)),
      );
}

class VacioReservas extends StatelessWidget {
  final IconData icono;
  final String mensaje;
  const VacioReservas({super.key, required this.icono, required this.mensaje});

  @override
  Widget build(BuildContext context) => Center(
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icono, size: 64, color: Colors.grey[300]),
          const SizedBox(height: 12),
          Text(mensaje, style: TextStyle(color: Colors.grey[500], fontSize: 15), textAlign: TextAlign.center),
        ]),
      );
}

// ── HOY: tira de días + lista ────────────────────────────────────────────────

class VistaHoy extends StatefulWidget {
  final List<ReservaVista> todas;
  final String empresaId;
  const VistaHoy({super.key, required this.todas, required this.empresaId});

  @override
  State<VistaHoy> createState() => _VistaHoyState();
}

class _VistaHoyState extends State<VistaHoy> {
  static const int _centro = 15;
  late DateTime _sel;
  late PageController _pc;

  @override
  void initState() {
    super.initState();
    _sel = _dia(DateTime.now());
    _pc = PageController(initialPage: _centro, viewportFraction: 0.135);
  }

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  List<DateTime> get _dias {
    final hoy = _dia(DateTime.now());
    return List.generate(31, (i) => hoy.add(Duration(days: i - _centro)));
  }

  @override
  Widget build(BuildContext context) {
    const color = PaletaReservas.primario;
    final p = PaletaReservas.actual;
    final hoy = _dia(DateTime.now());
    final reservas = _delDia(widget.todas, _sel);
    final conf = reservas.where((r) => r.estado == EstadoReserva.confirmada).length;
    final pend = reservas.where((r) => r.pendiente).length;

    return Column(children: [
      Container(
        color: p.superficie,
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(children: [
              Text(_cap(DateFormat('MMMM yyyy', 'es').format(_sel)),
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: color)),
              const Spacer(),
              TextButton.icon(
                onPressed: () {
                  setState(() => _sel = hoy);
                  _pc.animateToPage(_centro, duration: const Duration(milliseconds: 300), curve: Curves.easeInOut);
                },
                icon: const Icon(Icons.today, size: 14),
                label: const Text('Hoy', style: TextStyle(fontSize: 12)),
              ),
            ]),
          ),
          SizedBox(
            height: 70,
            child: PageView.builder(
              controller: _pc,
              itemCount: _dias.length,
              onPageChanged: (i) => setState(() => _sel = _dias[i]),
              itemBuilder: (_, i) {
                final dia = _dias[i];
                final esSel = dia == _sel;
                final esHoy = dia == hoy;
                final rd = _delDia(widget.todas, dia);
                final tieneConf = rd.any((r) => r.estado == EstadoReserva.confirmada);
                final tienePend = rd.any((r) => r.pendiente);
                return GestureDetector(
                  onTap: () => setState(() => _sel = dia),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      color: esSel ? color : esHoy ? color.withValues(alpha: 0.08) : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                      border: esHoy && !esSel ? Border.all(color: color.withValues(alpha: 0.4), width: 1.5) : null,
                    ),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text(DateFormat('EEE', 'es').format(dia)[0].toUpperCase(),
                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold,
                              color: esSel ? Colors.white70 : Colors.grey[500])),
                      const SizedBox(height: 3),
                      Text('${dia.day}', style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold,
                          color: esSel ? Colors.white : p.texto)),
                      const SizedBox(height: 3),
                      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        if (tieneConf) _punto(esSel ? Colors.white : EstadoReserva.color(EstadoReserva.confirmada)),
                        if (tienePend) _punto(esSel ? Colors.white70 : EstadoReserva.color(EstadoReserva.pendiente)),
                      ]),
                    ]),
                  ),
                );
              },
            ),
          ),
        ]),
      ),
      Container(
        color: p.franja,
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: Row(children: [
          Expanded(child: Text(_cap(DateFormat('EEEE, d MMMM', 'es').format(_sel)),
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: p.texto))),
          if (conf > 0) ChipContador('$conf conf.', EstadoReserva.color(EstadoReserva.confirmada)),
          const SizedBox(width: 6),
          if (pend > 0) ChipContador('$pend pend.', EstadoReserva.color(EstadoReserva.pendiente)),
        ]),
      ),
      Expanded(
        child: reservas.isEmpty
            ? VacioReservas(icono: Icons.event_available,
                mensaje: 'Sin reservas el ${DateFormat('d MMMM', 'es').format(_sel)}')
            : ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                itemCount: reservas.length,
                itemBuilder: (_, i) => TarjetaReserva(reserva: reservas[i], empresaId: widget.empresaId),
              ),
      ),
    ]);
  }

  Widget _punto(Color c) => Container(
        width: 5, height: 5, margin: const EdgeInsets.symmetric(horizontal: 1),
        decoration: BoxDecoration(color: c, shape: BoxShape.circle),
      );
}

// ── SEMANA ───────────────────────────────────────────────────────────────────

class VistaSemana extends StatefulWidget {
  final List<ReservaVista> todas;
  final String empresaId;
  const VistaSemana({super.key, required this.todas, required this.empresaId});

  @override
  State<VistaSemana> createState() => _VistaSemanaState();
}

class _VistaSemanaState extends State<VistaSemana> {
  late DateTime _lunes;

  @override
  void initState() {
    super.initState();
    _irAHoy();
  }

  void _irAHoy() {
    final h = _dia(DateTime.now());
    _lunes = h.subtract(Duration(days: h.weekday - 1));
  }

  @override
  Widget build(BuildContext context) {
    const color = PaletaReservas.primario;
    final p = PaletaReservas.actual;
    final hoy = _dia(DateTime.now());
    final semana = List.generate(7, (i) => _lunes.add(Duration(days: i)));

    return Column(children: [
      Container(
        color: p.superficie,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: Row(children: [
          IconButton(icon: const Icon(Icons.chevron_left), color: color,
              onPressed: () => setState(() => _lunes = _lunes.subtract(const Duration(days: 7)))),
          Expanded(child: Center(child: Text(
              '${DateFormat('d MMM', 'es').format(semana.first)} – ${DateFormat('d MMM yyyy', 'es').format(semana.last)}',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: p.texto)))),
          IconButton(icon: const Icon(Icons.chevron_right), color: color,
              onPressed: () => setState(() => _lunes = _lunes.add(const Duration(days: 7)))),
          TextButton(onPressed: () => setState(_irAHoy), child: const Text('Hoy', style: TextStyle(fontSize: 12))),
        ]),
      ),
      Expanded(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
          children: semana.map((dia) {
            final esHoy = dia == hoy;
            final reservas = _delDia(widget.todas, dia);
            final conf = reservas.where((r) => r.estado == EstadoReserva.confirmada).length;
            final pend = reservas.where((r) => r.pendiente).length;
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: esHoy ? color : p.superficie,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 4, offset: const Offset(0, 2))],
                ),
                child: Row(children: [
                  Text(_cap(DateFormat('EEEE d', 'es').format(dia)),
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14,
                          color: esHoy ? Colors.white : p.texto)),
                  const Spacer(),
                  if (conf > 0) ChipContador('$conf conf.', esHoy ? Colors.white : EstadoReserva.color(EstadoReserva.confirmada),
                      colorTexto: esHoy ? color : null),
                  const SizedBox(width: 4),
                  if (pend > 0) ChipContador('$pend pend.', esHoy ? Colors.white70 : EstadoReserva.color(EstadoReserva.pendiente),
                      colorTexto: esHoy ? color : null),
                  if (reservas.isEmpty)
                    Text('Libre', style: TextStyle(fontSize: 12, color: esHoy ? Colors.white60 : Colors.grey[400])),
                ]),
              ),
              ...reservas.map((r) => TarjetaReserva(reserva: r, empresaId: widget.empresaId, compact: true)),
              const SizedBox(height: 12),
            ]);
          }).toList(),
        ),
      ),
    ]);
  }
}

// ── ESTADOS ──────────────────────────────────────────────────────────────────

class VistaEstados extends StatefulWidget {
  final List<ReservaVista> todas;
  final String empresaId;
  /// Pestaña inicial (0 = pendientes).
  final int inicial;
  const VistaEstados({super.key, required this.todas, required this.empresaId, this.inicial = 0});

  @override
  State<VistaEstados> createState() => _VistaEstadosState();
}

class _VistaEstadosState extends State<VistaEstados> with SingleTickerProviderStateMixin {
  static const _grupos = [
    (EstadoReserva.pendiente, 'Por confirmar', 'No hay reservas por confirmar 🎉'),
    (EstadoReserva.confirmada, 'Confirmadas', 'No hay reservas confirmadas'),
    (EstadoReserva.completada, 'Completadas', 'Aún no hay reservas completadas'),
    (EstadoReserva.cancelada, 'Canceladas', 'No hay cancelaciones'),
  ];
  late TabController _tc;

  @override
  void initState() {
    super.initState();
    _tc = TabController(length: _grupos.length, vsync: this, initialIndex: widget.inicial);
  }

  @override
  void dispose() {
    _tc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = PaletaReservas.actual;
    final porEstado = {
      for (final g in _grupos) g.$1: widget.todas.where((r) => r.estado == g.$1).toList(),
    };
    return Column(children: [
      Container(
        color: p.superficie,
        child: TabBar(
          controller: _tc,
          isScrollable: true,
          labelColor: PaletaReservas.primario,
          unselectedLabelColor: p.secundario,
          indicatorColor: PaletaReservas.primario,
          dividerColor: p.borde,
          tabAlignment: TabAlignment.start,
          labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          unselectedLabelStyle: const TextStyle(fontSize: 12),
          tabs: [
            for (final g in _grupos)
              Tab(child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(g.$2),
                const SizedBox(width: 6),
                ChipContador('${porEstado[g.$1]!.length}', EstadoReserva.color(g.$1)),
              ])),
          ],
        ),
      ),
      Expanded(
        child: TabBarView(controller: _tc, children: [
          for (final g in _grupos)
            porEstado[g.$1]!.isEmpty
                ? VacioReservas(icono: Icons.check_circle_outline, mensaje: g.$3)
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                    itemCount: porEstado[g.$1]!.length,
                    itemBuilder: (_, i) =>
                        TarjetaReserva(reserva: porEstado[g.$1]![i], empresaId: widget.empresaId),
                  ),
        ]),
      ),
    ]);
  }
}
