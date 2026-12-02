import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/widgets/flux_toast.dart';
import '../modelo/reserva_vista.dart';
import '../servicios/reservas_service.dart';
import 'paleta_reservas.dart';
import 'presentacion_reservas.dart';

/// Formulario único para apuntar una reserva (teléfono, mostrador…) o editar
/// una existente. Ventana a dos columnas en ordenador, hoja en móvil.
class FormReserva extends StatefulWidget {
  final String empresaId;
  final ReservaVista? reserva;
  final DateTime? fechaInicial;
  final bool escritorio;
  const FormReserva({super.key, required this.empresaId, this.reserva, this.fechaInicial, required this.escritorio});

  static Future<void> nueva(BuildContext context, {required String empresaId, DateTime? fechaInicial}) =>
      mostrarAdaptableReservas(context, contenido: (_, esc) =>
          FormReserva(empresaId: empresaId, fechaInicial: fechaInicial, escritorio: esc));

  static Future<void> editar(BuildContext context, {required String empresaId, required ReservaVista reserva}) =>
      mostrarAdaptableReservas(context, contenido: (_, esc) =>
          FormReserva(empresaId: empresaId, reserva: reserva, escritorio: esc));

  @override
  State<FormReserva> createState() => _FormReservaState();
}

class _FormReservaState extends State<FormReserva> {
  final _form = GlobalKey<FormState>();
  late final ReservaVista? _r = widget.reserva;
  late final _nombre = TextEditingController(text: _r == null || _r.nombre == 'Cliente' ? '' : _r.nombre);
  late final _telefono = TextEditingController(text: _r?.telefono ?? '');
  late final _email = TextEditingController(text: _r?.email ?? '');
  late final _servicio = TextEditingController(text: _r?.servicio ?? '');
  late final _precio = TextEditingController(text: _r?.precio?.toStringAsFixed(2) ?? '');
  late final _notas = TextEditingController(text: _r?.notas ?? '');
  late final _alergenos = TextEditingController(text: _alergenosDe(_r));
  late DateTime _fecha = _r?.fechaHora ?? widget.fechaInicial ?? _proximaMediaHora();
  late TimeOfDay _hora = TimeOfDay.fromDateTime(_fecha);
  late int _personas = (_r?.personas ?? 0) > 0 ? _r!.personas! : 2;
  late String _zona = (_r?.zona ?? '').toLowerCase();
  String _canal = CanalReserva.telefono;
  late String _estado = _r?.estado ?? EstadoReserva.confirmada;
  bool _guardando = false;

  bool get _editando => _r != null;

  static DateTime _proximaMediaHora() {
    final a = DateTime.now().add(const Duration(minutes: 30));
    return DateTime(a.year, a.month, a.day, a.hour, a.minute < 30 ? 30 : 0)
        .add(Duration(hours: a.minute < 30 ? 0 : 1));
  }

  static String _alergenosDe(ReservaVista? r) {
    if (r == null) return '';
    final d = r.datos;
    final det = (d['detalle_alergenos'] ?? d['alergenos_detalle'] ?? '').toString();
    if (det.isNotEmpty) return det;
    return d['alergenos'] is String ? d['alergenos'] as String : '';
  }

  @override
  void dispose() {
    for (final c in [_nombre, _telefono, _email, _servicio, _precio, _notas, _alergenos]) {
      c.dispose();
    }
    super.dispose();
  }

  DateTime get _fechaHora => DateTime(_fecha.year, _fecha.month, _fecha.day, _hora.hour, _hora.minute);

