import 'package:flutter/material.dart';
import '../../../../domain/modelos/seccion_web.dart';

// ═════════════════════════════════════════════════════════════════════════════
// Piezas del panel «Configurar artículo» del editor del blog: revisión antes
// de publicar, SEO con vista de Google, preguntas frecuentes y fecha + hora.
// ═════════════════════════════════════════════════════════════════════════════

enum NivelRevision { ok, aviso, error }

class PuntoRevision {
  final NivelRevision nivel;
  final String texto;
  const PuntoRevision(this.nivel, this.texto);
}

/// Revisión del artículo. Solo los errores impiden guardar (título y slug).
List<PuntoRevision> revisarArticulo({
  required String titulo,
  required String slug,
  required bool slugLibre,
  required String resumen,
  required String categoriaId,
  required String metaTitulo,
  required String metaDescripcion,
  required bool tieneImagen,
  required String imagenAlt,
  required int palabras,
  required int secciones,
}) {
  NivelRevision n(bool ok, [bool grave = false]) =>
      ok ? NivelRevision.ok : (grave ? NivelRevision.error : NivelRevision.aviso);
  final t = titulo.trim().length;
  final md = metaDescripcion.trim().length;
  final mt = metaTitulo.trim().length;
  return [
    PuntoRevision(n(t > 0 && t <= 70, t == 0),
        t == 0 ? 'Falta el título' : 'Título: $t caracteres (mejor 70 o menos)'),
    PuntoRevision(
        n(slug.isNotEmpty && slugLibre, true),
        slug.isEmpty
            ? 'Falta la dirección (slug)'
            : slugLibre
                ? 'Dirección: /blog?post=$slug'
                : 'Ya hay otro artículo con la dirección «$slug»'),
    PuntoRevision(n(resumen.trim().isNotEmpty && resumen.length <= 220),
        resumen.trim().isEmpty ? 'Falta el resumen (sale en la tarjeta del blog)' : 'Resumen: ${resumen.length} caracteres'),
    PuntoRevision(n(categoriaId.isNotEmpty), categoriaId.isEmpty ? 'Sin categoría' : 'Categoría asignada'),
    PuntoRevision(n(mt > 0 && mt <= 60),
        mt == 0 ? 'Falta el título para Google (se usará el del artículo)' : 'Título para Google: $mt (máx. 60)'),
    PuntoRevision(n(md >= 120 && md <= 160),
        md == 0 ? 'Falta la descripción para Google' : 'Descripción para Google: $md (entre 120 y 160)'),
    PuntoRevision(n(tieneImagen), tieneImagen ? 'Imagen destacada puesta' : 'Sin imagen destacada'),
    if (tieneImagen)
      PuntoRevision(n(imagenAlt.trim().isNotEmpty),
          imagenAlt.trim().isEmpty ? 'Falta describir la imagen (texto alternativo)' : 'Imagen descrita'),
    PuntoRevision(n(palabras >= 300), 'Contenido: $palabras palabras'),
    PuntoRevision(n(secciones > 0),
        secciones > 0 ? '$secciones apartados con título' : 'Sin apartados: usa «Título 2» para dividir el texto'),
  ];
}

class RevisionArticulo extends StatelessWidget {
  final List<PuntoRevision> puntos;
  const RevisionArticulo({super.key, required this.puntos});

  @override
  Widget build(BuildContext context) {
    final avisos = puntos.where((p) => p.nivel != NivelRevision.ok).length;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: avisos == 0 ? const Color(0xFFF0FDF4) : const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: avisos == 0 ? const Color(0xFF86EFAC) : const Color(0xFFFCD34D)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(avisos == 0 ? 'Todo listo para publicar' : 'Revisión: $avisos cosa${avisos == 1 ? '' : 's'} por mejorar',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        for (final p in puntos)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(
                switch (p.nivel) {
                  NivelRevision.ok => Icons.check_circle_rounded,
                  NivelRevision.aviso => Icons.error_outline_rounded,
                  NivelRevision.error => Icons.cancel_rounded,
                },
                size: 16,
                color: switch (p.nivel) {
                  NivelRevision.ok => const Color(0xFF16A34A),
                  NivelRevision.aviso => const Color(0xFFD97706),
                  NivelRevision.error => const Color(0xFFDC2626),
                },
              ),
              const SizedBox(width: 6),
              Expanded(child: Text(p.texto, style: const TextStyle(fontSize: 12.5, height: 1.3))),
            ]),
          ),
      ]),
    );
  }
}

/// Contador «n/máx» que se pone naranja si se pasa o se queda corto.
Widget contadorCaracteres(int n, {int? min, required int max}) {
  final ok = n <= max && (min == null || n >= min);
  return Text(min == null ? '$n/$max' : '$n (entre $min y $max)',
      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600,
          color: n == 0 ? const Color(0xFF9CA3AF) : ok ? const Color(0xFF16A34A) : const Color(0xFFD97706)));
}

