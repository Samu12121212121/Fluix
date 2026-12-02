import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';

/// Una franja de apertura en minutos desde las 00:00 (fin no incluido).
class FranjaAjuste {
  int ini;
  int fin;
  FranjaAjuste(this.ini, this.fin);

  static String hhmm(int m) => '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
  static int? aMin(Object? s) {
    final p = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch((s ?? '').toString().trim());
    if (p == null) return null;
    return int.parse(p.group(1)!) * 60 + int.parse(p.group(2)!);
  }

  String get texto => '${hhmm(ini)} – ${hhmm(fin)}';
  FranjaAjuste copia() => FranjaAjuste(ini, fin);
}

/// Cierre por días: una fecha suelta (ini == fin) o un intervalo.
class CierreAjuste {
  String ini; // yyyy-MM-dd
  String fin;
  String motivo;
  CierreAjuste(this.ini, this.fin, this.motivo);
}

/// Configuración de reservas del negocio.
///
/// Fuente única: empresas/{id}/configuracion/reservas, que lee el servidor
/// (functions/src/reservas/disponibilidad.ts) para validar reservas y
/// calcular huecos para la web y Explorar. Se replica en config_reservas
/// (Explorar, confirmación) y reservas_web (formularios antiguos).
class AjustesReservas {
  Map<int, List<FranjaAjuste>> horario = {};
  List<CierreAjuste> cierres = [];
  List<int> recurrentes = [];
  Map<String, List<String>> horasFijas = {};
  int slotMin = 30;
  int aforo = 0; // 0 = sin límite
  int antelacionMinHoras = 0;
  int antelacionMaxDias = 0; // 0 = sin límite
  bool requiereConfirmacion = false;
  bool webActiva = true;

  static DocumentReference<Map<String, dynamic>> _doc(String e, String col, String id) =>
      FirebaseFirestore.instance.collection('empresas').doc(e).collection(col).doc(id);

  static Future<AjustesReservas> cargar(String empresaId) async {
    final r = await Future.wait([
      _doc(empresaId, 'configuracion', 'reservas').get(),
      _doc(empresaId, 'config_reservas', 'config').get(),
    ]);
    return AjustesReservas.desde(r[0].data(), r[1].data());
  }

  AjustesReservas();

  factory AjustesReservas.desde(Map<String, dynamic>? d, Map<String, dynamic>? l) {
    final a = AjustesReservas();
    l ??= {};
    if (d == null) {
      // Sin configuración: lunes a viernes de 9:00 a 20:00
      for (var dia = 1; dia <= 5; dia++) {
        a.horario[dia] = [FranjaAjuste(9 * 60, 20 * 60)];
      }
    } else {
      final activos = ((d['dias_activos'] as List?) ?? []).map((e) => (e as num).toInt()).toSet();
      final h = Map<String, dynamic>.from(d['horario'] as Map? ?? {});
      for (final dia in activos) {
        final v = Map<String, dynamic>.from(h['$dia'] as Map? ?? {});
        final tramos = (v['franjas'] as List?)?.isNotEmpty == true
            ? (v['franjas'] as List).map((t) => Map<String, dynamic>.from(t as Map)).toList()
            : [{'inicio': v['apertura'] ?? '09:00', 'fin': v['cierre'] ?? '20:00'}];
        final lista = <FranjaAjuste>[];
        for (final t in tramos) {
          final ini = FranjaAjuste.aMin(t['inicio']);
          final fin = FranjaAjuste.aMin(t['fin']);
          if (ini != null && fin != null && fin > ini) lista.add(FranjaAjuste(ini, fin));
        }
        if (lista.isNotEmpty) a.horario[dia] = lista;
      }
      final motivos = Map<String, dynamic>.from(d['motivos_cierre'] as Map? ?? {});
      for (final f in (d['dias_cerrados'] as List?) ?? []) {
        a.cierres.add(CierreAjuste('$f', '$f', (motivos['$f'] ?? '').toString()));
      }
      for (final i in (d['intervalos_cerrados'] as List?) ?? []) {
        final m = Map<String, dynamic>.from(i as Map);
        a.cierres.add(CierreAjuste('${m['inicio']}', '${m['fin']}', (m['motivo'] ?? '').toString()));
      }
      a.recurrentes = ((d['dias_recurrentes_cerrados'] as List?) ?? []).map((e) => (e as num).toInt()).toList();
      a.horasFijas = Map<String, dynamic>.from(d['horarios_reserva'] as Map? ?? {})
          .map((k, v) => MapEntry(k, List<String>.from(v as List)))
        ..removeWhere((_, v) => v.isEmpty);
      a.slotMin = (d['duracion_slot_minutos'] as num?)?.toInt() ?? 30;
      a.webActiva = d['activo'] != false;
      a.aforo = ((l['capacidad_maxima'] ?? d['aforo_maximo_por_franja']) as num?)?.toInt() ?? 0;
    }
    a.antelacionMinHoras = ((d?['antelacion_min_horas'] ?? l['antelacion_min_horas']) as num?)?.toInt() ?? 0;
    a.antelacionMaxDias = ((d?['antelacion_max_dias'] ?? l['antelacion_max_dias']) as num?)?.toInt() ?? 0;
    a.requiereConfirmacion = l['requiere_confirmacion'] == true;
    a.cierres.sort((x, y) => x.ini.compareTo(y.ini));
    return a;
  }

