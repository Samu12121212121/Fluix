import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../services/contenido_web_service.dart';
import '../../../domain/modelos/seccion_web.dart';
import '../../../core/widgets/fluix_app_bar.dart';

// ═════════════════════════════════════════════════════════════════════════════
// CATEGORÍAS DEL BLOG — crear, renombrar y borrar
// Firestore: empresas/{empresaId}/blog_categorias/{catId}
// La web pinta cada categoría con su nombre y la filtra con ?categoria={slug}.
// ═════════════════════════════════════════════════════════════════════════════

/// Convierte un nombre en un slug de URL: «Ayudas y subvenciones» → «ayudas-y-subvenciones».
String slugCategoriaBlog(String nombre) => nombre
    .toLowerCase()
    .replaceAll(RegExp(r'[áàäâ]'), 'a')
    .replaceAll(RegExp(r'[éèëê]'), 'e')
    .replaceAll(RegExp(r'[íìïî]'), 'i')
    .replaceAll(RegExp(r'[óòöô]'), 'o')
    .replaceAll(RegExp(r'[úùüû]'), 'u')
    .replaceAll('ñ', 'n')
    .replaceAll('ç', 'c')
    .replaceAll(RegExp(r'[^a-z0-9\s-]'), '')
    .trim()
    .replaceAll(RegExp(r'[\s-]+'), '-');

/// Abre el formulario de categoría (nueva si [cat] es null) y la guarda.
/// Devuelve la categoría guardada, con su id, o null si se cancela.
Future<CategoriaBlog?> abrirFormularioCategoriaBlog(
  BuildContext context, {
  required String empresaId,
  required ContenidoWebService svc,
  required List<CategoriaBlog> existentes,
  required Color color,
  CategoriaBlog? cat,
}) {
  final nombreCtrl = TextEditingController(text: cat?.nombre ?? '');
  final slugCtrl = TextEditingController(text: cat?.slug ?? '');
  var slugManual = cat?.slug.isNotEmpty ?? false;
  String? error;
  var guardando = false;

  nombreCtrl.addListener(() {
    if (!slugManual) slugCtrl.text = slugCategoriaBlog(nombreCtrl.text);
  });

  return showModalBottomSheet<CategoriaBlog>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModal) {
        Future<void> guardar() async {
          final nombre = nombreCtrl.text.trim();
          final slug = slugCategoriaBlog(
              slugCtrl.text.trim().isEmpty ? nombre : slugCtrl.text.trim());
          if (nombre.isEmpty || slug.isEmpty) {
            setModal(() => error = 'Escribe un nombre para la categoría.');
            return;
          }
          final repetida = existentes.any((c) =>
              c.id != cat?.id &&
              (c.slug == slug || c.nombre.toLowerCase() == nombre.toLowerCase()));
          if (repetida) {
            setModal(() => error = 'Ya tienes una categoría con ese nombre.');
            return;
          }
          setModal(() {
            guardando = true;
            error = null;
          });
          final nueva = CategoriaBlog(
            id: cat?.id ?? '',
            nombre: nombre,
            slug: slug,
            orden: cat?.orden ?? existentes.length + 1,
          );
          try {
            final id = await svc.guardarCategoria(empresaId, nueva);
            if (ctx.mounted) {
              Navigator.pop(
                  ctx,
                  CategoriaBlog(
                      id: id, nombre: nombre, slug: slug, orden: nueva.orden));
            }
          } catch (e) {
            debugPrint('[blog] Error guardando categoría: $e');
            setModal(() {
              guardando = false;
              error = 'No se ha podido guardar. Revisa la conexión y prueba otra vez.';
            });
          }
        }

        return Padding(
          padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
              left: 20,
              right: 20,
              top: 20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                    color: Colors.grey[300],
                    borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 16),
            Text(cat == null ? 'Nueva categoría' : 'Editar categoría',
                style:
                    const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
            const SizedBox(height: 6),
            Text('Aparecerá en el blog de tu web como un filtro más.',
                style: TextStyle(color: Colors.grey[600], fontSize: 13)),
            const SizedBox(height: 16),
            TextField(
              controller: nombreCtrl,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                  labelText: 'Nombre (p. ej. Normativa, Hostelería…)',
                  border: OutlineInputBorder()),
              onSubmitted: (_) => guardando ? null : guardar(),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: slugCtrl,
              decoration: const InputDecoration(
                  labelText: 'Dirección en la web',
                  helperText: 'Se rellena sola a partir del nombre',
                  border: OutlineInputBorder(),
                  prefixText: 'blog?categoria='),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[a-z0-9\-]')),
              ],
              onChanged: (_) => slugManual = true,
            ),
            if (error != null) ...[
              const SizedBox(height: 10),
              Text(error!, style: const TextStyle(color: Colors.red, fontSize: 13)),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: guardando ? null : guardar,
                style: ElevatedButton.styleFrom(
                    backgroundColor: color,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12))),
                child: Text(cat == null ? 'Crear categoría' : 'Guardar'),
              ),
            ),
          ]),
        );
      },
    ),
  );
}