  Future<void> _guardar() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _guardando = true);
    final precio = double.tryParse(_precio.text.trim().replaceAll(',', '.'));
    try {
      if (_editando) {
        await ReservasService().actualizar(_r!.ref,
            nombre: _nombre.text.trim(), fechaHora: _fechaHora, estado: _estado,
            telefono: _telefono.text.trim(), email: _email.text.trim().toLowerCase(),
            servicio: _servicio.text.trim(), personas: _personas, precio: precio,
            notas: _notas.text.trim(), zona: _zona, alergenos: _alergenos.text.trim());
      } else {
        await ReservasService().crearManual(
            empresaId: widget.empresaId, nombre: _nombre.text.trim(), fechaHora: _fechaHora,
            canal: _canal, estadoInicial: _estado, telefono: _telefono.text.trim(),
            email: _email.text.trim().toLowerCase(), servicio: _servicio.text.trim(),
            personas: _personas, precio: precio, notas: _notas.text.trim(),
            zona: _zona, alergenos: _alergenos.text.trim());
      }
      if (!mounted) return;
      Navigator.pop(context);
      FluxToast.exito(context, _editando ? 'Reserva actualizada' : 'Reserva guardada');
    } on FirebaseFunctionsException catch (e) {
      if (mounted) FluxToast.error(context, e.message ?? 'No se pudo guardar');
    } catch (e) {
      if (mounted) FluxToast.error(context, 'No se pudo guardar: $e');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  // ── Piezas ──────────────────────────────────────────────────────────────
  PaletaReservas get _p => PaletaReservas.actual;

  InputDecoration _deco(String label, IconData icono, {String? ayuda}) => InputDecoration(
        labelText: label,
        helperText: ayuda,
        prefixIcon: Icon(icono, size: 20, color: _p.secundario),
        filled: true,
        fillColor: _p.franja,
        labelStyle: TextStyle(color: _p.secundario),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: _p.borde)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: _p.borde)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: PaletaReservas.primario, width: 1.6)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      );

  Widget _texto(TextEditingController c, String label, IconData icono,
          {TextInputType teclado = TextInputType.text, int lineas = 1, String? ayuda,
          String? Function(String?)? validar}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          controller: c, keyboardType: lineas > 1 ? TextInputType.multiline : teclado, maxLines: lineas, validator: validar,
          style: TextStyle(color: _p.texto),
          textInputAction: lineas > 1 ? TextInputAction.newline : TextInputAction.next,
          decoration: _deco(label, icono, ayuda: ayuda),
        ),
      );

  Widget _seccion(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 6, 0, 10),
        child: Text(t.toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700,
            letterSpacing: 0.6, color: _p.tenue)),
      );

  Widget _selector(String label, IconData icono, String valor, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: InputDecorator(
            decoration: _deco(label, icono),
            child: Text(valor, style: TextStyle(color: _p.texto, fontWeight: FontWeight.w600)),
          ),
        ),
      );

  Widget _chips<T>(List<T> opciones, T sel, String Function(T) etiqueta, ValueChanged<T> onSel,
          {IconData? Function(T)? icono}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          for (final o in opciones)
            ChoiceChip(
              avatar: icono?.call(o) == null ? null : Icon(icono!(o), size: 16),
              label: Text(etiqueta(o)),
              selected: sel == o,
              showCheckmark: false,
              selectedColor: PaletaReservas.primario.withValues(alpha: 0.15),
              backgroundColor: _p.franja,
              side: BorderSide(color: sel == o ? PaletaReservas.primario : _p.borde),
              labelStyle: TextStyle(fontSize: 12.5,
                  color: sel == o ? PaletaReservas.primario : _p.texto,
                  fontWeight: sel == o ? FontWeight.w700 : FontWeight.w500),
              onSelected: (_) => setState(() => onSel(o)),
            ),
        ]),
      );

  Widget _personasStepper() => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: InputDecorator(
          decoration: _deco('Personas', Icons.people_outline).copyWith(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4)),
          child: Row(children: [
            IconButton(icon: const Icon(Icons.remove_rounded), color: _p.secundario,
                onPressed: _personas > 1 ? () => setState(() => _personas--) : null),
            Expanded(child: Text('$_personas', textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _p.texto))),
            IconButton(icon: const Icon(Icons.add_rounded), color: PaletaReservas.primario,
                onPressed: _personas < 500 ? () => setState(() => _personas++) : null),
          ]),
        ),
      );

  List<Widget> _bloqueCliente() => [
        _seccion('Cliente'),
        _texto(_nombre, 'Nombre *', Icons.person_outline,
            validar: (v) => (v ?? '').trim().isEmpty ? 'Indica el nombre del cliente' : null),
        _texto(_telefono, 'Teléfono', Icons.phone_outlined, teclado: TextInputType.phone),
        _texto(_email, 'Email', Icons.alternate_email, teclado: TextInputType.emailAddress,
            ayuda: 'Si lo pones, recibe la confirmación por correo',
            validar: (v) {
              final t = (v ?? '').trim();
              return t.isEmpty || RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t) ? null : 'Email no válido';
            }),
      ];

  List<Widget> _bloqueCuando() {
    final f = DateFormat('EEE d MMM yyyy', 'es').format(_fecha);
    return [
      _seccion('Cuándo'),
      Row(children: [
        Expanded(flex: 3, child: _selector('Fecha', Icons.event_outlined, f[0].toUpperCase() + f.substring(1), () async {
          final d = await showDatePicker(context: context, initialDate: _fecha,
              firstDate: DateTime.now().subtract(const Duration(days: 365)),
              lastDate: DateTime.now().add(const Duration(days: 730)));
          if (d != null) setState(() => _fecha = d);
        })),
        const SizedBox(width: 12),
        Expanded(flex: 2, child: _selector('Hora', Icons.schedule_outlined, _hora.format(context), () async {
          final t = await showTimePicker(context: context, initialTime: _hora);
          if (t != null) setState(() => _hora = t);
        })),
      ]),
      _personasStepper(),
    ];
  }

  List<Widget> _bloqueDetalles() => [
        _seccion('Detalles'),
        Row(children: [
          Expanded(flex: 3, child: _texto(_servicio, 'Servicio', Icons.room_service_outlined)),
          const SizedBox(width: 12),
          Expanded(flex: 2, child: _texto(_precio, 'Precio (€)', Icons.euro_outlined,
              teclado: const TextInputType.numberWithOptions(decimal: true))),
        ]),
        Text('Zona', style: TextStyle(fontSize: 12.5, color: _p.secundario)),
        const SizedBox(height: 6),
        _chips<String>(const ['', 'salon', 'terraza'], _zona,
            (z) => switch (z) { 'salon' => 'Salón', 'terraza' => 'Terraza', _ => 'Sin especificar' },
            (z) => _zona = z),
        _texto(_alergenos, 'Alergias o intolerancias', Icons.warning_amber_outlined),
      ];

  List<Widget> _bloqueEstado() => [
        _seccion(_editando ? 'Estado' : 'Origen y estado'),
        if (!_editando)
          _chips<String>(const [CanalReserva.telefono, CanalReserva.manual], _canal,
              (c) => c == CanalReserva.manual ? 'En persona' : 'Por teléfono', (c) => _canal = c,
              icono: CanalReserva.icono),
        _chips<String>(
            _editando
                ? const [EstadoReserva.pendiente, EstadoReserva.confirmada, EstadoReserva.completada,
                    EstadoReserva.noAsistio, EstadoReserva.cancelada]
                : const [EstadoReserva.confirmada, EstadoReserva.pendiente],
            _estado, EstadoReserva.etiqueta, (e) => _estado = e, icono: EstadoReserva.icono),
      ];

  @override
  Widget build(BuildContext context) {
    final esc = widget.escritorio;
    final cuerpo = esc
        ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [..._bloqueCliente(), ..._bloqueCuando()])),
              const SizedBox(width: 24),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [..._bloqueDetalles(), ..._bloqueEstado()])),
            ]),
            _texto(_notas, 'Notas internas', Icons.notes_outlined, lineas: 3),
          ])
        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ..._bloqueCliente(), ..._bloqueCuando(), ..._bloqueDetalles(), ..._bloqueEstado(),
            _texto(_notas, 'Notas internas', Icons.notes_outlined, lineas: 3),
          ]);

    return Form(
      key: _form,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        CabeceraHojaReservas(
          titulo: _editando ? 'Editar reserva' : 'Nueva reserva',
          subtitulo: _editando ? null : 'Por teléfono o en el local · el cliente recibe la confirmación si das su email',
          escritorio: esc,
        ),
        Flexible(child: SingleChildScrollView(padding: EdgeInsets.fromLTRB(24, 14, 24, esc ? 8 : 16), child: cuerpo)),
        Divider(height: 1, color: _p.borde),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 14),
            child: Row(children: [
              if (esc) ...[
                const Spacer(),
                TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
                const SizedBox(width: 8),
              ],
              Expanded(
                flex: esc ? 0 : 1,
                child: FilledButton.icon(
                  onPressed: _guardando ? null : _guardar,
                  icon: _guardando
                      ? const SizedBox(width: 18, height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.check_rounded),
                  label: Text(_editando ? 'Guardar cambios' : 'Guardar reserva'),
                  style: FilledButton.styleFrom(
                    backgroundColor: PaletaReservas.primario,
                    minimumSize: const Size(160, 48),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}
