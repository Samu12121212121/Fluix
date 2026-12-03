import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../modelo/reserva_vista.dart';

/// Reservas de prueba para ver cómo se comportan el módulo Reservas y la
/// agenda del TPV con mucha carga. Solo para el propietario de la plataforma.
/// Todas llevan `es_prueba: true` para poder borrarlas de golpe.
class ReservasPruebaService {
  ReservasPruebaService({FirebaseFirestore? db}) : _db = db ?? FirebaseFirestore.instance;
  final FirebaseFirestore _db;

  static const _nombres = [
    'Ana Martínez', 'Carlos Ruiz', 'Lucía Fernández', 'Pedro Sánchez', 'Marta Gómez',
    'Javier López', 'Sofía Díaz', 'Daniel Moreno', 'Elena Romero', 'Pablo Navarro',
    'Laura Torres', 'Sergio Gil', 'Carmen Vázquez', 'Diego Ramos', 'Paula Serrano',
    'Andrés Molina', 'Irene Castro', 'Raúl Ortega', 'Nuria Delgado', 'Hugo Rubio',
  ];
  static const _canales = [
    CanalReserva.web, CanalReserva.explorar, CanalReserva.telefono,
    CanalReserva.manual, CanalReserva.tpv, CanalReserva.whatsapp,
  ];

  static String _dos(int n) => n.toString().padLeft(2, '0');

  /// Crea [cantidad] reservas repartidas hoy entre las 9:00 y las 20:30.
  Future<int> generarHoy(String empresaId, {int cantidad = 50}) async {
    final emp = _db.collection('empresas').doc(empresaId);
    final rnd = Random();

    final servSnap = await emp.collection('servicios').where('activo', isEqualTo: true).limit(40).get();
    final servicios = servSnap.docs.map((d) => d.data()..['id'] = d.id).toList();
    // Mismo equipo que muestra la agenda del TPV: «profesionales» + usuarios
    // de la empresa (y «empleados» si no hay ninguno de los anteriores).
    final docs = [
      ...(await emp.collection('profesionales').limit(20).get()).docs,
      ...(await _db.collection('usuarios').where('empresa_id', isEqualTo: empresaId).limit(20).get()).docs,
    ];
    if (docs.isEmpty) docs.addAll((await emp.collection('empleados').limit(20).get()).docs);
    final vistos = <String>{};
    final profesionales = docs
        .where((d) => d.data()['activo'] != false && vistos.add(d.id))
        .map((d) => (id: d.id, nombre: (d.data()['nombre'] ?? 'Profesional').toString()))
        .toList();

    final hoy = DateTime.now();
    final fecha = '${hoy.year}-${_dos(hoy.month)}-${_dos(hoy.day)}';
    var batch = _db.batch();
    for (var i = 0; i < cantidad; i++) {
      final minutos = 9 * 60 + rnd.nextInt(24) * 30; // 9:00 – 20:30
      final hora = '${_dos(minutos ~/ 60)}:${_dos(minutos % 60)}';
      final fh = DateTime(hoy.year, hoy.month, hoy.day, minutos ~/ 60, minutos % 60);
      final serv = servicios.isEmpty ? null : servicios[rnd.nextInt(servicios.length)];
      // ~1 de cada 5 sin profesional (como las de la web o «sin preferencia»)
      final prof = profesionales.isEmpty || rnd.nextInt(5) == 0
          ? null
          : profesionales[rnd.nextInt(profesionales.length)];
      final canal = _canales[rnd.nextInt(_canales.length)];
      final estado = switch (rnd.nextInt(10)) {
        0 || 1 => EstadoReserva.pendiente,
        2 => EstadoReserva.cancelada,
        3 => EstadoReserva.completada,
        _ => EstadoReserva.confirmada,
      };
      final nombre = _nombres[rnd.nextInt(_nombres.length)];
      final duracion = (serv?['duracion_minutos'] ?? serv?['duracion'] ?? [30, 45, 60][rnd.nextInt(3)]) as num;
      final precio = (serv?['precio'] as num?)?.toDouble();

      batch.set(emp.collection('reservas').doc(), {
        'es_prueba': true,
        'estado': estado,
        'canal': canal,
        'origen': canal == CanalReserva.tpv ? 'tpv_peluqueria' : canal,
        'fecha_hora': Timestamp.fromDate(fh),
        'fecha': fecha,
        'hora_inicio': hora,
        'duracion_minutos': duracion.toInt(),
        'nombre_cliente': nombre,
        'cliente_nombre': nombre,
        'telefono_cliente': '600${100000 + rnd.nextInt(899999)}',
        'servicio': serv?['nombre'],
        'servicio_nombre': serv?['nombre'],
        'servicio_id': serv?['id'],
        if (serv != null) 'servicios': [{'nombre': serv['nombre'], 'precio': precio ?? 0}],
        if (precio != null) 'precio': precio,
        'prof_id': prof?.id,
        'profesional_id': prof?.id,
        'nombre_profesional': prof?.nombre,
        'numero_personas': 1,
        'notas': 'Reserva de prueba',
        'fecha_creacion': FieldValue.serverTimestamp(),
      });
      if ((i + 1) % 400 == 0) {
        await batch.commit();
        batch = _db.batch();
      }
    }
    await batch.commit();
    return cantidad;
  }

  /// Borra todas las reservas marcadas como de prueba.
  Future<int> borrar(String empresaId) async {
    final snap = await _db.collection('empresas').doc(empresaId).collection('reservas')
        .where('es_prueba', isEqualTo: true).get();
    var batch = _db.batch();
    var n = 0;
    for (final d in snap.docs) {
      batch.delete(d.reference);
      if (++n % 400 == 0) {
        await batch.commit();
        batch = _db.batch();
      }
    }
    await batch.commit();
    return n;
  }
}
