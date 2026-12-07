import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

// ═════════════════════════════════════════════════════════════════════════════
// CATÁLOGO DINÁMICO — los campos los define la web del cliente
//
// La CF detectarEsquemaWeb lee la web (data-fluix-catalogo="id" + plantilla con
// data-fluix-campo) y guarda los campos en config_web/esquema_catalogos. Aquí se
// lista el catálogo y el formulario se monta con esos campos. Cada producto es
// un doc de catalogo_web con `catalogo_id`, y cada campo se guarda con su clave:
// el SDK lo pinta en el hueco data-fluix-campo del mismo nombre.
// ═════════════════════════════════════════════════════════════════════════════

/// Campo de un catálogo tal y como lo detectó el servidor.
class CampoCatalogo {
  final String clave;
  final String etiqueta;
  final String tipo; // texto | texto_largo | numero | precio | imagen | enlace | si_no | opciones
  final List<String> opciones;

  const CampoCatalogo(this.clave, this.etiqueta, this.tipo, [this.opciones = const []]);

  factory CampoCatalogo.fromMap(Map<String, dynamic> m) => CampoCatalogo(
        m['clave'] as String? ?? '',
        m['etiqueta'] as String? ?? (m['clave'] as String? ?? ''),
        m['tipo'] as String? ?? 'texto',
        List<String>.from(m['opciones'] as List? ?? const []),
      );
}

CollectionReference<Map<String, dynamic>> _items(String empresaId) =>
    FirebaseFirestore.instance.collection('empresas').doc(empresaId).collection('catalogo_web');

bool _esDelCatalogo(Map<String, dynamic> d, String catalogoId) =>
    ((d['catalogo_id'] as String?) ?? 'general') == catalogoId;

/// Escanea la web de la empresa en el servidor. Devuelve cuántos catálogos encontró.
Future<int> escanearCatalogosWeb(String empresaId) async {
  final r = await FirebaseFunctions.instanceFor(region: 'europe-west1')
      .httpsCallable('detectarEsquemaWeb', options: HttpsCallableOptions(timeout: const Duration(seconds: 130)))
      .call({'empresaId': empresaId});
  return ((r.data as Map?)?['catalogos'] as List?)?.length ?? 0;
}

class TabCatalogoDinamico extends StatelessWidget {
  final String empresaId;
  final String catalogoId;
  final String nombre;
  final Color color;

  const TabCatalogoDinamico({
    super.key,
    required this.empresaId,
    required this.catalogoId,
    required this.nombre,
    required this.color,
  });

  /// Productos visibles del catálogo (para la tarjeta del módulo Web).
  static Stream<int> visibles(String empresaId, String catalogoId) =>
      _items(empresaId).snapshots().map((s) => s.docs
          .where((d) => _esDelCatalogo(d.data(), catalogoId) && d.data()['activo'] != false)
          .length);

  Stream<List<CampoCatalogo>> get _campos => FirebaseFirestore.instance
      .collection('empresas').doc(empresaId)
      .collection('config_web').doc('esquema_catalogos')
      .snapshots()
      .map((s) {
        final cats = (s.data()?['catalogos'] as List?) ?? const [];
        for (final c in cats) {
          final m = Map<String, dynamic>.from(c as Map);
          if (m['id'] == catalogoId) {
            return (m['campos'] as List? ?? const [])
                .map((x) => CampoCatalogo.fromMap(Map<String, dynamic>.from(x as Map)))
                .where((x) => x.clave.isNotEmpty)
                .toList();
          }
        }
        return <CampoCatalogo>[];
      });

  Future<void> _reescanear(BuildContext context) async {
    final msg = ScaffoldMessenger.of(context);
    msg.showSnackBar(const SnackBar(content: Text('Leyendo la web…')));
    try {
      final n = await escanearCatalogosWeb(empresaId);
      msg.showSnackBar(SnackBar(content: Text('Web revisada: $n catálogo${n == 1 ? '' : 's'} encontrado${n == 1 ? '' : 's'}')));
    } on FirebaseFunctionsException catch (e) {
      msg.showSnackBar(SnackBar(content: Text(e.message ?? e.code), backgroundColor: Colors.red));
    } catch (e) {
      msg.showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
    }
  }

