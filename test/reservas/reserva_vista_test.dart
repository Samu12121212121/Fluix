import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planeag_flutter/features/reservas/modelo/reserva_vista.dart';

// Debe comportarse igual que functions/src/reservas/modelo.ts
void main() {
  test('normaliza estados en cualquier formato', () {
    expect(EstadoReserva.normalizar('CONFIRMADA'), EstadoReserva.confirmada);
    expect(EstadoReserva.normalizar('confirmada'), EstadoReserva.confirmada);
    expect(EstadoReserva.normalizar('ACEPTADA'), EstadoReserva.confirmada);
    expect(EstadoReserva.normalizar('rechazada'), EstadoReserva.cancelada);
    expect(EstadoReserva.normalizar('COMPLETADA'), EstadoReserva.completada);
    expect(EstadoReserva.normalizar('enCurso'), EstadoReserva.enCurso);
    expect(EstadoReserva.normalizar(null), EstadoReserva.pendiente);
    expect(EstadoReserva.normalizar('PENDIENTE'), EstadoReserva.pendiente);
    expect(EstadoReserva.normalizar('noPresento'), EstadoReserva.noAsistio);
  });

  test('deduce el canal de los orígenes antiguos', () {
    expect(CanalReserva.desde('web_widget', null), CanalReserva.web);
    expect(CanalReserva.desde('fluix_b2c', null), CanalReserva.explorar);
    expect(CanalReserva.desde('app_cliente', null), CanalReserva.explorar);
    expect(CanalReserva.desde('tpv_cita', null), CanalReserva.tpv);
    expect(CanalReserva.desde(null, null), CanalReserva.manual);
    expect(CanalReserva.desde('web', 'whatsapp'), CanalReserva.whatsapp);
  });

  test('lee la fecha como Timestamp, texto ISO o fecha + hora', () {
    final d = DateTime(2026, 12, 6, 21, 30);
    expect(ReservaVista.leerFecha({'fecha_hora': Timestamp.fromDate(d)}), d);
    expect(ReservaVista.leerFecha({'fecha_hora': d.toUtc().toIso8601String()}), d);
    expect(ReservaVista.leerFecha({'fecha': '2026-12-06', 'hora': '21:30'}), d);
    expect(ReservaVista.leerFecha({}), isNull);
  });
}
