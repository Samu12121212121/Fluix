import 'package:flutter/material.dart';

import '../modelo/reserva_vista.dart';
import 'paleta_reservas.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Piezas de cabecera y filtros del módulo Reservas:
//  · ResumenReservas  → tarjetas de cifras (escritorio) o tira compacta (móvil)
//  · PanelLateralReservas → menú lateral de filtros y acciones (escritorio)
//  · FiltrosReservasChips → los mismos filtros como chips (móvil/tablet)
// ─────────────────────────────────────────────────────────────────────────────

DateTime _dia(DateTime d) => DateTime(d.year, d.month, d.day);

class CifrasReservas {
  final int hoy, porConfirmar, semana, personasHoy;
  const CifrasReservas(this.hoy, this.porConfirmar, this.semana, this.personasHoy);

  factory CifrasReservas.de(List<ReservaVista> todas) {
    final hoy = _dia(DateTime.now());
    final lunes = hoy.subtract(Duration(days: hoy.weekday - 1));
    final finSemana = lunes.add(const Duration(days: 7));
    final activas = todas.where((r) => r.estado != EstadoReserva.cancelada && r.fechaHora != null);
    final deHoy = activas.where((r) => _dia(r.fechaHora!) == hoy).toList();
    return CifrasReservas(
      deHoy.length,
      todas.where((r) => r.pendiente).length,
      activas.where((r) => !r.fechaHora!.isBefore(lunes) && r.fechaHora!.isBefore(finSemana)).length,
      deHoy.fold(0, (s, r) => s + (r.personas ?? 0)),
    );
  }
}

class ResumenReservas extends StatelessWidget {
  final CifrasReservas cifras;
  final bool compacto;
  final VoidCallback? onPorConfirmar;
  const ResumenReservas({super.key, required this.cifras, this.compacto = false, this.onPorConfirmar});

  @override
  Widget build(BuildContext context) {
    final p = PaletaReservas.actual;
    final items = [
      (Icons.today_rounded, 'Hoy', '${cifras.hoy}', PaletaReservas.primario, null),
      (Icons.hourglass_top_rounded, 'Por confirmar', '${cifras.porConfirmar}',
          EstadoReserva.color(EstadoReserva.pendiente), onPorConfirmar),
      (Icons.date_range_rounded, 'Esta semana', '${cifras.semana}', const Color(0xFF0EA5E9), null),
      (Icons.groups_rounded, 'Personas hoy', '${cifras.personasHoy}', const Color(0xFF10B981), null),
    ];

    if (compacto) {
      return Container(
        color: p.superficie,
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Row(children: [
          for (final it in items)
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: it.$5,
                child: Column(children: [
                  Text(it.$3, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: it.$4)),
                  const SizedBox(height: 2),
                  Text(it.$2, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10.5, color: p.secundario)),
                ]),
              ),
            ),
        ]),
      );
    }

    return Row(children: [
      for (var i = 0; i < items.length; i++) ...[
        if (i > 0) const SizedBox(width: 12),
        Expanded(
          child: Material(
            color: p.superficie,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: items[i].$5,
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: p.borde),
                ),
                // Con el panel de detalle abierto cada tarjeta se estrecha:
                // el icono pasa arriba y la cifra nunca se parte en dos líneas.
                child: LayoutBuilder(builder: (_, c) {
                  final estrecha = c.maxWidth < 130;
                  final icono = Container(
                    width: estrecha ? 30 : 38, height: estrecha ? 30 : 38,
                    decoration: BoxDecoration(
                      color: items[i].$4.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(items[i].$1, color: items[i].$4, size: estrecha ? 16 : 20),
                  );
                  final cifras = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(items[i].$3, maxLines: 1, softWrap: false,
                          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: p.texto)),
                    ),
                    Text(items[i].$2, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: p.secundario)),
                  ]);
                  if (estrecha) {
                    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      icono,
                      const SizedBox(height: 8),
                      cifras,
                    ]);
                  }
                  return Row(children: [
                    icono,
                    const SizedBox(width: 12),
                    Expanded(child: cifras),
                  ]);
                }),
              ),
            ),
          ),
        ),
      ],
    ]);
  }
}

/// Filtro activo del módulo: canal y/o profesional (null = todos).
class FiltroReservas {
  final String? canal;
  final String? profesional;
  const FiltroReservas({this.canal, this.profesional});

  bool get vacio => canal == null && profesional == null;
  FiltroReservas conCanal(String? c) => FiltroReservas(canal: c, profesional: profesional);
  FiltroReservas conProfesional(String? p) => FiltroReservas(canal: canal, profesional: p);

  bool admite(ReservaVista r) =>
      (canal == null || r.canal == canal) && (profesional == null || r.profesional == profesional);
}

Map<String, int> _porCanal(List<ReservaVista> todas) {
  final m = <String, int>{};
  for (final r in todas) {
    m[r.canal] = (m[r.canal] ?? 0) + 1;
  }
  return m;
}

List<String> _profesionales(List<ReservaVista> todas) =>
    todas.map((r) => r.profesional).whereType<String>().toSet().toList()..sort();

class PanelLateralReservas extends StatelessWidget {
  final List<ReservaVista> todas;
  final FiltroReservas filtro;
  final ValueChanged<FiltroReservas> onFiltro;
  final VoidCallback onNueva;
  final VoidCallback onConfigurar;
  final VoidCallback onBorrarPasadas;
  /// La configuración está abierta en el centro (se marca su fila).
  final bool configActiva;
  /// Solo propietario de la plataforma: datos de prueba.
  final VoidCallback? onPrueba;

