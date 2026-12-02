import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../core/utils/app_settings.dart';
import '../../../core/widgets/fluix_app_bar.dart';
import '../modelo/reserva_vista.dart';
import '../widgets/detalle_reserva_panel.dart';
import '../widgets/form_reserva.dart';
import '../widgets/paleta_reservas.dart';
import '../widgets/vistas_reservas.dart' show VacioReservas;

/// Detalle de una reserva como pantalla propia (móvil, avisos, bandeja).
/// En el módulo, en ordenador, el mismo contenido se abre en el panel derecho.
/// Se actualiza en tiempo real: si el cliente cancela, se ve al momento.
class DetalleReservaScreen extends StatelessWidget {
  final DocumentReference<Map<String, dynamic>> _ref;
  final Map<String, dynamic> _inicial;
  final String empresaId;

  DetalleReservaScreen({super.key, required DocumentSnapshot doc, required this.empresaId})
      : _ref = doc.reference as DocumentReference<Map<String, dynamic>>,
        _inicial = (doc.data() as Map<String, dynamic>?) ?? {};

  DetalleReservaScreen.deReserva(ReservaVista r, {super.key, required this.empresaId})
      : _ref = r.ref,
        _inicial = r.datos;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _ref.snapshots(),
      builder: (context, snap) => ValueListenableBuilder<bool>(
        valueListenable: AppSettings.darkMode,
        builder: (context, oscuro, _) {
          final p = PaletaReservas.actual;
          final d = snap.data;
          final r = d != null && d.exists
              ? ReservaVista.desdeDoc(d)
              : ReservaVista.desdeMapa(_ref, _inicial);
          final borrada = d != null && !d.exists;
          return Scaffold(
            backgroundColor: p.fondo,
            appBar: FluixAppBar(
              titulo: 'Reserva',
              showLeading: true,
              extraActions: [
                if (!borrada)
                  IconButton(
                    icon: const Icon(Icons.edit_outlined),
                    tooltip: 'Editar reserva',
                    onPressed: () => FormReserva.editar(context, empresaId: empresaId, reserva: r),
                  ),
              ],
            ),
            body: borrada
                ? const VacioReservas(icono: Icons.delete_outline, mensaje: 'Esta reserva ya no existe')
                : Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: Material(
                        color: p.superficie,
                        child: DetalleReservaPanel(reserva: r, empresaId: empresaId),
                      ),
                    ),
                  ),
          );
        },
      ),
    );
  }
}
