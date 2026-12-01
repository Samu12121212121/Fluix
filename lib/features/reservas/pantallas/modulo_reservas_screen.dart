import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/layout/fluix_module_actions.dart';
import '../../../core/utils/app_settings.dart';
import '../../../core/utils/permisos_service.dart';
import '../../../core/widgets/fluix_app_bar.dart';
import '../../../core/widgets/flux_toast.dart';
import '../modelo/reserva_vista.dart';
import '../servicios/reservas_prueba_service.dart';
import '../servicios/reservas_service.dart';
import '../widgets/detalle_reserva_panel.dart';
import '../widgets/form_reserva.dart';
import '../widgets/paleta_reservas.dart';
import '../widgets/panel_reservas.dart';
import '../widgets/presentacion_reservas.dart';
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
  /// Solo para pruebas: sustituye la lectura de Firestore.
  @visibleForTesting
  final Stream<List<ReservaVista>>? streamPrueba;
  const ModuloReservasScreen({super.key, required this.empresaId, this.sesion, this.canalInicial, this.streamPrueba});

  @override
  State<ModuloReservasScreen> createState() => _ModuloReservasScreenState();
}

class _ModuloReservasScreenState extends State<ModuloReservasScreen> with SingleTickerProviderStateMixin {

  late final TabController _tc = TabController(length: 3, vsync: this)
    ..addListener(() { if (mounted) setState(() {}); });
  late final Stream<List<ReservaVista>> _stream = widget.streamPrueba ?? ReservasService().stream(
    widget.empresaId,
    desde: DateTime.now().subtract(const Duration(days: 90)),
  );
  late FiltroReservas _filtro = FiltroReservas(canal: widget.canalInicial);
  bool _accionesEnCabecera = false;
  /// Configuración abierta dentro del panel (dashboard), sin tapar el menú.
  bool _configAbierta = false;
  /// Reserva abierta en el panel derecho (solo ordenador).
  String? _seleccionada;