class PantallaCategoriasBlog extends StatelessWidget {
  final String empresaId;
  final ContenidoWebService svc;
  final Color color;

  const PantallaCategoriasBlog({
    super.key,
    required this.empresaId,
    required this.svc,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<CategoriaBlog>>(
      stream: svc.obtenerCategorias(empresaId),
      builder: (context, snap) {
        final cats = snap.data ?? [];
        return Scaffold(
          backgroundColor: const Color(0xFFF5F7FA),
          appBar: const FluixAppBar(titulo: 'Categorías del blog', showLeading: true),
          floatingActionButton: FloatingActionButton.extended(
            heroTag: 'fab_nueva_cat',
            onPressed: () => abrirFormularioCategoriaBlog(context,
                empresaId: empresaId, svc: svc, existentes: cats, color: color),
            backgroundColor: color,
            foregroundColor: Colors.white,
            icon: const Icon(Icons.add),
            label: const Text('Nueva categoría'),
          ),
          body: _cuerpo(context, snap, cats),
        );
      },
    );
  }

  Widget _cuerpo(BuildContext context, AsyncSnapshot<List<CategoriaBlog>> snap,
      List<CategoriaBlog> cats) {
    if (snap.connectionState == ConnectionState.waiting) {
      return const Center(child: CircularProgressIndicator());
    }
    if (cats.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.category_outlined, size: 56, color: Colors.grey[300]),
              const SizedBox(height: 12),
              Text('Sin categorías',
                  style: TextStyle(color: Colors.grey[600], fontSize: 15)),
              const SizedBox(height: 6),
              Text(
                  'Crea las que quieras (Normativa, Recetas, Novedades…). '
                  'Cada una sale en el blog de tu web como un filtro.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey[500], fontSize: 13)),
            ],
          ),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 100),
      itemCount: cats.length,
      itemBuilder: (ctx, i) {
        final cat = cats[i];
        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 6,
                  offset: const Offset(0, 2))
            ],
          ),
          child: ListTile(
            leading: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Center(
                  child: Text('${i + 1}',
                      style: TextStyle(color: color, fontWeight: FontWeight.bold))),
            ),
            title: Text(cat.nombre,
                style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text('blog?categoria=${cat.slug}',
                style: TextStyle(color: Colors.grey[500], fontSize: 11)),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: Icon(Icons.edit_outlined, color: color, size: 20),
                  tooltip: 'Editar',
                  onPressed: () => abrirFormularioCategoriaBlog(context,
                      empresaId: empresaId,
                      svc: svc,
                      existentes: cats,
                      color: color,
                      cat: cat),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline, color: Colors.red, size: 20),
                  tooltip: 'Eliminar',
                  onPressed: () => _eliminar(context, cat),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _eliminar(BuildContext context, CategoriaBlog cat) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar categoría'),
        content: Text(
            '¿Eliminar "${cat.nombre}"?\n\nNo se puede eliminar si tiene artículos asignados.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await svc.eliminarCategoria(empresaId, cat.id);
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text('$e'.replaceFirst('Exception: ', '')),
                      backgroundColor: Colors.red));
                }
              }
            },
            child: const Text('Eliminar', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }
}
