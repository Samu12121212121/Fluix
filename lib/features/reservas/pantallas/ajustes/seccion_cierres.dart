import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../widgets/paleta_reservas.dart';
import 'ajustes_modelo.dart';
import 'ajustes_ui.dart';

/// Días cerrados y vacaciones (fechas sueltas o intervalos) y festivos.
class SeccionCierres extends StatelessWidget {
  final AjustesReservas a;
  final VoidCallback onCambio;
  const SeccionCierres({super.key, required this.a, required this.onCambio});

  static String _ymd(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

  /// Festivos nacionales de España (incluye Viernes Santo).
  static List<(String, String)> festivosNacionales(int y) {
    // Domingo de Pascua (algoritmo anónimo gregoriano)
    final a = y % 19, b = y ~/ 100, c = y % 100, d = b ~/ 4, e = b % 4;
    final f = (b + 8) ~/ 25, g = (b - f + 1) ~/ 3, h = (19 * a + b - d - g + 15) % 30;
    final i = c ~/ 4, k = c % 4, l = (32 + 2 * e + 2 * i - h - k) % 7;
    final m = (a + 11 * h + 22 * l) ~/ 451;
    final mes = (h + l - 7 * m + 114) ~/ 31, dia = ((h + l - 7 * m + 114) % 31) + 1;
    final viernesSanto = DateTime(y, mes, dia).subtract(const Duration(days: 2));
    return [
      ('$y-01-01', 'Año Nuevo'), ('$y-01-06', 'Reyes'),
      (_ymd(viernesSanto), 'Viernes Santo'), ('$y-05-01', 'Día del Trabajo'),
      ('$y-08-15', 'Asunción'), ('$y-10-12', 'Fiesta Nacional'),
      ('$y-11-01', 'Todos los Santos'), ('$y-12-06', 'Constitución'),
      ('$y-12-08', 'Inmaculada'), ('$y-12-25', 'Navidad'),
    ];
  }

  Future<void> _anadir(BuildContext context) async {
    final hoy = DateTime.now();
    final rango = await showDateRangePicker(
      context: context,
      firstDate: DateTime(hoy.year, hoy.month, hoy.day),
      lastDate: DateTime(hoy.year + 2, 12, 31),
      helpText: 'Elige el día o los días que cierras',
      saveText: 'Siguiente',
    );
    if (rango == null || !context.mounted) return;
    final ctrl = TextEditingController();
    final motivo = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Motivo (opcional)'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLength: 60,
          decoration: const InputDecoration(hintText: 'Vacaciones, festivo local, reformas…'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('Añadir')),
        ],
      ),
    );
    if (motivo == null) return;
    a.cierres.add(CierreAjuste(_ymd(rango.start), _ymd(rango.end), motivo));
    a.cierres.sort((x, y) => x.ini.compareTo(y.ini));
    onCambio();
  }

  void _festivos(BuildContext context) {
    final y = DateTime.now().year;
    final hoy = _ymd(DateTime.now());
    var n = 0;
    for (final anio in [y, y + 1]) {
      for (final f in festivosNacionales(anio)) {
        if (f.$1.compareTo(hoy) < 0 || a.cierres.any((c) => c.ini == f.$1 && c.fin == f.$1)) continue;
        a.cierres.add(CierreAjuste(f.$1, f.$1, f.$2));
        n++;
      }
    }
    a.cierres.sort((x, y) => x.ini.compareTo(y.ini));
    onCambio();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(n == 0 ? 'Los festivos nacionales ya estaban añadidos' : '$n festivos añadidos')));
  }

  String _texto(CierreAjuste c) {
    final f = DateFormat("EEE d MMM yyyy", 'es');
    final i = f.format(DateTime.parse(c.ini));
    if (c.ini == c.fin) return i;
    final dias = DateTime.parse(c.fin).difference(DateTime.parse(c.ini)).inDays + 1;
    return '$i → ${f.format(DateTime.parse(c.fin))} · $dias días';
  }

  @override
  Widget build(BuildContext context) {
    final p = PaletaReservas.actual;
    final hoy = _ymd(DateTime.now());
    final proximos = a.cierres.where((c) => c.fin.compareTo(hoy) >= 0).toList();
    final pasados = a.cierres.length - proximos.length;

    return TarjetaAjustes(
      titulo: 'Cierres y vacaciones',
      descripcion: 'Días en los que no se puede reservar aunque sea un día de apertura.',
      accion: FilledButton.icon(
        onPressed: () => _anadir(context),
        icon: const Icon(Icons.add_rounded, size: 18),
        label: const Text('Añadir'),
        style: FilledButton.styleFrom(backgroundColor: PaletaReservas.primario),
      ),
      hijos: [
        OutlinedButton.icon(
          onPressed: () => _festivos(context),
          icon: const Icon(Icons.celebration_outlined, size: 18),
          label: const Text('Añadir festivos nacionales (este año y el próximo)'),
        ),
        const SizedBox(height: 12),
        if (proximos.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 18),
            child: Center(child: Text('No tienes cierres programados',
                style: TextStyle(color: p.tenue, fontSize: 13))),
          ),
        for (final c in proximos)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
            decoration: BoxDecoration(color: p.franja, borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              Icon(c.ini == c.fin ? Icons.event_busy_outlined : Icons.beach_access_outlined,
                  size: 20, color: const Color(0xFFEF4444)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_texto(c), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.texto)),
                  if (c.motivo.isNotEmpty)
                    Text(c.motivo, style: TextStyle(fontSize: 12, color: p.secundario)),
                ]),
              ),
              IconButton(
                tooltip: 'Quitar',
                icon: Icon(Icons.close_rounded, size: 18, color: p.tenue),
                onPressed: () {
                  a.cierres.remove(c);
                  onCambio();
                },
              ),
            ]),
          ),
        if (pasados > 0)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () {
                a.cierres.removeWhere((c) => c.fin.compareTo(hoy) < 0);
                onCambio();
              },
              child: Text('Borrar $pasados cierre${pasados == 1 ? '' : 's'} ya pasado${pasados == 1 ? '' : 's'}'),
            ),
          ),
        if (a.recurrentes.isNotEmpty)
          AvisoAjustes(
            icono: Icons.info_outline,
            color: const Color(0xFFF59E0B),
            texto: 'También cierras siempre: ${a.recurrentes.map((d) => AjustesReservas.nombresDia[d]).join(', ')}. '
                'Es mejor desactivar esos días en el horario.',
            accion: TextButton(
              onPressed: () {
                for (final d in a.recurrentes) {
                  a.horario.remove(d);
                }
                a.recurrentes = [];
                onCambio();
              },
              child: const Text('Pasar al horario'),
            ),
          ),
      ],
    );
  }
}
