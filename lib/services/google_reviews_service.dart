import 'package:dio/dio.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

/// Gestión en Firestore de las reseñas (empresas/{id}/valoraciones).
/// No usa Google Places API (eliminada por coste).
class GoogleReviewsService {
  static final GoogleReviewsService _i = GoogleReviewsService._();
  GoogleReviewsService._();

  final Dio _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 15),
    receiveTimeout: const Duration(seconds: 15),
  ));
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  factory GoogleReviewsService() => _i;

  // ── Borrar reseñas de prueba ──────────────────────────────────────────────

  Future<void> borrarResenasDePrueba(String empresaId) async {
    try {
      final col = _db
          .collection('empresas')
          .doc(empresaId)
          .collection('valoraciones');

      final todos = await col.get();
      final batch = _db.batch();
      int borradas = 0;

      final nombresDePrueba = {
        'Laura Martínez', 'Carlos Gómez', 'Ana López',
        'María García Rodríguez', 'Carlos Martínez', 'Ana López Fernández',
        'Pedro Sánchez', 'Sofía Hernández', 'Javier González',
        'Carmen Ruiz', 'Miguel Ángel Torres', 'Elena Morales',
        'Roberto Jiménez', 'Lucía Vega', 'Alejandro Díaz',
        'Isabel Romero', 'Francisco Herrera', 'Marta Delgado',
      };

      for (final doc in todos.docs) {
        final data = doc.data();
        final origen = data['origen'] as String? ?? '';
        final googleTime = data['google_time'];
        final cliente = (data['cliente'] ?? '').toString();

        final esFalsa = origen == 'google' && googleTime == null;
        final esPrueba = nombresDePrueba.contains(cliente);
        final esScript = data['fake'] == true;

        if (esFalsa || esPrueba || esScript) {
          batch.delete(doc.reference);
          borradas++;
        }
      }

      if (borradas > 0) {
        await batch.commit();
        print('🗑️ $borradas reseñas de prueba eliminadas');
      }
    } catch (e) {
      print('❌ Error borrando reseñas de prueba: $e');
    }
  }

  // ── Paginación ────────────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> cargarResenas(
    String empresaId, {
    int limite = 25,
    DocumentSnapshot? cursor,
  }) async {
    Query<Map<String, dynamic>> q = _db
        .collection('empresas')
        .doc(empresaId)
        .collection('valoraciones')
        .orderBy('fecha', descending: true)
        .limit(limite);

    if (cursor != null) q = q.startAfterDocument(cursor);

    final snap = await q.get();
    return snap.docs.map((d) => {'_snap': d, 'id': d.id, ...d.data()}).toList();
  }

  // ── Responder ─────────────────────────────────────────────────────────────

  Future<void> guardarRespuesta({
    required String empresaId,
    required String valoracionId,
    required String respuesta,
  }) async {
    // Leer el documento para saber si es de Google
    final doc = await _db
        .collection('empresas')
        .doc(empresaId)
        .collection('valoraciones')
        .doc(valoracionId)
        .get();

    final esGoogle = doc.exists && (doc.data()?['origen'] as String?) == 'google';

    await _db
        .collection('empresas')
        .doc(empresaId)
        .collection('valoraciones')
        .doc(valoracionId)
        .update({
      'respuesta': respuesta,
      'fecha_respuesta': FieldValue.serverTimestamp(),
      'respuesta_mostrada_web': false,
      // Si es de Google, marcamos como pendiente de subir al script web
      if (esGoogle) 'respuesta_subida_google': false,
    });
  }

  // ── Responder reseña (Business Profile API) ──────────────────────────────

  /// Responde una reseña usando Google Business Profile API.
  /// Requiere accessToken válido (OAuth2).
  /// [reviewName]: Identificador recurso (accounts/X/locations/Y/reviews/Z)
  Future<void> responderResena(
      String reviewName, String respuesta, String accessToken) async {
    try {
      // Endpoint v4: update reply
      final url = 'https://mybusiness.googleapis.com/v4/$reviewName/reply';

      await _dio.put(
        url,
        data: {'comment': respuesta},
        options: Options(
          headers: {
            'Authorization': 'Bearer $accessToken',
            'Content-Type': 'application/json',
          },
        ),
      );
      print('✅ Respuesta enviada a Google: $reviewName');
    } catch (e) {
      print('❌ Error respondiendo reseña: $e');
      rethrow;
    }
  }

  // ── Añadir manual ─────────────────────────────────────────────────────────

  Future<void> anadirValoracionManual({
    required String empresaId,
    required String cliente,
    required int calificacion,
    required String comentario,
  }) async {
    await _db
        .collection('empresas')
        .doc(empresaId)
        .collection('valoraciones')
        .add({
      'cliente': cliente,
      'calificacion': calificacion,
      'comentario': comentario,
      'fecha': FieldValue.serverTimestamp(),
      'origen': 'app',
      'respuesta': null,
    });

    // Actualizar estadísticas
    try {
      final ref = _db
          .collection('empresas')
          .doc(empresaId)
          .collection('estadisticas')
          .doc('resumen');
      final doc = await ref.get();
      final data = doc.data() ?? {};
      final total = (data['total_valoraciones'] as num?)?.toInt() ?? 0;
      final suma  = (data['suma_calificaciones'] as num?)?.toDouble() ?? 0;
      await ref.set({
        'total_valoraciones': total + 1,
        'suma_calificaciones': suma + calificacion,
        'valoracion_promedio': (suma + calificacion) / (total + 1),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (_) {}
  }
}
