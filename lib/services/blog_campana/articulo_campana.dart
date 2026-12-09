/// Un artículo del calendario de blog de Fluix (campaña de diciembre de 2026).
///
/// La fecha y la hora son de la península (Europe/Madrid); [fechaUtc] las pasa
/// a UTC para guardarlas como Timestamp, que es lo que comparan los
/// programadores de publicación en Cloud Functions.
class ArticuloCampana {
  final int numero;
  final int anio, mes, dia, hora, minuto;
  final String titulo;
  final String slug;
  final String resumen;
  final List<String> keywords;
  final List<String> etiquetas;
  final String html;
  final String? imagen; // id de foto de Unsplash, opcional

  const ArticuloCampana({
    required this.numero,
    required this.anio,
    required this.mes,
    required this.dia,
    required this.hora,
    this.minuto = 0,
    required this.titulo,
    required this.slug,
    required this.resumen,
    required this.keywords,
    required this.etiquetas,
    required this.html,
    this.imagen,
  });

  /// Hora de Madrid → UTC. Horario de verano: del último domingo de marzo
  /// (02:00) al último domingo de octubre (03:00).
  DateTime get fechaUtc {
    final local = DateTime.utc(anio, mes, dia, hora, minuto);
    final inicioVerano = _ultimoDomingo(anio, 3).add(const Duration(hours: 2));
    final finVerano = _ultimoDomingo(anio, 10).add(const Duration(hours: 3));
    final verano = !local.isBefore(inicioVerano) && local.isBefore(finVerano);
    return local.subtract(Duration(hours: verano ? 2 : 1));
  }

  static DateTime _ultimoDomingo(int anio, int mes) {
    var d = DateTime.utc(anio, mes + 1, 0); // último día del mes
    while (d.weekday != DateTime.sunday) {
      d = d.subtract(const Duration(days: 1));
    }
    return d;
  }

  String? get imagenUrl => imagen == null
      ? null
      : 'https://images.unsplash.com/photo-$imagen?w=1200&q=80&auto=format&fit=crop';
}

/// Bloque final común: «Esto en Fluix se hace así», con un único enlace de venta.
String cierreFluix(String texto, String enlace, String textoEnlace) =>
    '<h2>Esto en Fluix se hace así</h2><p>$texto</p>'
    '<p><a href="https://fluixtech.com$enlace">$textoEnlace</a></p>';
