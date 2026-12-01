import 'package:flutter/material.dart';

import 'paleta_reservas.dart';

/// Ancho a partir del cual el módulo usa el diseño de ordenador.
const double kAnchoEscritorioReservas = 900;

bool esEscritorioReservas(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= kAnchoEscritorioReservas;

/// Abre [contenido] como ventana centrada en ordenador y como hoja inferior
/// en móvil. [contenido] recibe si está en modo ordenador.
Future<T?> mostrarAdaptableReservas<T>(
  BuildContext context, {
  required Widget Function(BuildContext, bool escritorio) contenido,
  double anchoMax = 720,
}) {
  final p = PaletaReservas.actual;
  if (esEscritorioReservas(context)) {
    return showDialog<T>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: p.superficie,
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 32),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: anchoMax, maxHeight: MediaQuery.sizeOf(ctx).height * 0.9),
          child: contenido(ctx, true),
        ),
      ),
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.92),
        decoration: BoxDecoration(
          color: p.superficie,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: contenido(ctx, false),
      ),
    ),
  );
}

/// Cabecera común de ventanas/hojas del módulo (tirador en móvil + título).
class CabeceraHojaReservas extends StatelessWidget {
  final String titulo;
  final String? subtitulo;
  final bool escritorio;
  const CabeceraHojaReservas({super.key, required this.titulo, this.subtitulo, required this.escritorio});

  @override
  Widget build(BuildContext context) {
    final p = PaletaReservas.actual;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      if (!escritorio)
        Container(
          margin: const EdgeInsets.only(top: 10), width: 40, height: 4,
          decoration: BoxDecoration(color: p.borde, borderRadius: BorderRadius.circular(2)),
        ),
      Padding(
        padding: EdgeInsets.fromLTRB(24, escritorio ? 20 : 12, 12, 12),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(titulo, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 19, color: p.texto)),
              if (subtitulo != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(subtitulo!, style: TextStyle(fontSize: 12.5, color: p.secundario)),
                ),
            ]),
          ),
          IconButton(
            icon: Icon(Icons.close_rounded, color: p.secundario),
            tooltip: 'Cerrar',
            onPressed: () => Navigator.pop(context),
          ),
        ]),
      ),
      Divider(height: 1, color: p.borde),
    ]);
  }
}

/// Selección de reserva en ordenador: si existe, las tarjetas abren el
/// detalle en el panel derecho en vez de en otra pantalla.
class SeleccionReservaScope extends InheritedWidget {
  final String? seleccionada;
  final ValueChanged<String> onSeleccionar;
  const SeleccionReservaScope({
    super.key,
    required this.seleccionada,
    required this.onSeleccionar,
    required super.child,
  });

  static SeleccionReservaScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SeleccionReservaScope>();

  @override
  bool updateShouldNotify(SeleccionReservaScope old) => old.seleccionada != seleccionada;
}
