import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../core/utils/permisos_service.dart';
import '../../../core/widgets/fluix_app_bar.dart';
import '../../../core/widgets/flux_toast.dart';
import '../modelo/reserva_vista.dart';
import '../servicios/reservas_service.dart';
import '../widgets/form_nueva_reserva.dart';
import '../widgets/vistas_reservas.dart';
import 'configuracion_reservas_screen.dart';

// ─────────────────────────────────────────────────────────────────────────────
// MÓDULO RESERVAS — el único sitio donde se ven TODAS las reservas,
// lleguen por la web del negocio, la app Explorar, WhatsApp, teléfono o TPV.
// ─────────────────────────────────────────────────────────────────────────────

class ModuloReservasScreen extends StatefulWidget {
  final String empresaId;
  final SesionUsuario? sesion;
  /// Canal preseleccionado (p. ej. 'web' al venir desde el módulo Web).
  final String? canalInicial;
  const ModuloReservasScreen({super.key, required this.empresaId, this.sesion, this.canalInicial});

  @override
  State<ModuloReservasScreen> createState() => _ModuloReservasScreenState();
}

class _ModuloReservasScreenState extends State<ModuloReservasScreen> with SingleTickerProviderStateMixin {
  late final TabController _tc = TabController(length: 3, vsync: this);
  late final Stream<List<ReservaVista>> _stream = ReservasService().stream(
    widget.empresaId,
    desde: DateTime.now().subtract(const Duration(days: 90)),
  );
  late String? _canal = widget.canalInicial;
  String? _profesional;

  @override
  void dispose() {
    _tc.dispose();
    super.dispose();
  }

