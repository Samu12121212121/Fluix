import 'package:flutter/material.dart';
import '../../../core/constantes/constantes_app.dart';
import '../../../core/widgets/flux_toast.dart';
import '../../../services/datos_demo_web_service.dart';

/// Tarjeta del panel de propietario: carga o quita los datos de ejemplo del
/// módulo Web en la empresa propietaria, para enseñar las páginas conectadas.
class DemoWebCard extends StatefulWidget {
  const DemoWebCard({super.key});

  @override
  State<DemoWebCard> createState() => _DemoWebCardState();
}

class _DemoWebCardState extends State<DemoWebCard> {
  static const _color = Color(0xFF16A34A);
  static const _rojo = Color(0xFFEF4444);
  bool _ocupado = false;

  Future<void> _ejecutar(Future<void> Function() accion, String ok) async {
    setState(() => _ocupado = true);
    try {
      await accion();
      if (mounted) FluxToast.exito(context, ok);
    } catch (e) {
      if (mounted) FluxToast.error(context, 'Error: $e');
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _cargar() => _ejecutar(
        () => DatosDemoWebService().generarTodo(ConstantesApp.empresaPropietariaId),
        'Demo web cargada: catálogo, carta, menú, agenda, galería, reseñas, secciones y blog',
      );

  Future<void> _quitar() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Quitar la demo de la web?'),
        content: const Text('Se borra solo el contenido de ejemplo. Lo que hayas creado tú no se toca.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: _rojo),
            child: const Text('Quitar demo', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _ejecutar(
      () => DatosDemoWebService().limpiarTodo(ConstantesApp.empresaPropietariaId),
      'Demo web quitada',
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Row(children: [
          Icon(Icons.public_rounded, size: 16, color: _color),
          SizedBox(width: 8),
          Expanded(
            child: Text('Demo de la web conectada',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF1F2937))),
          ),
        ]),
        const SizedBox(height: 8),
        const Text(
          'Rellena tu web con productos, carta, menú de la semana, eventos, fotos, '
          'reseñas de ejemplo, servicios y 4 artículos de blog, con imágenes. '
          'Se ve al momento en fluixtech.com/tu-web y en el blog.',
          style: TextStyle(fontSize: 11.5, color: Color(0xFF6B7280), height: 1.4),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: FilledButton.icon(
              onPressed: _ocupado ? null : _cargar,
              icon: _ocupado
                  ? const SizedBox(width: 14, height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.auto_awesome_rounded, size: 14),
              label: Text(_ocupado ? 'Un momento...' : 'Cargar demo web',
                  style: const TextStyle(fontSize: 12)),
              style: FilledButton.styleFrom(
                backgroundColor: _color,
                padding: const EdgeInsets.symmetric(vertical: 9),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton.icon(
            onPressed: _ocupado ? null : _quitar,
            icon: const Icon(Icons.delete_sweep_outlined, size: 14),
            label: const Text('Quitar', style: TextStyle(fontSize: 12)),
            style: OutlinedButton.styleFrom(
              foregroundColor: _rojo,
              side: const BorderSide(color: _rojo),
              padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
          ),
        ]),
      ]),
    );
  }
}