  void _abrirEditor(BuildContext context, List<CampoCatalogo> campos, Map<String, dynamic>? item, int total) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => _EditorItem(
        empresaId: empresaId, catalogoId: catalogoId, campos: campos,
        item: item, ordenNuevo: total, color: color),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<CampoCatalogo>>(
      stream: _campos,
      builder: (context, sCampos) {
        final campos = sCampos.data ?? const <CampoCatalogo>[];
        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _items(empresaId).snapshots(),
          builder: (context, sItems) {
            final items = (sItems.data?.docs ?? [])
                .where((d) => _esDelCatalogo(d.data(), catalogoId))
                .map((d) => {'id': d.id, ...d.data()})
                .toList()
              ..sort((a, b) => ((a['orden'] as num?) ?? 9999).compareTo((b['orden'] as num?) ?? 9999));
            return Scaffold(
              backgroundColor: Colors.transparent,
              floatingActionButton: campos.isEmpty
                  ? null
                  : FloatingActionButton.extended(
                      backgroundColor: color,
                      foregroundColor: Colors.white,
                      onPressed: () => _abrirEditor(context, campos, null, items.length),
                      icon: const Icon(Icons.add),
                      label: const Text('Añadir'),
                    ),
              body: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                children: [
                  Row(children: [
                    Expanded(
                      child: Text(
                        '${items.length} producto${items.length == 1 ? '' : 's'} · '
                        '${campos.length} campo${campos.length == 1 ? '' : 's'} detectado${campos.length == 1 ? '' : 's'} en la web',
                        style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => _reescanear(context),
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Volver a leer la web'),
                    ),
                  ]),
                  const SizedBox(height: 8),
                  if (campos.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'No se han encontrado los campos de este catálogo en la web. '
                        'Comprueba que la web tiene data-fluix-catalogo y su plantilla con data-fluix-campo, '
                        'y pulsa «Volver a leer la web».',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Color(0xFF64748B)),
                      ),
                    )
                  else if (items.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('Todavía no hay productos. Pulsa «Añadir».',
                          textAlign: TextAlign.center, style: TextStyle(color: Color(0xFF64748B))),
                    ),
                  for (final it in items)
                    _TarjetaItem(
                      item: it, campos: campos, color: color,
                      onTap: () => _abrirEditor(context, campos, it, items.length),
                      onVisible: (v) => _items(empresaId).doc(it['id'] as String).update({'activo': v}),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _TarjetaItem extends StatelessWidget {
  final Map<String, dynamic> item;
  final List<CampoCatalogo> campos;
  final Color color;
  final VoidCallback onTap;
  final ValueChanged<bool> onVisible;

  const _TarjetaItem({
    required this.item, required this.campos, required this.color,
    required this.onTap, required this.onVisible,
  });

  @override
  Widget build(BuildContext context) {
    final img = campos.where((c) => c.tipo == 'imagen')
        .map((c) => item[c.clave] as String? ?? '').firstWhere((u) => u.isNotEmpty, orElse: () => '');
    // Resumen: los 3 primeros campos con valor (sin nombre ni imágenes)
    final resumen = campos
        .where((c) => c.clave != 'nombre' && c.tipo != 'imagen' && c.tipo != 'texto_largo')
        .map((c) => (c, item[c.clave]))
        .where((e) => e.$2 != null && e.$2.toString().isNotEmpty)
        .take(3)
        .map((e) => '${e.$1.etiqueta}: ${e.$2 is bool ? (e.$2 == true ? 'Sí' : 'No') : e.$2}')
        .join(' · ');
    final visible = item['activo'] != false;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12), side: const BorderSide(color: Color(0xFFE2E8F0))),
      child: ListTile(
        onTap: onTap,
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            width: 48, height: 48,
            child: img.isEmpty
                ? Container(color: color.withValues(alpha: 0.1), child: Icon(Icons.inventory_2_outlined, color: color))
                : Image.network(img, fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Icon(Icons.broken_image_outlined, color: color)),
          ),
        ),
        title: Text((item['nombre'] ?? '(sin nombre)').toString(),
            style: TextStyle(fontWeight: FontWeight.w600, color: visible ? null : Colors.grey)),
        subtitle: resumen.isEmpty ? null : Text(resumen, maxLines: 2, overflow: TextOverflow.ellipsis),
        trailing: Tooltip(
          message: visible ? 'Visible en la web' : 'Oculto en la web',
          child: Switch(value: visible, activeThumbColor: color, onChanged: onVisible),
        ),
      ),
    );
  }
}

class _EditorItem extends StatefulWidget {
  final String empresaId;
  final String catalogoId;
  final List<CampoCatalogo> campos;
  final Map<String, dynamic>? item;
  final int ordenNuevo;
  final Color color;

