import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../modelo/reserva_vista.dart';
import '../pantallas/configuracion_reservas_screen.dart';
import '../pantallas/modulo_reservas_screen.dart';

/// Sección «Reservas» dentro del módulo Web. Las reservas ya no se gestionan
/// aquí: se ven todas juntas (web, Explorar, WhatsApp, teléfono…) en el
/// módulo Reservas. Aquí solo queda el acceso y la configuración del formulario.
class AccesoReservasWeb extends StatelessWidget {
  final String empresaId;
  final Color color;
  const AccesoReservasWeb({super.key, required this.empresaId, this.color = const Color(0xFF3B82F6)});

  /// Pendientes en cualquier formato de estado (hasta la migración).
  static Stream<int> pendientes(String empresaId) => FirebaseFirestore.instance
      .collection('empresas').doc(empresaId).collection('reservas')
      .where('estado', whereIn: const ['pendiente', 'PENDIENTE'])
      .snapshots()
      .map((s) => s.docs.length);

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.all(20), children: [
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.event_available, color: color, size: 28),
            const SizedBox(width: 12),
            const Expanded(
              child: Text('Las reservas se gestionan en el módulo Reservas',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            ),
          ]),
          const SizedBox(height: 10),
          Text(
            'Allí verás juntas las reservas que llegan por tu web, por la app Explorar, '
            'por WhatsApp o por teléfono, con un filtro por canal.',
            style: TextStyle(color: Colors.grey[700], height: 1.4),
          ),
          const SizedBox(height: 16),
          StreamBuilder<int>(
            stream: pendientes(empresaId),
            builder: (_, s) {
              final n = s.data ?? 0;
              if (n == 0) return const SizedBox.shrink();
              final c = EstadoReserva.color(EstadoReserva.pendiente);
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(n == 1 ? '1 reserva espera confirmación' : '$n reservas esperan confirmación',
                    style: TextStyle(color: c, fontWeight: FontWeight.w700)),
              );
            },
          ),
          Wrap(spacing: 10, runSpacing: 10, children: [
            FilledButton.icon(
              onPressed: () => Navigator.push(context, MaterialPageRoute(
                builder: (_) => ModuloReservasScreen(empresaId: empresaId, canalInicial: CanalReserva.web),
              )),
              icon: const Icon(Icons.open_in_new, size: 18),
              label: const Text('Ver reservas de la web'),
              style: FilledButton.styleFrom(backgroundColor: color),
            ),
            OutlinedButton.icon(
              onPressed: () => Navigator.push(context, MaterialPageRoute(
                builder: (_) => ConfiguracionReservasScreen(empresaId: empresaId),
              )),
              icon: const Icon(Icons.tune, size: 18),
              label: const Text('Configurar reservas'),
            ),
          ]),
        ]),
      ),
    ]);
  }
}