  /// Dentro del panel del dashboard (escritorio/tablet) el módulo no es una
  /// ruta propia: usa la cabecera y el menú lateral del dashboard.
  bool get _embebido => ModalRoute.of(context)?.isFirst ?? true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_embebido && !_accionesEnCabecera) {
      _accionesEnCabecera = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        try {
          context.read<FluixModuleActionsNotifier>().setActions([
            IconButton(icon: const Icon(Icons.add_rounded), tooltip: 'Nueva reserva', onPressed: _nueva),
            IconButton(icon: const Icon(Icons.tune_rounded), tooltip: 'Configuración de reservas', onPressed: _configurar),
            if (_esPropietario)
              IconButton(icon: const Icon(Icons.science_outlined), tooltip: 'Datos de prueba', onPressed: _menuPrueba),
          ]);
        } catch (_) {/* sin cabecera de dashboard */}
      });
    }
  }

  @override
  void dispose() {
    _tc.dispose();
    super.dispose();
  }

  void _nueva() => FormReserva.nueva(context, empresaId: widget.empresaId);

  Widget _vistaConfig() => ConfiguracionReservasScreen(
        empresaId: widget.empresaId,
        onCerrar: () => setState(() => _configAbierta = false),
      );

  bool get _esPropietario =>
      (widget.sesion ?? PermisosService().sesion)?.esPropietarioPlatforma == true;

  /// Solo propietario: generar/borrar reservas de prueba (es_prueba: true).
  Future<void> _menuPrueba() async {
    final accion = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Datos de prueba'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, 'crear'),
            child: const ListTile(
              leading: Icon(Icons.playlist_add_rounded),
              title: Text('Crear 50 reservas de hoy'),
              subtitle: Text('Repartidas de 9:00 a 20:30, varios canales y estados. '
                  'Pueden llegar avisos al equipo por cada una.'),
            ),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, 'borrar'),
            child: const ListTile(
              leading: Icon(Icons.delete_outline_rounded, color: Colors.red),
              title: Text('Borrar las reservas de prueba'),
              subtitle: Text('Solo las creadas con esta opción.'),
            ),
          ),
        ],
      ),
    );
    if (accion == null || !mounted) return;
    try {
      final svc = ReservasPruebaService();
      if (accion == 'crear') {
        final n = await svc.generarHoy(widget.empresaId);
        if (mounted) FluxToast.exito(context, '$n reservas de prueba creadas');
      } else {
        final n = await svc.borrar(widget.empresaId);
        if (mounted) FluxToast.exito(context, '$n reservas de prueba borradas');
      }
    } catch (e) {
      if (mounted) FluxToast.error(context, 'No se pudo: $e');
    }
  }

  void _configurar() {
    // Dentro del dashboard se abre en la zona de contenido (el menú lateral
    // sigue visible); como pantalla propia (móvil) se apila como antes.
    if (_embebido) {
      setState(() => _configAbierta = true);
      return;
    }
    Navigator.push(context, MaterialPageRoute(
      builder: (_) => ConfiguracionReservasScreen(empresaId: widget.empresaId),
    ));
  }

  @override
  Widget build(BuildContext context) {
    // Tablet estrecha: la configuración ocupa la zona del módulo.
    // Ordenador: va en el centro, con el menú de Reservas a la izquierda.
    if (_configAbierta && MediaQuery.sizeOf(context).width < kAnchoEscritorioReservas) {
      return _vistaConfig();
    }
    return ValueListenableBuilder<bool>(
      valueListenable: AppSettings.darkMode,
      builder: (context, oscuro, _) => LayoutBuilder(builder: (context, c) {
        final escritorio = c.maxWidth >= kAnchoEscritorioReservas;
        final p = PaletaReservas.actual;
        return Scaffold(
          backgroundColor: p.fondo,
          appBar: _embebido ? null : FluixAppBar(
            titulo: 'Reservas',
            showLeading: true,
            extraActions: [
              IconButton(icon: const Icon(Icons.tune_rounded), tooltip: 'Configuración de reservas', onPressed: _configurar),
              if (_esPropietario)
                IconButton(icon: const Icon(Icons.science_outlined), tooltip: 'Datos de prueba', onPressed: _menuPrueba),
              PopupMenuButton<String>(
                tooltip: 'Más opciones',
                onSelected: (v) { if (v == 'borrar') _confirmarBorrarPasadas(); },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'borrar', child: ListTile(
                    dense: true, contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.delete_sweep_outlined), title: Text('Borrar reservas pasadas'),
                  )),
                ],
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
              final filtradas = todas.where(_filtro.admite).toList();
              return escritorio ? _escritorio(todas, filtradas, p) : _movil(todas, filtradas, p);
            },
          ),
          floatingActionButton: escritorio ? null : FloatingActionButton.extended(
            heroTag: 'fab_reservas',
            onPressed: _nueva,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Nueva reserva', style: TextStyle(fontWeight: FontWeight.w600)),
            backgroundColor: PaletaReservas.primario,
            foregroundColor: Colors.white,
          ),
        );
      }),
    );
  }

  // ── Escritorio: menú lateral de filtros + cifras + vista ──────────────────
  Widget _escritorio(List<ReservaVista> todas, List<ReservaVista> filtradas, PaletaReservas p) {
    // Se busca en la lista en vivo: si cambia (p. ej. la cancela el cliente),
    // el panel se actualiza solo.
    final abierta = _seleccionada == null
        ? null
        : todas.where((r) => r.ref.id == _seleccionada).firstOrNull;
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PanelLateralReservas(
        todas: todas,
        filtro: _filtro,
        onFiltro: (f) => setState(() {
          _filtro = f;
          _configAbierta = false;
        }),
        onNueva: _nueva,
        onConfigurar: _configurar,
        configActiva: _configAbierta,
        onBorrarPasadas: _confirmarBorrarPasadas,
        onPrueba: _esPropietario ? _menuPrueba : null,
      ),
      if (_configAbierta) Expanded(child: _vistaConfig()) else
      Expanded(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ResumenReservas(cifras: CifrasReservas.de(todas), onPorConfirmar: () => _tc.animateTo(2)),
            const SizedBox(height: 16),
            Expanded(
              child: Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: p.superficie,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: p.borde),
                ),
                child: Column(children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Row(children: [
                      Text(_tituloVista, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: p.texto)),
                      if (!_filtro.vacio) ...[
                        const SizedBox(width: 10),
                        InputChip(
                          label: Text([
                            if (_filtro.canal != null) CanalReserva.etiqueta(_filtro.canal!),
                            if (_filtro.profesional != null) _filtro.profesional!,
                          ].join(' · '), style: const TextStyle(fontSize: 12)),
                          onDeleted: () => setState(() => _filtro = const FiltroReservas()),
                        ),
                      ],
                      const Spacer(),
                      _selectorVista(p),
                    ]),
                  ),
                  Divider(height: 1, color: p.borde),
                  Expanded(child: SeleccionReservaScope(
                    seleccionada: _seleccionada,
                    onSeleccionar: (id) => setState(() => _seleccionada = _seleccionada == id ? null : id),
                    child: _vistas(filtradas),
                  )),
                ]),
              ),
            ),
          ]),
        ),
      ),
      if (abierta != null && !_configAbierta)
        Container(
          width: 380,
          decoration: BoxDecoration(color: p.superficie, border: Border(left: BorderSide(color: p.borde))),
          child: DetalleReservaPanel(
            key: ValueKey(abierta.ref.id),
            reserva: abierta,
            empresaId: widget.empresaId,
            enPanel: true,
            onCerrar: () => setState(() => _seleccionada = null),
          ),
        ),
    ]);
  }

  String get _tituloVista => const ['Agenda del día', 'Semana', 'Por estado'][_tc.index];

  Widget _selectorVista(PaletaReservas p) {
    const opciones = [(Icons.today, 'Día'), (Icons.view_week, 'Semana'), (Icons.list_alt, 'Estados')];
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: p.franja, borderRadius: BorderRadius.circular(10)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < opciones.length; i++)
          Material(
            color: _tc.index == i ? p.superficie : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            elevation: _tc.index == i ? 1 : 0,
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => _tc.animateTo(i),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                child: Row(children: [
                  Icon(opciones[i].$1, size: 15, color: _tc.index == i ? PaletaReservas.primario : p.secundario),
                  const SizedBox(width: 6),
                  Text(opciones[i].$2, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600,
                      color: _tc.index == i ? PaletaReservas.primario : p.secundario)),
                ]),
              ),
            ),
          ),
      ]),
    );
  }

  // ── Móvil / tablet: cifras compactas, pestañas, chips de filtro ───────────
  Widget _movil(List<ReservaVista> todas, List<ReservaVista> filtradas, PaletaReservas p) {
    final pendientes = filtradas.where((r) => r.pendiente).length;
    return Column(children: [
      ResumenReservas(cifras: CifrasReservas.de(todas), compacto: true, onPorConfirmar: () => _tc.animateTo(2)),
      Divider(height: 1, color: p.borde),
      Container(
        color: p.superficie,
        child: TabBar(
          controller: _tc,
          indicatorColor: PaletaReservas.primario,
          labelColor: PaletaReservas.primario,
          unselectedLabelColor: p.secundario,
          dividerColor: p.borde,
          labelStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
          tabs: const [
            Tab(height: 44, child: _EtiquetaTab(Icons.today, 'Día')),
            Tab(height: 44, child: _EtiquetaTab(Icons.view_week, 'Semana')),
            Tab(height: 44, child: _EtiquetaTab(Icons.list_alt, 'Estados')),
          ],
        ),
      ),
      if (pendientes > 0) _avisoPendientes(pendientes),
      FiltrosReservasChips(todas: todas, filtro: _filtro, onFiltro: (f) => setState(() => _filtro = f)),
      Divider(height: 1, color: p.borde),
      Expanded(child: _vistas(filtradas)),
    ]);
  }

  Widget _vistas(List<ReservaVista> filtradas) => TabBarView(controller: _tc, children: [
        VistaHoy(todas: filtradas, empresaId: widget.empresaId),
        VistaSemana(todas: filtradas, empresaId: widget.empresaId),
        VistaEstados(todas: filtradas, empresaId: widget.empresaId),
      ]);

  Widget _avisoPendientes(int n) {
    final c = EstadoReserva.color(EstadoReserva.pendiente);
    return Material(
      color: c.withValues(alpha: 0.10),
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
          'Se eliminarán las reservas${_filtro.canal != null ? ' de ${CanalReserva.etiqueta(_filtro.canal!)}' : ''}'
          '${_filtro.profesional != null ? ' de ${_filtro.profesional}' : ''} cuya fecha ya ha pasado.\n\n'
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
      final aBorrar = snap.docs.map(ReservaVista.desdeDoc).where(_filtro.admite)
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

class _EtiquetaTab extends StatelessWidget {
  final IconData icono;
  final String texto;
  const _EtiquetaTab(this.icono, this.texto);

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icono, size: 16),
        const SizedBox(width: 5),
        Flexible(child: Text(texto, maxLines: 1, overflow: TextOverflow.ellipsis)),
      ]);
}
