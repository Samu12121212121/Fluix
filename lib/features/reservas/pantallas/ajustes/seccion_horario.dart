import 'package:flutter/material.dart';

import '../../widgets/paleta_reservas.dart';
import 'ajustes_modelo.dart';
import 'ajustes_ui.dart';

/// Horario semanal: una fila por día con interruptor y franjas (turno
/// partido), y «copiar» a otros días.
class SeccionHorario extends StatelessWidget {
  final AjustesReservas a;
  final VoidCallback onCambio;
  const SeccionHorario({super.key, required this.a, required this.onCambio});

  @override
  Widget build(BuildContext context) {
    return TarjetaAjustes(
      titulo: 'Horario de reservas',
      descripcion: 'Cuándo pueden reservar tus clientes por la web y Explorar. '
          'Añade una segunda franja si cierras a mediodía.',
      relleno: const EdgeInsets.fromLTRB(18, 16, 18, 8),
      hijos: [
        for (var d = 1; d <= 7; d++) ...[
          _FilaDia(dia: d, a: a, onCambio: onCambio),
          if (d < 7) Divider(height: 1, color: PaletaReservas.actual.borde),
        ],
      ],
    );
  }
}

class _FilaDia extends StatelessWidget {
  final int dia;
  final AjustesReservas a;
  final VoidCallback onCambio;
  const _FilaDia({required this.dia, required this.a, required this.onCambio});

  List<FranjaAjuste> get _franjas => a.horario[dia] ?? const [];
  bool get _abierto => _franjas.isNotEmpty;

  Future<void> _editar(BuildContext context, int i) async {
    final f = _franjas[i];
    final ini = await pedirHora(context, f.ini, 'Abre a las');
    if (ini == null || !context.mounted) return;
    final fin = await pedirHora(context, f.fin > ini ? f.fin : ini + 60, 'Cierra a las');
    if (fin == null) return;
    if (fin <= ini) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('La hora de cierre debe ser posterior a la de apertura')));
      }
      return;
    }
    f.ini = ini;
    f.fin = fin;
    _franjas.sort((x, y) => x.ini.compareTo(y.ini));
    onCambio();
  }

  void _anadir() {
    final ultima = _franjas.last;
    final ini = (ultima.fin + 60).clamp(0, 23 * 60);
    a.horario[dia]!.add(FranjaAjuste(ini, (ini + 180).clamp(ini + 30, 24 * 60)));
    onCambio();
  }

  void _copiar(Iterable<int> destino) {
    for (final d in destino) {
      if (d == dia) continue;
      a.horario[d] = _franjas.map((f) => f.copia()).toList();
    }
    onCambio();
  }

  @override
  Widget build(BuildContext context) {
    final p = PaletaReservas.actual;
    final ancho = MediaQuery.sizeOf(context).width;
    final nombre = SizedBox(
      width: 96,
      child: Text(AjustesReservas.nombresDia[dia],
          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700,
              color: _abierto ? p.texto : p.tenue)),
    );
    final franjas = _abierto
        ? Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            for (var i = 0; i < _franjas.length; i++)
              InputChip(
                label: Text(_franjas[i].texto),
                labelStyle: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: p.texto),
                backgroundColor: p.franja,
                side: BorderSide(color: p.borde),
                onPressed: () => _editar(context, i),
                onDeleted: _franjas.length > 1 ? () {
                  a.horario[dia]!.removeAt(i);
                  onCambio();
                } : null,
                deleteIconColor: p.tenue,
              ),
            if (_franjas.length < 3)
              TextButton.icon(
                onPressed: _anadir,
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text('Franja'),
                style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              ),
          ])
        : Text('Cerrado', style: TextStyle(fontSize: 13, color: p.tenue));

    final menu = PopupMenuButton<String>(
      tooltip: 'Copiar horario',
      icon: Icon(Icons.copy_all_rounded, size: 19, color: p.secundario),
      enabled: _abierto,
      onSelected: (v) => _copiar(v == 'lab' ? [1, 2, 3, 4, 5] : [1, 2, 3, 4, 5, 6, 7]),
      itemBuilder: (_) => const [
        PopupMenuItem(value: 'lab', child: Text('Copiar a lunes–viernes')),
        PopupMenuItem(value: 'todos', child: Text('Copiar a todos los días')),
      ],
    );
    final interruptor = Switch.adaptive(
      value: _abierto,
      activeTrackColor: PaletaReservas.primario,
      onChanged: (v) {
        if (v) {
          a.horario[dia] = [FranjaAjuste(9 * 60, 20 * 60)];
        } else {
          a.horario.remove(dia);
        }
        onCambio();
      },
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: ancho >= 620
          ? Row(children: [
              interruptor,
              const SizedBox(width: 8),
              nombre,
              Expanded(child: franjas),
              menu,
            ])
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [interruptor, const SizedBox(width: 8), Expanded(child: nombre), menu]),
              if (_abierto) Padding(padding: const EdgeInsets.only(left: 4, top: 4), child: franjas),
            ]),
    );
  }
}