/// Así se verá el artículo en los resultados de Google.
class VistaGoogle extends StatelessWidget {
  final String titulo, descripcion, slug;
  const VistaGoogle({super.key, required this.titulo, required this.descripcion, required this.slug});

  @override
  Widget build(BuildContext context) {
    String corta(String t, int n) => t.length <= n ? t : '${t.substring(0, n - 1).trimRight()}…';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Vista en Google', style: TextStyle(fontSize: 10.5, color: Colors.grey[500], letterSpacing: .3)),
        const SizedBox(height: 6),
        Text('…/blog?post=${slug.isEmpty ? 'direccion-del-articulo' : slug}',
            maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: Color(0xFF4D5156))),
        const SizedBox(height: 2),
        Text(titulo.isEmpty ? 'Título del artículo' : corta(titulo, 60),
            style: const TextStyle(fontSize: 17, color: Color(0xFF1A0DAB), height: 1.3)),
        const SizedBox(height: 2),
        Text(descripcion.isEmpty ? 'Escribe la descripción para Google.' : corta(descripcion, 160),
            style: const TextStyle(fontSize: 13, color: Color(0xFF4D5156), height: 1.4)),
      ]),
    );
  }
}

/// Lista editable de preguntas frecuentes.
class EditorFaq extends StatelessWidget {
  final List<PreguntaBlog> faq;
  final ValueChanged<List<PreguntaBlog>> onChanged;
  final Color color;
  const EditorFaq({super.key, required this.faq, required this.onChanged, required this.color});

  Future<void> _editar(BuildContext context, [int? i]) async {
    final p = i == null ? null : faq[i];
    final pc = TextEditingController(text: p?.pregunta ?? '');
    final rc = TextEditingController(text: p?.respuesta ?? '');
    final res = await showDialog<PreguntaBlog>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(p == null ? 'Nueva pregunta' : 'Editar pregunta'),
        content: SizedBox(
          width: 480,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: pc,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Pregunta', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: rc,
              minLines: 3,
              maxLines: 6,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Respuesta', border: OutlineInputBorder()),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: color),
            onPressed: () => Navigator.pop(ctx, PreguntaBlog(pregunta: pc.text, respuesta: rc.text)),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    pc.dispose();
    rc.dispose();
    if (res == null || !res.valida) return;
    final nueva = [...faq];
    if (i == null) {
      nueva.add(res);
    } else {
      nueva[i] = res;
    }
    onChanged(nueva);
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Google las puede mostrar debajo del resultado. Pon también la sección «Preguntas frecuentes» en el texto.',
          style: TextStyle(fontSize: 11.5, color: Colors.grey[600], height: 1.35)),
      const SizedBox(height: 8),
      for (var i = 0; i < faq.length; i++)
        Container(
          margin: const EdgeInsets.only(bottom: 6),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFFE5E7EB)),
          ),
          child: ListTile(
            dense: true,
            title: Text(faq[i].pregunta, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text(faq[i].respuesta, maxLines: 2, overflow: TextOverflow.ellipsis),
            onTap: () => _editar(context, i),
            trailing: IconButton(
              tooltip: 'Quitar',
              icon: const Icon(Icons.close_rounded, size: 18),
              onPressed: () => onChanged([...faq]..removeAt(i)),
            ),
          ),
        ),
      TextButton.icon(
        onPressed: () => _editar(context),
        icon: Icon(Icons.add_rounded, color: color),
        label: Text('Añadir pregunta', style: TextStyle(color: color)),
      ),
    ]);
  }
}

/// Pide fecha y hora. Con [futura] no deja elegir un momento ya pasado.
Future<DateTime?> elegirFechaHora(BuildContext context, DateTime inicial,
    {bool futura = false, String? titulo}) async {
  final ahora = DateTime.now();
  final base = futura && !inicial.isAfter(ahora) ? ahora.add(const Duration(hours: 1)) : inicial;
  final d = await showDatePicker(
    context: context,
    initialDate: base,
    firstDate: futura ? DateTime(ahora.year, ahora.month, ahora.day) : DateTime(2015),
    lastDate: DateTime(ahora.year + 3, 12, 31),
    helpText: titulo,
  );
  if (d == null || !context.mounted) return null;
  final h = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(base),
    helpText: 'Hora',
  );
  if (h == null) return null;
  final r = DateTime(d.year, d.month, d.day, h.hour, h.minute);
  if (futura && !r.isAfter(DateTime.now())) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Elige un momento futuro para programar.'), behavior: SnackBarBehavior.floating));
    }
    return null;
  }
  return r;
}

String fechaHoraLegible(DateTime d) {
  const meses = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto',
      'septiembre', 'octubre', 'noviembre', 'diciembre'];
  String dos(int n) => n.toString().padLeft(2, '0');
  return '${d.day} de ${meses[d.month - 1]} de ${d.year}, ${dos(d.hour)}:${dos(d.minute)}';
}
