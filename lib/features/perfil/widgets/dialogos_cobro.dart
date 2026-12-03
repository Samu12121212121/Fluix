import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:planeag_flutter/services/cobro_medida_service.dart';

/// Diálogos de cobro a medida de Gestión de cuentas (solo plataforma).
/// Lógica y escrituras en [CobroMedidaService].

final _fmtFecha = DateFormat('dd/MM/yyyy');

void _aviso(BuildContext context, String msg, {bool error = false}) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(msg),
    backgroundColor: error ? Colors.red : Colors.green,
  ));
}

double? _parseImporte(String texto) =>
    double.tryParse(texto.trim().replaceAll(',', '.'));

// ─────────────────────────────────────────────────────────────────────────────
// PRESUPUESTO
// ─────────────────────────────────────────────────────────────────────────────

/// Presupuesto acordado: precio, periodicidad y notas. Devuelve `true` si guardó.
Future<bool> mostrarDialogPresupuesto(
  BuildContext context, {
  required String empresaId,
  required String nombre,
  double? precioActual,
  String periodicidadActual = 'anual',
  String notasActuales = '',
  int? tpvPantallasActual,
}) async {
  final tpvCtrl = TextEditingController(text: tpvPantallasActual?.toString() ?? '');
  final precioCtrl = TextEditingController(
      text: precioActual != null && precioActual > 0 ? precioActual.toStringAsFixed(2) : '');
  final notasCtrl = TextEditingController(text: notasActuales);
  var periodicidad = CobroMedidaService.mesesPorPeriodicidad.containsKey(periodicidadActual)
      ? periodicidadActual
      : 'anual';

  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSt) => AlertDialog(
        title: Text('Presupuesto — $nombre'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: precioCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                  labelText: 'Precio acordado por periodo (€)', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: periodicidad,
              decoration: const InputDecoration(
                  labelText: 'Periodicidad de cobro', border: OutlineInputBorder()),
              items: CobroMedidaService.mesesPorPeriodicidad.keys
                  .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                  .toList(),
              onChanged: (v) => setSt(() => periodicidad = v ?? periodicidad),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: tpvCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                  labelText: 'Pantallas del TPV a la vez',
                  helperText: 'Vacío = sin TPV (o 1 si venía del Pack Gestión). 0 = sin TPV.',
                  border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: notasCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                  labelText: 'Notas del presupuesto', border: OutlineInputBorder()),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Guardar')),
        ],
      ),
    ),
  );

  if (ok != true) return false;
  final precio = _parseImporte(precioCtrl.text);
  try {
    await CobroMedidaService.guardarPresupuesto(
      empresaId,
      precioAcordado: precio,
      periodicidad: periodicidad,
      notas: notasCtrl.text.trim(),
      tpvPantallas: int.tryParse(tpvCtrl.text.trim()),
    );
    if (context.mounted) _aviso(context, '✅ Presupuesto guardado');
    return true;
  } catch (e) {
    if (context.mounted) _aviso(context, '❌ Error: $e', error: true);
    return false;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// REGISTRAR PAGO
// ─────────────────────────────────────────────────────────────────────────────

/// Registra un pago y extiende «pagado hasta». Devuelve `true` si lo registró.
Future<bool> mostrarDialogRegistrarPago(
  BuildContext context, {
  required String empresaId,
  required String nombre,
  required String periodicidad,
  double? precioAcordado,
  DateTime? fechaFinActual,
}) async {
  final importeCtrl = TextEditingController(
      text: precioAcordado != null && precioAcordado > 0 ? precioAcordado.toStringAsFixed(2) : '');
  final conceptoCtrl = TextEditingController(text: 'Cuota $periodicidad');
  var metodo = CobroMedidaService.metodosPago.first;
  var fechaPago = DateTime.now();
  DateTime? pagadoHasta = CobroMedidaService.calcularNuevaFechaFin(
      periodicidad: periodicidad, fechaFinActual: fechaFinActual);

  Future<DateTime?> elegir(BuildContext ctx, DateTime inicial) => showDatePicker(
        context: ctx,
        initialDate: inicial,
        firstDate: DateTime(2020),
        lastDate: DateTime(2100),
      );

  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSt) => AlertDialog(
        title: Text('Registrar pago — $nombre'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(
              fechaFinActual == null
                  ? 'Pagado hasta: — (sin pagos)'
                  : 'Pagado hasta ahora: ${_fmtFecha.format(fechaFinActual)}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: importeCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                  labelText: 'Importe (€)', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: metodo,
              decoration: const InputDecoration(
                  labelText: 'Método de pago', border: OutlineInputBorder()),
              items: CobroMedidaService.metodosPago
                  .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                  .toList(),
              onChanged: (v) => setSt(() => metodo = v ?? metodo),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: conceptoCtrl,
              decoration: const InputDecoration(
                  labelText: 'Concepto', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Fecha del pago'),
              subtitle: Text(_fmtFecha.format(fechaPago)),
              trailing: const Icon(Icons.calendar_today, size: 18),
              onTap: () async {
                final d = await elegir(ctx, fechaPago);
                if (d != null) setSt(() => fechaPago = d);
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Pagado hasta (nuevo)'),
              subtitle: Text(pagadoHasta == null
                  ? 'Elige la fecha'
                  : _fmtFecha.format(pagadoHasta!)),
              trailing: const Icon(Icons.event_available, size: 18),
              onTap: () async {
                final d = await elegir(ctx, pagadoHasta ?? DateTime.now());
                if (d != null) setSt(() => pagadoHasta = d);
              },
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () {
              if (_parseImporte(importeCtrl.text) == null || pagadoHasta == null) {
                _aviso(ctx, 'Indica el importe y la fecha «pagado hasta»', error: true);
                return;
              }
              Navigator.pop(ctx, true);
            },
            child: const Text('Registrar'),
          ),
        ],
      ),
    ),
  );

  if (ok != true) return false;
  try {
    await CobroMedidaService.registrarPago(
      empresaId: empresaId,
      fecha: fechaPago,
      importe: _parseImporte(importeCtrl.text)!,
      metodo: metodo,
      concepto: conceptoCtrl.text.trim(),
      pagadoHasta: pagadoHasta!,
    );
    if (context.mounted) {
      _aviso(context, '✅ Pago registrado. Pagado hasta ${_fmtFecha.format(pagadoHasta!)}');
    }
    return true;
  } catch (e) {
    if (context.mounted) _aviso(context, '❌ Error: $e', error: true);
    return false;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SUSPENDER / REACTIVAR
// ─────────────────────────────────────────────────────────────────────────────

/// Suspende o reactiva según [suspendida]. Devuelve `true` si cambió algo.
Future<bool> mostrarDialogSuspension(
  BuildContext context, {
  required String empresaId,
  required String nombre,
  required bool suspendida,
}) async {
  final motivoCtrl = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(suspendida ? 'Reactivar $nombre' : 'Suspender $nombre'),
      content: suspendida
          ? const Text('La empresa volverá a su estado según «pagado hasta».')
          : Column(mainAxisSize: MainAxisSize.min, children: [
              const Text('La suspensión es manual y no se levanta sola al registrar un pago.'),
              const SizedBox(height: 12),
              TextField(
                controller: motivoCtrl,
                decoration: const InputDecoration(
                    labelText: 'Motivo (opcional)', border: OutlineInputBorder()),
              ),
            ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(suspendida ? 'Reactivar' : 'Suspender'),
        ),
      ],
    ),
  );
  if (ok != true) return false;
  try {
    if (suspendida) {
      final estado = await CobroMedidaService.reactivar(empresaId);
      if (context.mounted) _aviso(context, '✅ Empresa reactivada ($estado)');
    } else {
      await CobroMedidaService.suspender(empresaId, motivo: motivoCtrl.text.trim());
      if (context.mounted) _aviso(context, '⏸ Empresa suspendida');
    }
    return true;
  } catch (e) {
    if (context.mounted) _aviso(context, '❌ Error: $e', error: true);
    return false;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// HISTORIAL DE PAGOS
// ─────────────────────────────────────────────────────────────────────────────

Future<void> mostrarHistorialPagos(
  BuildContext context, {
  required String empresaId,
  required String nombre,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Pagos — $nombre'),
      content: SizedBox(
        width: 420,
        height: 360,
        child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: CobroMedidaService.pagos(empresaId),
          builder: (ctx, snap) {
            if (snap.hasError) return Text('Error: ${snap.error}');
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final docs = snap.data!.docs;
            if (docs.isEmpty) return const Center(child: Text('Sin pagos registrados'));
            return ListView.separated(
              itemCount: docs.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (_, i) {
                final p = docs[i].data();
                final fecha = (p['fecha'] as Timestamp?)?.toDate();
                final hasta = (p['fecha_fin_nueva'] as Timestamp?)?.toDate();
                final importe = (p['importe'] as num?)?.toDouble() ?? 0;
                return ListTile(
                  dense: true,
                  title: Text('${importe.toStringAsFixed(2)} € · ${p['metodo'] ?? ''}'),
                  subtitle: Text([
                    if (fecha != null) _fmtFecha.format(fecha),
                    if ((p['concepto'] as String?)?.isNotEmpty ?? false) p['concepto'],
                    if (hasta != null) 'hasta ${_fmtFecha.format(hasta)}',
                  ].join(' · ')),
                );
              },
            );
          },
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar'))],
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// ASOCIAR CLIENTE REGISTRADO A UNA EMPRESA
// ─────────────────────────────────────────────────────────────────────────────

/// Busca por correo un perfil ya registrado y lo asocia a la empresa con rol
/// `admin` o `staff` (Cloud Function solo para la plataforma).
Future<void> mostrarDialogAsociarCliente(
  BuildContext context, {
  required String empresaId,
  required String nombre,
}) {
  final correoCtrl = TextEditingController();
  Map<String, dynamic>? perfil;
  String? mensaje;
  var rol = 'admin';
  var cargando = false;

  return showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSt) {
        Future<void> buscar() async {
          setSt(() {
            cargando = true;
            mensaje = null;
            perfil = null;
          });
          try {
            final r = await CobroMedidaService.buscarClientePorCorreo(correoCtrl.text);
            setSt(() {
              perfil = r;
              mensaje = r == null ? 'No hay ningún usuario registrado con ese correo.' : null;
            });
          } catch (e) {
            setSt(() => mensaje = 'Error: $e');
          } finally {
            setSt(() => cargando = false);
          }
        }

        Future<void> asociar() async {
          setSt(() => cargando = true);
          try {
            await CobroMedidaService.asociarClienteAEmpresa(
                uid: perfil!['uid'] as String, empresaId: empresaId, rol: rol);
            if (ctx.mounted) Navigator.pop(ctx);
            if (context.mounted) _aviso(context, '✅ Cliente asociado a $nombre como $rol');
          } catch (e) {
            setSt(() {
              cargando = false;
              mensaje = 'Error: $e';
            });
          }
        }

        return AlertDialog(
          title: Text('Asociar cliente a $nombre'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                controller: correoCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(
                  labelText: 'Correo del cliente registrado',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                      icon: const Icon(Icons.search), onPressed: cargando ? null : buscar),
                ),
                onSubmitted: (_) => buscar(),
              ),
              if (cargando) const Padding(
                padding: EdgeInsets.only(top: 12),
                child: LinearProgressIndicator(),
              ),
              if (mensaje != null) Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(mensaje!, style: const TextStyle(color: Colors.red)),
              ),
              if (perfil != null) ...[
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.person),
                  title: Text('${perfil!['nombre'] ?? '—'}'),
                  subtitle: Text('${perfil!['correo']}\nRol actual: ${perfil!['rol'] ?? '—'}'
                      '${(perfil!['empresaActual'] ?? '').toString().isNotEmpty ? ' · ya tiene empresa' : ''}'),
                  isThreeLine: true,
                ),
                DropdownButtonFormField<String>(
                  value: rol,
                  decoration: const InputDecoration(
                      labelText: 'Rol en la empresa', border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value: 'admin', child: Text('admin (titular)')),
                    DropdownMenuItem(value: 'encargado', child: Text('encargado')),
                    DropdownMenuItem(value: 'staff', child: Text('staff')),
                  ],
                  onChanged: (v) => setSt(() => rol = v ?? rol),
                ),
              ],
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar')),
            if (perfil != null)
              FilledButton(onPressed: cargando ? null : asociar, child: const Text('Asociar')),
          ],
        );
      },
    ),
  );
}
