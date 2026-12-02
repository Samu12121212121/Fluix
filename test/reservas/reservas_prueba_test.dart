import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planeag_flutter/features/reservas/modelo/reserva_vista.dart';
import 'package:planeag_flutter/features/reservas/servicios/reservas_prueba_service.dart';

void main() {
  test('crea 50 reservas de hoy legibles y las borra', () async {
    final db = FakeFirebaseFirestore();
    final emp = db.collection('empresas').doc('demo');
    await emp.collection('servicios').add({'nombre': 'Corte', 'precio': 20, 'duracion': 30, 'activo': true});
    await emp.collection('empleados').doc('p1').set({'nombre': 'Laura', 'activo': true});
    final svc = ReservasPruebaService(db: db);

    expect(await svc.generarHoy('demo'), 50);
    final docs = (await emp.collection('reservas').get()).docs;
    expect(docs, hasLength(50));
    final hoy = DateTime.now();
    for (final d in docs) {
      final r = ReservaVista.desdeDoc(d);
      expect(r.fechaHora!.day, hoy.day);
      expect(r.fechaHora!.hour, inInclusiveRange(9, 20));
      expect(d.data()['fecha'], isA<String>());
    }

    expect(await svc.borrar('demo'), 50);
    expect((await emp.collection('reservas').get()).docs, isEmpty);
  });
}
