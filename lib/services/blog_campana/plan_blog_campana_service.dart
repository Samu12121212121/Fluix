import 'package:cloud_firestore/cloud_firestore.dart';

import '../datos_demo_web_service.dart';
import 'articulo_campana.dart';
import 'articulos_semana1.dart';
import 'articulos_semana2.dart';
import 'articulos_semana2b.dart';
import 'articulos_semana3.dart';
import 'articulos_semana4.dart';

/// Resultado de cargar el calendario en el blog.
class ResultadoCampana {
  final int programados;
  final int publicadosYa;
  final int existentes;
  final DateTime? proximo;
  const ResultadoCampana(this.programados, this.publicadosYa, this.existentes, this.proximo);
}

/// Carga los artículos del calendario de blog en `empresas/{id}/blog`.
///
/// - Cada artículo queda en estado `programado` con `fecha_publicacion` como
///   Timestamp: las Cloud Functions `publicarPostsProgramados` y
///   `publicarBlogsProgramados` lo publican solas cuando llega su hora.
/// - Si su hora ya pasó, se publica al momento.
/// - Si el artículo ya existe (por ejemplo, porque lo has editado), no se toca.
class PlanBlogCampanaService {
  static const campana = 'blog-diciembre-2026';

  final FirebaseFirestore _db;
  PlanBlogCampanaService({FirebaseFirestore? db}) : _db = db ?? FirebaseFirestore.instance;

  /// Todos los artículos escritos hasta ahora, en orden de publicación.
  static List<ArticuloCampana> get articulos => [
        ...articulosSemana1,
        ...articulosSemana2,
        ...articulosSemana2b,
        ...articulosSemana3,
        ...articulosSemana4,
      ]
    ..sort((a, b) => a.fechaUtc.compareTo(b.fechaUtc));

  CollectionReference<Map<String, dynamic>> _blog(String empresaId) =>
      _db.collection('empresas').doc(empresaId).collection('blog');

  static String docId(ArticuloCampana a) =>
      'campana_${a.numero.toString().padLeft(2, '0')}_${a.slug}';

  Future<ResultadoCampana> programar(String empresaId) async {
    final ahora = DateTime.now().toUtc();
    final col = _blog(empresaId);
    final batch = _db.batch();
    var programados = 0, publicados = 0, existentes = 0;
    DateTime? proximo;

    for (final a in articulos) {
      final ref = col.doc(docId(a));
      if ((await ref.get()).exists) {
        existentes++;
        continue;
      }
      final pasada = !a.fechaUtc.isAfter(ahora);
      final fecha = pasada ? ahora : a.fechaUtc;
      batch.set(ref, {
        'titulo': a.titulo,
        'slug': a.slug,
        'resumen': a.resumen,
        'contenido': DatosDemoWebService.markdownDesdeHtml(a.html),
        'contenido_html': a.html,
        'imagen_url': a.imagenUrl,
        'imagenes': <String>[],
        'estado': pasada ? 'publicado' : 'programado',
        'publicada': pasada,
        'fecha_publicacion': Timestamp.fromDate(fecha),
        'etiquetas': a.etiquetas,
        'autor': 'Equipo Fluix',
        'categoria_id': '',
        'seo': {
          'meta_title': a.titulo,
          'meta_description': a.resumen,
          'keywords': a.keywords,
        },
        'eliminado': false,
        'destacado': false,
        'visitas': 0,
        'tipo': 'articulo',
        'campana': campana,
        'campana_numero': a.numero,
        'fecha_creacion': FieldValue.serverTimestamp(),
        'fecha_actualizacion': FieldValue.serverTimestamp(),
      });
      if (pasada) {
        publicados++;
      } else {
        programados++;
        if (proximo == null || a.fechaUtc.isBefore(proximo)) proximo = a.fechaUtc;
      }
    }
    await batch.commit();
    return ResultadoCampana(programados, publicados, existentes, proximo?.toLocal());
  }

  /// Quita del blog los artículos de la campaña que aún no se han publicado.
  /// Los ya publicados se quedan.
  Future<int> cancelarPendientes(String empresaId) async {
    final snap = await _blog(empresaId).where('campana', isEqualTo: campana).get();
    final batch = _db.batch();
    var n = 0;
    for (final d in snap.docs) {
      if (d.data()['estado'] == 'programado') {
        batch.delete(d.reference);
        n++;
      }
    }
    if (n > 0) await batch.commit();
    return n;
  }
}
