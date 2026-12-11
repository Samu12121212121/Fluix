import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

// Piezas del diálogo de cobro compartido por los TPV (bar, tienda, peluquería).

/// Teclado numérico del diálogo de cobro (no abre el teclado del sistema).
class TecladoImporteTpv extends StatelessWidget {
  final ValueChanged<String> onTecla;
  const TecladoImporteTpv({super.key, required this.onTecla});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget tecla(String k, {Widget? child}) => Padding(
          padding: const EdgeInsets.all(3),
          child: Material(
            color: k == 'C' || k == 'borrar'
                ? cs.surfaceContainerHighest
                : cs.surfaceContainerLow,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => onTecla(k),
              onLongPress: k == 'borrar' ? () => onTecla('C') : null,
              child: SizedBox(
                height: 50,
                child: Center(
                  child: child ??
                      Text(k, style: TextStyle(
                          fontSize: 20, fontWeight: FontWeight.w600, color: cs.onSurface)),
                ),
              ),
            ),
          ),
        );
    Widget fila(List<Widget> teclas) =>
        Row(children: [for (final t in teclas) Expanded(child: t)]);
    return Column(mainAxisSize: MainAxisSize.min, children: [
      fila([tecla('7'), tecla('8'), tecla('9')]),
      fila([tecla('4'), tecla('5'), tecla('6')]),
      fila([tecla('1'), tecla('2'), tecla('3')]),
      fila([
        tecla(','),
        tecla('0'),
        tecla('borrar', child: Icon(Icons.backspace_outlined, size: 20, color: cs.onSurface)),
      ]),
    ]);
  }

}

/// Aviso verde/ámbar de si un reparto (mixto, por personas) cuadra.
class EstadoRepartoTpv extends StatelessWidget {
  final bool ok;
  final String texto;
  const EstadoRepartoTpv({super.key, required this.ok, required this.texto});

  @override
  Widget build(BuildContext context) {
    final color = ok ? const Color(0xFF1F6B4F) : const Color(0xFF9A6A12);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(children: [
        Icon(ok ? Icons.check_circle : Icons.info_outline, size: 16, color: color),
        const SizedBox(width: 8),
        Expanded(child: Text(texto, style: TextStyle(fontSize: 12, color: color))),
      ]),
    );
  }

}

class PagoChipTpv extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const PagoChipTpv(
      {super.key,
       required this.label,
        required this.icon,
        required this.selected,
        required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = selected ? cs.primary : cs.onSurfaceVariant;
    return Material(
      color: selected ? cs.primary.withValues(alpha: 0.08) : cs.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: selected ? cs.primary : cs.outlineVariant,
          width: selected ? 1.6 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 22, color: color),
              const SizedBox(height: 4),
              // Una sola línea: antes se partía en "Efectiv-o", "Termin-al".
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// UI TERMINAL FÍSICA
// ═══════════════════════════════════════════════════════════════════════════

class UiTerminalFisicaTpv extends StatelessWidget {
  final double total;
  final String estado; // '', 'procesando', 'manual', 'exito', 'error'
  final bool procesando;
  final String? error;
  final VoidCallback onIniciarCobro;
  final VoidCallback onConfirmarManual;
  final VoidCallback onRechazar;

  const UiTerminalFisicaTpv({
    super.key,
    required this.total,
    required this.estado,
    required this.procesando,
    required this.onIniciarCobro,
    required this.onConfirmarManual,
    required this.onRechazar,
    this.error,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fmt = NumberFormat.currency(symbol: '€', decimalDigits: 2, locale: 'es_ES');

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _colorFondo(cs),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _colorBorde(cs)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Importe grande
          Text(
            fmt.format(total),
            style: TextStyle(
              fontSize: 40,
              fontWeight: FontWeight.w900,
              color: _colorImporte(cs),
              letterSpacing: -1,
            ),
          ),
          const SizedBox(height: 8),
          // Estado
          if (estado.isEmpty) ...[
            Text('Pulsa "Cobrar en terminal" para enviar el importe al datáfono',
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                textAlign: TextAlign.center),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: onIniciarCobro,
                icon: const Icon(Icons.credit_score, size: 18),
                label: const Text('Cobrar en terminal'),
                style: FilledButton.styleFrom(
                  backgroundColor: cs.primary,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
          ] else if (estado == 'procesando') ...[
            const SizedBox(height: 8),
            const CircularProgressIndicator(),
            const SizedBox(height: 8),
            const Text('Procesando pago en el terminal…',
                style: TextStyle(fontSize: 13)),
            const Text('El cliente debe introducir la tarjeta en el datáfono',
                style: TextStyle(fontSize: 11, color: Colors.grey)),
          ] else if (estado == 'manual') ...[
            const SizedBox(height: 4),
            Text('Cobra este importe en tu datáfono y confirma aquí',
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                textAlign: TextAlign.center),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onRechazar,
                  icon: const Icon(Icons.close, size: 16),
                  label: const Text('Rechazado'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.red,
                    side: const BorderSide(color: Colors.red),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  onPressed: onConfirmarManual,
                  icon: const Icon(Icons.check, size: 16),
                  label: const Text('Cobrado ✓'),
                  style: FilledButton.styleFrom(backgroundColor: Colors.green),
                ),
              ),
            ]),
          ] else if (estado == 'exito') ...[
            const SizedBox(height: 4),
            const Icon(Icons.check_circle_rounded, color: Colors.green, size: 36),
            const SizedBox(height: 4),
            const Text('¡Pago completado!',
                style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold)),
            Text('Pulsa "Confirmar cobro" para cerrar la mesa',
                style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
          ] else if (estado == 'error') ...[
            const Icon(Icons.error_outline, color: Colors.red, size: 28),
            const SizedBox(height: 4),
            Text(error ?? 'Error en el terminal',
                style: const TextStyle(color: Colors.red, fontSize: 13),
                textAlign: TextAlign.center),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: onIniciarCobro,
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Reintentar'),
            ),
          ],
        ],
      ),
    );
  }

  Color _colorFondo(ColorScheme cs) {
    if (estado == 'exito') return Colors.green.shade50;
    if (estado == 'error') return Colors.red.shade50;
    return cs.surfaceVariant.withValues(alpha: 0.4);
  }

  Color _colorBorde(ColorScheme cs) {
    if (estado == 'exito') return Colors.green.shade300;
    if (estado == 'error') return Colors.red.shade300;
    if (estado == 'manual') return cs.primary.withValues(alpha: 0.4);
    return cs.outline.withValues(alpha: 0.3);
  }

  Color _colorImporte(ColorScheme cs) {
    if (estado == 'exito') return Colors.green.shade700;
    if (estado == 'error') return Colors.red.shade700;
    return cs.onSurface;
  }
}