  List<ReservaVista> _filtrar(List<ReservaVista> todas) => todas.where((r) {
        if (_canal != null && r.canal != _canal) return false;
        if (_profesional != null && r.profesional != _profesional) return false;
        return true;
      }).toList();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F9),
      appBar: FluixAppBar(
        titulo: 'Reservas',
        showLeading: Navigator.of(context).canPop(),
        extraActions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Configuración de reservas',
            onPressed: () => Navigator.push(context, MaterialPageRoute(
              builder: (_) => ConfiguracionReservasScreen(empresaId: widget.empresaId),
            )),
          ),
          IconButton(
            icon: const Icon(Icons.delete_sweep_outlined),
            tooltip: 'Borrar reservas pasadas',
            onPressed: _confirmarBorrarPasadas,
          ),
        ],
      ),
      body: StreamBuilder<List<ReservaVista>>(
        stream: _stream,
        builder: (context, snap) {
          if (snap.hasError) {
            return VacioReservas(icono: Icons.error_outline, mensaje: 'No se pudieron cargar las reservas\n${snap.error}');
          }
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final todas = snap.data!;
          final filtradas = _filtrar(todas);
          final pendientes = filtradas.where((r) => r.pendiente).length;

          return Column(children: [
            Container(
              color: Colors.white,
              child: TabBar(
                controller: _tc,
                indicatorColor: const Color(0xFF3B82F6),
                labelColor: const Color(0xFF3B82F6),
                unselectedLabelColor: Colors.grey.shade500,
                labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                tabs: const [
                  Tab(icon: Icon(Icons.today, size: 16), text: 'Día'),
                  Tab(icon: Icon(Icons.view_week, size: 16), text: 'Semana'),
                  Tab(icon: Icon(Icons.list_alt, size: 16), text: 'Estados'),
                ],
              ),
            ),
            if (pendientes > 0) _avisoPendientes(pendientes),
            _filtros(todas),
            const Divider(height: 1),
            Expanded(
              child: TabBarView(controller: _tc, children: [
                VistaHoy(todas: filtradas, empresaId: widget.empresaId),
                VistaSemana(todas: filtradas, empresaId: widget.empresaId),
                VistaEstados(todas: filtradas, empresaId: widget.empresaId),
              ]),
            ),
          ]);
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_reservas',
        onPressed: () => FormNuevaReserva.mostrar(context, empresaId: widget.empresaId),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Nueva reserva', style: TextStyle(fontWeight: FontWeight.w600)),
        backgroundColor: const Color(0xFF3B82F6),
        foregroundColor: Colors.white,
      ),
    );
  }

  Widget _avisoPendientes(int n) {
    final c = EstadoReserva.color(EstadoReserva.pendiente);
    return Material(
      color: c.withValues(alpha: 0.08),
      child: InkWell(
        onTap: () => _tc.animateTo(2),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(children: [
            Icon(Icons.notifications_active, color: c, size: 18),
            const SizedBox(width: 8),
            Expanded(child: Text(
              n == 1 ? '1 reserva espera tu confirmación' : '$n reservas esperan tu confirmación',
              style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: 13),
            )),
            Icon(Icons.chevron_right, color: c),
          ]),
        ),
      ),
    );
  }

  Widget _filtros(List<ReservaVista> todas) {
    final porCanal = <String, int>{};
    for (final r in todas) {
      porCanal[r.canal] = (porCanal[r.canal] ?? 0) + 1;
    }
    final profesionales = todas.map((r) => r.profesional).whereType<String>().toSet().toList()..sort();

    return Container(
      height: 52,
      color: Colors.white,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        children: [
          FilterChip(
            label: Text('Todas · ${todas.length}'),
            selected: _canal == null && _profesional == null,
            onSelected: (_) => setState(() { _canal = null; _profesional = null; }),
          ),
          const SizedBox(width: 8),
          for (final c in CanalReserva.todos)
            if ((porCanal[c] ?? 0) > 0 || _canal == c)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: FilterChip(
                  avatar: Icon(CanalReserva.icono(c), size: 14, color: CanalReserva.color(c)),
                  label: Text('${CanalReserva.etiqueta(c)} · ${porCanal[c] ?? 0}', style: const TextStyle(fontSize: 12)),
                  selected: _canal == c,
                  onSelected: (_) => setState(() => _canal = _canal == c ? null : c),
                ),
              ),
          if (profesionales.isNotEmpty)
            const Padding(padding: EdgeInsets.symmetric(horizontal: 4, vertical: 4), child: VerticalDivider(width: 1)),
          for (final p in profesionales)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilterChip(
                avatar: const Icon(Icons.person, size: 14),
                label: Text(p, style: const TextStyle(fontSize: 12)),
                selected: _profesional == p,
                onSelected: (_) => setState(() => _profesional = _profesional == p ? null : p),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _confirmarBorrarPasadas() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(children: [
          Icon(Icons.delete_forever, color: Colors.red),
          SizedBox(width: 8),
          Text('Borrar reservas pasadas'),
        ]),
        content: Text(
          'Se eliminarán las reservas${_canal != null ? ' de ${CanalReserva.etiqueta(_canal!)}' : ''}'
          '${_profesional != null ? ' de $_profesional' : ''} cuya fecha ya ha pasado.\n\n'
          'Esta acción no se puede deshacer.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Borrar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    try {
      final db = FirebaseFirestore.instance;
      final snap = await db.collection('empresas').doc(widget.empresaId).collection('reservas').get();
      final ahora = DateTime.now();
      final aBorrar = _filtrar(snap.docs.map(ReservaVista.desdeDoc).toList())
          .where((r) => r.fechaHora != null && r.fechaHora!.isBefore(ahora))
          .toList();
      var batch = db.batch();
      var enLote = 0;
      for (final r in aBorrar) {
        batch.delete(r.ref);
        if (++enLote == 450) {
          await batch.commit();
          batch = db.batch();
          enLote = 0;
        }
      }
      if (enLote > 0) await batch.commit();
      if (mounted) FluxToast.exito(context, '${aBorrar.length} reservas eliminadas');
    } catch (e) {
      if (mounted) FluxToast.error(context, 'Error: $e');
    }
  }
}