  const PanelLateralReservas({
    super.key,
    required this.todas,
    required this.filtro,
    required this.onFiltro,
    required this.onNueva,
    required this.onConfigurar,
    required this.onBorrarPasadas,
    this.configActiva = false,
    this.onPrueba,
  });

  @override
  Widget build(BuildContext context) {
    final p = PaletaReservas.actual;
    final porCanal = _porCanal(todas);
    final profesionales = _profesionales(todas);

    return Container(
      width: 248,
      decoration: BoxDecoration(color: p.superficie, border: Border(right: BorderSide(color: p.borde))),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 16, 14, 24),
        children: [
          SizedBox(
            height: 44,
            child: FilledButton.icon(
              onPressed: onNueva,
              icon: const Icon(Icons.add_rounded, size: 20),
              label: const Text('Nueva reserva', style: TextStyle(fontWeight: FontWeight.w700)),
              style: FilledButton.styleFrom(
                backgroundColor: PaletaReservas.primario,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
          _titulo('CANALES', p),
          _fila(p, Icons.all_inbox_rounded, 'Todas', todas.length, PaletaReservas.primario,
              filtro.canal == null && !configActiva, () => onFiltro(filtro.conCanal(null))),
          for (final c in CanalReserva.todos)
            if ((porCanal[c] ?? 0) > 0 || filtro.canal == c)
              _fila(p, CanalReserva.icono(c), CanalReserva.etiqueta(c), porCanal[c] ?? 0,
                  CanalReserva.color(c), filtro.canal == c,
                  () => onFiltro(filtro.conCanal(filtro.canal == c ? null : c))),
          if (profesionales.isNotEmpty) ...[
            _titulo('PROFESIONAL', p),
            _fila(p, Icons.groups_rounded, 'Todos', null, p.secundario, filtro.profesional == null,
                () => onFiltro(filtro.conProfesional(null))),
            for (final pr in profesionales)
              _fila(p, Icons.person_rounded, pr, todas.where((r) => r.profesional == pr).length,
                  p.secundario, filtro.profesional == pr,
                  () => onFiltro(filtro.conProfesional(filtro.profesional == pr ? null : pr))),
          ],
          _titulo('AJUSTES', p),
          _fila(p, Icons.tune_rounded, 'Configuración', null, p.secundario, configActiva, onConfigurar),
          _fila(p, Icons.delete_sweep_outlined, 'Borrar pasadas', null, p.secundario, false, onBorrarPasadas),
          if (onPrueba != null)
            _fila(p, Icons.science_outlined, 'Datos de prueba', null, p.secundario, false, onPrueba!),
        ],
      ),
    );
  }

  Widget _titulo(String t, PaletaReservas p) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 22, 8, 6),
        child: Text(t, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700,
            letterSpacing: 0.6, color: p.tenue)),
      );

  Widget _fila(PaletaReservas p, IconData icono, String texto, int? n, Color color, bool sel, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: sel ? PaletaReservas.primario.withValues(alpha: 0.12) : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            child: Row(children: [
              Icon(icono, size: 18, color: sel ? PaletaReservas.primario : color),
              const SizedBox(width: 10),
              Expanded(
                child: Text(texto, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13.5,
                        fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
                        color: sel ? PaletaReservas.primario : p.texto)),
              ),
              if (n != null)
                Text('$n', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600,
                    color: sel ? PaletaReservas.primario : p.tenue)),
            ]),
          ),
        ),
      ),
    );
  }
}

class FiltrosReservasChips extends StatelessWidget {
  final List<ReservaVista> todas;
  final FiltroReservas filtro;
  final ValueChanged<FiltroReservas> onFiltro;
  const FiltrosReservasChips({super.key, required this.todas, required this.filtro, required this.onFiltro});

  @override
  Widget build(BuildContext context) {
    final p = PaletaReservas.actual;
    final porCanal = _porCanal(todas);
    final profesionales = _profesionales(todas);

    Widget chip(Widget? avatar, String texto, bool sel, VoidCallback onTap) => Padding(
          padding: const EdgeInsets.only(right: 8),
          child: FilterChip(
            avatar: avatar,
            label: Text(texto, style: TextStyle(fontSize: 12, color: sel ? PaletaReservas.primario : p.texto)),
            selected: sel,
            showCheckmark: false,
            backgroundColor: p.superficie,
            selectedColor: PaletaReservas.primario.withValues(alpha: 0.14),
            side: BorderSide(color: sel ? PaletaReservas.primario : p.borde),
            onSelected: (_) => onTap(),
          ),
        );

    return Container(
      height: 52,
      color: p.superficie,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        children: [
          chip(null, 'Todas · ${todas.length}', filtro.vacio, () => onFiltro(const FiltroReservas())),
          for (final c in CanalReserva.todos)
            if ((porCanal[c] ?? 0) > 0 || filtro.canal == c)
              chip(Icon(CanalReserva.icono(c), size: 14, color: CanalReserva.color(c)),
                  '${CanalReserva.etiqueta(c)} · ${porCanal[c] ?? 0}', filtro.canal == c,
                  () => onFiltro(filtro.conCanal(filtro.canal == c ? null : c))),
          for (final pr in profesionales)
            chip(Icon(Icons.person, size: 14, color: p.secundario), pr, filtro.profesional == pr,
                () => onFiltro(filtro.conProfesional(filtro.profesional == pr ? null : pr))),
        ],
      ),
    );
  }
}
