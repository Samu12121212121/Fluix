import 'package:flutter/material.dart';

import '../../widgets/paleta_reservas.dart';

/// Piezas visuales comunes de la configuración de reservas.

class TarjetaAjustes extends StatelessWidget {
  final String titulo;
  final String? descripcion;
  final Widget? accion;
  final List<Widget> hijos;
  final EdgeInsets relleno;
  const TarjetaAjustes({
    super.key,
    required this.titulo,
    this.descripcion,
    this.accion,
    required this.hijos,
    this.relleno = const EdgeInsets.fromLTRB(18, 16, 18, 18),
  });

  @override
  Widget build(BuildContext context) {
    final p = PaletaReservas.actual;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: p.superficie,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.borde),
      ),
      child: Padding(
        padding: relleno,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(titulo, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: p.texto)),
                if (descripcion != null) ...[
                  const SizedBox(height: 3),
                  Text(descripcion!, style: TextStyle(fontSize: 12.5, height: 1.35, color: p.secundario)),
                ],
              ]),
            ),
            if (accion != null) ...[const SizedBox(width: 12), accion!],
          ]),
          const SizedBox(height: 14),
          ...hijos,
        ]),
      ),
    );
  }
}

/// Fila «etiqueta + explicación | control».
class FilaAjuste extends StatelessWidget {
  final String titulo;
  final String? ayuda;
  final Widget control;
  final bool apilar;
  const FilaAjuste({super.key, required this.titulo, this.ayuda, required this.control, this.apilar = false});

  @override
  Widget build(BuildContext context) {
    final p = PaletaReservas.actual;
    final textos = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(titulo, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: p.texto)),
      if (ayuda != null)
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(ayuda!, style: TextStyle(fontSize: 12, color: p.secundario, height: 1.3)),
        ),
    ]);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: apilar
          ? Column(crossAxisAlignment: CrossAxisAlignment.start,
              children: [textos, const SizedBox(height: 10), control])
          : Row(children: [Expanded(child: textos), const SizedBox(width: 12), control]),
    );
  }
}

/// Chips de opción única.
class OpcionesChips<T> extends StatelessWidget {
  final List<(T, String)> opciones;
  final T valor;
  final ValueChanged<T> onCambio;
  const OpcionesChips({super.key, required this.opciones, required this.valor, required this.onCambio});

  @override
  Widget build(BuildContext context) {
    final p = PaletaReservas.actual;
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final o in opciones)
        ChoiceChip(
          label: Text(o.$2),
          selected: o.$1 == valor,
          showCheckmark: false,
          onSelected: (_) => onCambio(o.$1),
          backgroundColor: p.franja,
          selectedColor: PaletaReservas.primario.withValues(alpha: 0.14),
          side: BorderSide(color: o.$1 == valor ? PaletaReservas.primario : p.borde),
          labelStyle: TextStyle(
            fontSize: 12.5,
            fontWeight: o.$1 == valor ? FontWeight.w700 : FontWeight.w500,
            color: o.$1 == valor ? PaletaReservas.primario : p.texto,
          ),
        ),
    ]);
  }
}

/// Selector numérico − n +.
class Contador extends StatelessWidget {
  final int valor;
  final int min;
  final int max;
  final String Function(int) texto;
  final ValueChanged<int> onCambio;
  const Contador({super.key, required this.valor, this.min = 0, this.max = 99,
      required this.texto, required this.onCambio});

  @override
  Widget build(BuildContext context) {
    final p = PaletaReservas.actual;
    return Container(
      decoration: BoxDecoration(
        color: p.franja, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.borde)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(
          icon: const Icon(Icons.remove_rounded, size: 18),
          color: p.secundario,
          onPressed: valor > min ? () => onCambio(valor - 1) : null,
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 84),
          child: Text(texto(valor), textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: p.texto)),
        ),
        IconButton(
          icon: const Icon(Icons.add_rounded, size: 18),
          color: PaletaReservas.primario,
          onPressed: valor < max ? () => onCambio(valor + 1) : null,
        ),
      ]),
    );
  }
}

/// Aviso destacado (información o advertencia).
class AvisoAjustes extends StatelessWidget {
  final IconData icono;
  final String texto;
  final Color color;
  final Widget? accion;
  const AvisoAjustes({super.key, required this.icono, required this.texto, required this.color, this.accion});

  @override
  Widget build(BuildContext context) {
    final p = PaletaReservas.actual;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(children: [
        Icon(icono, size: 18, color: color),
        const SizedBox(width: 10),
        Expanded(child: Text(texto, style: TextStyle(fontSize: 12.5, color: p.texto, height: 1.35))),
        if (accion != null) accion!,
      ]),
    );
  }
}

/// Pide una hora (TimePicker en 24 h). Devuelve minutos desde las 00:00.
Future<int?> pedirHora(BuildContext context, int inicial, String ayuda) async {
  final t = await showTimePicker(
    context: context,
    helpText: ayuda,
    initialTime: TimeOfDay(hour: (inicial ~/ 60) % 24, minute: inicial % 60),
    builder: (c, child) => MediaQuery(
      data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true),
      child: child!,
    ),
  );
  return t == null ? null : t.hour * 60 + t.minute;
}