  AjustesReservas copia() => AjustesReservas.desde(_mapaPrincipal(), _mapaLegado());

  /// Huella para saber si hay cambios sin guardar.
  String get huella => jsonEncode([_mapaPrincipal(), _mapaLegado()]);

  List<int> get diasActivos => (horario.keys.where((d) => horario[d]!.isNotEmpty).toList()..sort());

  Map<String, dynamic> _mapaPrincipal() {
    final fechas = cierres.where((c) => c.ini == c.fin).toList();
    final intervalos = cierres.where((c) => c.ini != c.fin).toList();
    return {
      'dias_activos': diasActivos,
      'horario': {
        for (final d in diasActivos)
          '$d': {
            'apertura': FranjaAjuste.hhmm(horario[d]!.first.ini),
            'cierre': FranjaAjuste.hhmm(horario[d]!.last.fin),
            'franjas': [
              for (final f in horario[d]!) {'inicio': FranjaAjuste.hhmm(f.ini), 'fin': FranjaAjuste.hhmm(f.fin)},
            ],
          },
      },
      'dias_cerrados': [for (final c in fechas) c.ini],
      'motivos_cierre': {for (final c in fechas) if (c.motivo.isNotEmpty) c.ini: c.motivo},
      'intervalos_cerrados': [
        for (final c in intervalos) {'inicio': c.ini, 'fin': c.fin, 'motivo': c.motivo},
      ],
      'dias_recurrentes_cerrados': recurrentes,
      'horarios_reserva': horasFijas,
      'duracion_slot_minutos': slotMin,
      'aforo_maximo_por_franja': aforo,
      'antelacion_min_horas': antelacionMinHoras,
      'antelacion_max_dias': antelacionMaxDias,
      'activo': webActiva,
    };
  }

  Map<String, dynamic> _mapaLegado() => {
        'requiere_confirmacion': requiereConfirmacion,
        'antelacion_min_horas': antelacionMinHoras,
        'antelacion_max_dias': antelacionMaxDias == 0 ? 365 : antelacionMaxDias,
        'capacidad_maxima': aforo,
      };

  Future<void> guardar(String empresaId) async {
    final principal = _mapaPrincipal();
    final batch = FirebaseFirestore.instance.batch();
    batch.set(_doc(empresaId, 'configuracion', 'reservas'),
        {...principal, 'actualizado': FieldValue.serverTimestamp()}, SetOptions(merge: true));
    // Explorar (respaldo local) y modo de confirmación
    batch.set(_doc(empresaId, 'config_reservas', 'config'), {
      ..._mapaLegado(),
      if (aforo == 0) 'capacidad_maxima': FieldValue.delete(),
      'dias_disponibles': diasActivos,
      'franjas_horarias': [
        if (diasActivos.isNotEmpty)
          for (final f in horario[diasActivos.first]!)
            {'inicio': FranjaAjuste.hhmm(f.ini), 'fin': FranjaAjuste.hhmm(f.fin), 'intervalo': slotMin},
      ],
    }, SetOptions(merge: true));
    // Formularios web antiguos que leen reservas_web
    batch.set(_doc(empresaId, 'configuracion', 'reservas_web'), {
      'activo': webActiva,
      'aforo_maximo_por_franja': aforo,
      'dias_activos': principal['dias_activos'],
      'fechas_bloqueadas': principal['dias_cerrados'],
      'motivos_cierre': principal['motivos_cierre'],
      'dias_recurrentes_cerrados': recurrentes,
      'intervalos_cerrados': principal['intervalos_cerrados'],
      'duracion_slot_minutos': slotMin,
      'horario_por_dia': principal['horario'],
      'horarios_reserva_por_dia': horasFijas,
      'actualizado': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    await batch.commit();
  }

  static const nombresDia = ['', 'Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado', 'Domingo'];
  static const inicialDia = ['', 'L', 'M', 'X', 'J', 'V', 'S', 'D'];

  /// Resumen en una línea: «Abierto L–V · 09:00–14:00, 17:00–20:00 · …».
  String get resumen {
    final dias = diasActivos;
    if (dias.isEmpty) return 'Cerrado todos los días · no se aceptan reservas';
    final partes = <String>[];
    final consecutivos = dias.length > 2 && dias.last - dias.first == dias.length - 1;
    partes.add(consecutivos
        ? 'Abierto ${inicialDia[dias.first]}–${inicialDia[dias.last]}'
        : 'Abierto ${dias.map((d) => inicialDia[d]).join(', ')}');
    partes.add(horario[dias.first]!.map((f) => f.texto.replaceAll(' ', '')).join(', '));
    partes.add(requiereConfirmacion ? 'Confirmación manual' : 'Confirmación automática');
    partes.add(aforo == 0 ? 'Sin límite de plazas' : '$aforo a la vez');
    return partes.join(' · ');
  }
}
