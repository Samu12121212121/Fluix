import 'package:flutter/material.dart';
import '../../../core/constantes/constantes_app.dart';
import '../../../core/widgets/flux_toast.dart';
import '../../../services/blog_campana/plan_blog_campana_service.dart';

/// Tarjeta del panel de propietario: carga en el blog de Fluix los artículos
/// del calendario de diciembre, programados a su hora (09:00, 16:30, 22:00).
class BlogCampanaCard extends StatefulWidget {
  const BlogCampanaCard({super.key});

  @override
  State<BlogCampanaCard> createState() => _BlogCampanaCardState();
}

class _BlogCampanaCardState extends State<BlogCampanaCard> {
  static const _color = Color(0xFF2563EB);
  static const _rojo = Color(0xFFEF4444);
  bool _ocupado = false;

  String _fecha(DateTime d) =>
      '${d.day}/${d.month} a las ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  Future<void> _programar() async {
    setState(() => _ocupado = true);
    try {
      final r = await PlanBlogCampanaService().programar(ConstantesApp.empresaPropietariaId);
      if (!mounted) return;
      final partes = <String>[
        '${r.programados} programados',
        if (r.publicadosYa > 0) '${r.publicadosYa} publicados ya (su hora había pasado)',
        if (r.existentes > 0) '${r.existentes} ya estaban',
        if (r.proximo != null) 'próximo: ${_fecha(r.proximo!)}',
      ];
      FluxToast.exito(context, 'Blog: ${partes.join(' · ')}');
    } catch (e) {
      if (mounted) FluxToast.error(context, 'Error: $e');
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _cancelar() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Quitar los artículos pendientes?'),
        content: const Text('Se borran los artículos del calendario que aún no se han publicado. '
            'Los ya publicados se quedan.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: _rojo),
            child: const Text('Quitar pendientes', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _ocupado = true);
    try {
      final n = await PlanBlogCampanaService().cancelarPendientes(ConstantesApp.empresaPropietariaId);
      if (mounted) FluxToast.exito(context, '$n artículo(s) pendientes quitados');
    } catch (e) {
      if (mounted) FluxToast.error(context, 'Error: $e');
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = PlanBlogCampanaService.articulos.length;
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
          Icon(Icons.edit_calendar_rounded, size: 16, color: _color),
          SizedBox(width: 8),
          Expanded(
            child: Text('Calendario del blog',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF1F2937))),
          ),
        ]),
        const SizedBox(height: 8),
        Text(
          '$total artículos escritos del plan de diciembre. Se guardan en el blog como '
          '«programados» y se publican solos a su hora (09:00, 16:30 y 22:00). '
          'Puedes revisarlos y editarlos en Web › Blog antes de que salgan.',
          style: const TextStyle(fontSize: 11.5, color: Color(0xFF6B7280), height: 1.4),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: FilledButton.icon(
              onPressed: _ocupado ? null : _programar,
              icon: _ocupado
                  ? const SizedBox(width: 14, height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.schedule_send, size: 14),
              label: Text(_ocupado ? 'Un momento...' : 'Programar artículos',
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
            onPressed: _ocupado ? null : _cancelar,
            icon: const Icon(Icons.event_busy_outlined, size: 14),
            label: const Text('Quitar pendientes', style: TextStyle(fontSize: 12)),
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
