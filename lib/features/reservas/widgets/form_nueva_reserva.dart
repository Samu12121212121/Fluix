import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/widgets/flux_toast.dart';
import '../modelo/reserva_vista.dart';
import '../servicios/reservas_service.dart';

/// Hoja para que el negocio apunte una reserva (teléfono, mostrador…).
/// Se crea con la puerta única `crearReserva`; si se indica email, el
/// cliente recibe la confirmación automáticamente.
class FormNuevaReserva extends StatefulWidget {
  final String empresaId;
  final DateTime? fechaInicial;
  const FormNuevaReserva({super.key, required this.empresaId, this.fechaInicial});

  static Future<void> mostrar(BuildContext context, {required String empresaId, DateTime? fechaInicial}) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => FormNuevaReserva(empresaId: empresaId, fechaInicial: fechaInicial),
    );
  }

  @override
  State<FormNuevaReserva> createState() => _FormNuevaReservaState();
}

class _FormNuevaReservaState extends State<FormNuevaReserva> {
  final _nombre = TextEditingController();
  final _telefono = TextEditingController();
  final _email = TextEditingController();
  final _servicio = TextEditingController();
  final _precio = TextEditingController();
  final _personas = TextEditingController(text: '1');
  final _notas = TextEditingController();
  late DateTime _fecha;
  late TimeOfDay _hora;
  String _canal = CanalReserva.telefono;
  String _estado = EstadoReserva.confirmada;
  bool _guardando = false;

  @override
  void initState() {
    super.initState();
    _fecha = widget.fechaInicial ?? DateTime.now();
    _hora = TimeOfDay.fromDateTime(_fecha);
  }

  @override
  void dispose() {
    for (final c in [_nombre, _telefono, _email, _servicio, _precio, _personas, _notas]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _guardar() async {
    if (_nombre.text.trim().isEmpty) {
      FluxToast.aviso(context, 'Indica el nombre del cliente');
      return;
    }
    setState(() => _guardando = true);
    try {
      await ReservasService().crearManual(
        empresaId: widget.empresaId,
        nombre: _nombre.text.trim(),
        fechaHora: DateTime(_fecha.year, _fecha.month, _fecha.day, _hora.hour, _hora.minute),
        canal: _canal,
        estadoInicial: _estado,
        telefono: _telefono.text.trim(),
        email: _email.text.trim(),
        servicio: _servicio.text.trim(),
        personas: int.tryParse(_personas.text.trim()),
        precio: double.tryParse(_precio.text.trim().replaceAll(',', '.')),
        notas: _notas.text.trim(),
      );
      if (!mounted) return;
      Navigator.pop(context);
      FluxToast.exito(context, 'Reserva guardada');
    } on FirebaseFunctionsException catch (e) {
      if (mounted) FluxToast.error(context, e.message ?? 'No se pudo guardar');
    } catch (e) {
      if (mounted) FluxToast.error(context, 'No se pudo guardar: $e');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Widget _campo(TextEditingController c, String label, IconData icon,
          {TextInputType teclado = TextInputType.text, int lineas = 1}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: c,
          keyboardType: teclado,
          maxLines: lineas,
          decoration: InputDecoration(
            labelText: label,
            prefixIcon: Icon(icon, size: 20),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final fechaTexto = DateFormat('EEEE d MMMM · HH:mm', 'es')
        .format(DateTime(_fecha.year, _fecha.month, _fecha.day, _hora.hour, _hora.minute));
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        height: MediaQuery.of(context).size.height * 0.88,
        decoration: const BoxDecoration(
            color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
        child: Column(children: [
          Container(
            margin: const EdgeInsets.only(top: 12), width: 40, height: 4,
            decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(2)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 8, 0),
            child: Row(children: [
              const Text('Nueva reserva', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
              const Spacer(),
              IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
            ]),
          ),
          const Divider(height: 16),
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 20), children: [
              _campo(_nombre, 'Cliente *', Icons.person_outline),
              _campo(_telefono, 'Teléfono', Icons.phone_outlined, teclado: TextInputType.phone),
              _campo(_email, 'Email (para enviarle la confirmación)', Icons.alternate_email,
                  teclado: TextInputType.emailAddress),
              _campo(_servicio, 'Servicio', Icons.spa_outlined),
              Row(children: [
                Expanded(child: _campo(_precio, 'Precio (€)', Icons.euro_outlined,
                    teclado: const TextInputType.numberWithOptions(decimal: true))),
                const SizedBox(width: 12),
                Expanded(child: _campo(_personas, 'Personas', Icons.people_outlined,
                    teclado: TextInputType.number)),
              ]),
              Row(children: [
                const Icon(Icons.schedule_outlined, color: Colors.grey, size: 20),
                const SizedBox(width: 12),
                Expanded(child: Text(fechaTexto[0].toUpperCase() + fechaTexto.substring(1),
                    style: const TextStyle(fontSize: 14))),
                TextButton(
                  onPressed: () async {
                    final d = await showDatePicker(
                      context: context,
                      initialDate: _fecha,
                      firstDate: DateTime.now().subtract(const Duration(days: 365)),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                    );
                    if (d != null) setState(() => _fecha = d);
                  },
                  child: const Text('Fecha'),
                ),
                TextButton(
                  onPressed: () async {
                    final t = await showTimePicker(context: context, initialTime: _hora);
                    if (t != null) setState(() => _hora = t);
                  },
                  child: const Text('Hora'),
                ),
              ]),
              const SizedBox(height: 8),
              const Text('¿Cómo ha llegado?', style: TextStyle(fontSize: 13, color: Colors.grey)),
              const SizedBox(height: 6),
              Wrap(spacing: 8, children: [CanalReserva.telefono, CanalReserva.manual].map((c) =>
                  ChoiceChip(
                    avatar: Icon(CanalReserva.icono(c), size: 16),
                    label: Text(c == CanalReserva.manual ? 'En persona' : CanalReserva.etiqueta(c)),
                    selected: _canal == c,
                    onSelected: (_) => setState(() => _canal = c),
                  )).toList()),
              const SizedBox(height: 12),
              const Text('Estado', style: TextStyle(fontSize: 13, color: Colors.grey)),
              const SizedBox(height: 6),
              Wrap(spacing: 8, children: [EstadoReserva.confirmada, EstadoReserva.pendiente].map((e) =>
                  ChoiceChip(
                    label: Text(EstadoReserva.etiqueta(e)),
                    selected: _estado == e,
                    onSelected: (_) => setState(() => _estado = e),
                  )).toList()),
              const SizedBox(height: 12),
              _campo(_notas, 'Notas', Icons.notes_outlined, lineas: 3),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: ElevatedButton.icon(
              onPressed: _guardando ? null : _guardar,
              icon: _guardando
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.save_outlined),
              label: const Text('Guardar reserva'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1976D2),
                foregroundColor: Colors.white,
                minimumSize: const Size(double.infinity, 50),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