  const _EditorItem({
    required this.empresaId, required this.catalogoId, required this.campos,
    required this.item, required this.ordenNuevo, required this.color,
  });

  @override
  State<_EditorItem> createState() => _EditorItemState();
}

class _EditorItemState extends State<_EditorItem> {
  final _form = GlobalKey<FormState>();
  final _ctrls = <String, TextEditingController>{};
  final _valores = <String, dynamic>{}; // si_no y opciones
  bool _activo = true;
  bool _guardando = false;
  String? _subiendo;

  bool get _esNuevo => widget.item == null;

  @override
  void initState() {
    super.initState();
    final it = widget.item ?? const <String, dynamic>{};
    _activo = it['activo'] != false;
    for (final c in widget.campos) {
      final v = it[c.clave];
      if (c.tipo == 'si_no') {
        _valores[c.clave] = v == true;
      } else if (c.tipo == 'opciones') {
        _valores[c.clave] = c.opciones.contains(v) ? v : null;
      } else {
        _ctrls[c.clave] = TextEditingController(text: v?.toString() ?? '');
      }
    }
  }

  @override
  void dispose() {
    for (final c in _ctrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _subirImagen(CampoCatalogo c) async {
    final r = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
    final f = (r == null || r.files.isEmpty) ? null : r.files.first;
    if (f?.bytes == null) return;
    setState(() => _subiendo = c.clave);
    try {
      final ext = (f!.extension ?? 'jpg').toLowerCase();
      final ref = FirebaseStorage.instance.ref(
          'empresas/${widget.empresaId}/catalogo_web/${widget.catalogoId}/${DateTime.now().millisecondsSinceEpoch}.$ext');
      await ref.putData(f.bytes!, SettableMetadata(contentType: 'image/${ext == 'jpg' ? 'jpeg' : ext}'));
      _ctrls[c.clave]!.text = await ref.getDownloadURL();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error al subir la imagen: $e'), backgroundColor: Colors.red));
      }
    } finally {
      if (mounted) setState(() => _subiendo = null);
    }
  }

  Future<void> _guardar() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _guardando = true);
    final data = <String, dynamic>{
      'catalogo_id': widget.catalogoId,
      'activo': _activo,
      'fecha_actualizacion': FieldValue.serverTimestamp(),
    };
    // Vacío: al editar se borra el campo; en uno nuevo simplemente no se guarda
    void poner(String clave, Object? v) {
      if (v != null) {
        data[clave] = v;
      } else if (!_esNuevo) {
        data[clave] = FieldValue.delete();
      }
    }
    for (final c in widget.campos) {
      if (c.tipo == 'si_no' || c.tipo == 'opciones') {
        poner(c.clave, _valores[c.clave]);
        continue;
      }
      final t = _ctrls[c.clave]!.text.trim();
      if (t.isEmpty) {
        poner(c.clave, null);
      } else if (c.tipo == 'numero') {
        poner(c.clave, num.tryParse(t.replaceAll(',', '.')) ?? t);
      } else {
        poner(c.clave, t);
      }
    }
    // La plantilla genérica del SDK usa imagen_url: copia la primera imagen
    if (!widget.campos.any((c) => c.clave == 'imagen_url')) {
      final img = widget.campos.where((c) => c.tipo == 'imagen').map((c) => data[c.clave]).whereType<String>();
      poner('imagen_url', img.isEmpty ? null : img.first);
    }
    try {
      final col = _items(widget.empresaId);
      if (_esNuevo) {
        await col.add({...data, 'orden': widget.ordenNuevo, 'fecha_creacion': FieldValue.serverTimestamp()});
      } else {
        await col.doc(widget.item!['id'] as String).update(data);
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _guardando = false);
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error al guardar: $e'), backgroundColor: Colors.red));
      }
    }
  }

  Future<void> _eliminar() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Eliminar producto'),
        content: const Text('Se quitará de Fluix y de la web.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Eliminar', style: TextStyle(color: Colors.red))),
        ],
      ),
    );
    if (ok != true) return;
    await _items(widget.empresaId).doc(widget.item!['id'] as String).delete();
    if (mounted) Navigator.pop(context);
  }

  Widget _campo(CampoCatalogo c) {
    final deco = InputDecoration(labelText: c.etiqueta, border: const OutlineInputBorder());
    switch (c.tipo) {
      case 'si_no':
        return SwitchListTile(
          title: Text(c.etiqueta),
          value: _valores[c.clave] == true,
          activeThumbColor: widget.color,
          contentPadding: EdgeInsets.zero,
          onChanged: (v) => setState(() => _valores[c.clave] = v),
        );
      case 'opciones':
        return DropdownButtonFormField<String>(
          initialValue: _valores[c.clave] as String?,
          decoration: deco,
          items: [for (final o in c.opciones) DropdownMenuItem(value: o, child: Text(o))],
          onChanged: (v) => setState(() => _valores[c.clave] = v),
        );
      case 'imagen':
        final url = _ctrls[c.clave]!.text;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: TextFormField(
                controller: _ctrls[c.clave],
                decoration: deco.copyWith(hintText: 'https://…'),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 8),
            _subiendo == c.clave
                ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
                : IconButton.filledTonal(
                    tooltip: 'Subir imagen',
                    onPressed: _subiendo == null ? () => _subirImagen(c) : null,
                    icon: const Icon(Icons.upload_rounded)),
          ]),
          if (url.startsWith('http'))
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.network(url, height: 120, fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const Text('No se puede cargar la imagen')),
              ),
            ),
        ]);
      default:
        return TextFormField(
          controller: _ctrls[c.clave],
          decoration: deco.copyWith(
            hintText: switch (c.tipo) { 'precio' => 'Ej.: 12,50 €', 'enlace' => 'https://…', _ => null },
          ),
          maxLines: c.tipo == 'texto_largo' ? 6 : 1,
          minLines: c.tipo == 'texto_largo' ? 3 : 1,
          keyboardType: switch (c.tipo) {
            'numero' => const TextInputType.numberWithOptions(decimal: true),
            'enlace' => TextInputType.url,
            'texto_largo' => TextInputType.multiline,
            _ => TextInputType.text,
          },
          inputFormatters: c.tipo == 'numero' ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,-]'))] : null,
          validator: c.clave == 'nombre'
              ? (v) => (v == null || v.trim().isEmpty) ? 'El nombre es obligatorio' : null
              : null,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_esNuevo ? 'Nuevo producto' : 'Editar producto'),
        actions: [
          if (!_esNuevo)
            IconButton(tooltip: 'Eliminar', onPressed: _eliminar,
                icon: const Icon(Icons.delete_outline, color: Colors.red)),
        ],
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SwitchListTile(
              title: const Text('Visible en la web'),
              value: _activo,
              activeThumbColor: widget.color,
              contentPadding: EdgeInsets.zero,
              onChanged: (v) => setState(() => _activo = v),
            ),
            const SizedBox(height: 8),
            for (final c in widget.campos) ...[_campo(c), const SizedBox(height: 14)],
            FilledButton.icon(
              onPressed: _guardando || _subiendo != null ? null : _guardar,
              style: FilledButton.styleFrom(
                  backgroundColor: widget.color, padding: const EdgeInsets.symmetric(vertical: 14)),
              icon: _guardando
                  ? const SizedBox(width: 16, height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.save_rounded),
              label: Text(_guardando ? 'Guardando…' : 'Guardar'),
            ),
          ],
        ),
      ),
    );
  }
}
