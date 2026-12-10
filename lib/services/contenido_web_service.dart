import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;
import 'package:markdown/markdown.dart' as md;
import 'package:firebase_storage/firebase_storage.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import '../domain/modelos/seccion_web.dart';
import '../domain/modelos/evento_web.dart';

// ignore_for_file: avoid_print

/// La caché estática de las webs la genera la Cloud Function; ver publicarCacheWeb().
// ignore: prefer_const_declarations
final bool _cacheDesdeAppActiva = false;

class ContenidoWebService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseStorage _storage = FirebaseStorage.instance;
  final ImagePicker _picker = ImagePicker();

  // ═══════════════════════════════════════════════════════════════════════════
  // SECCIONES
  // ═══════════════════════════════════════════════════════════════════════════

  Stream<List<SeccionWeb>> obtenerSecciones(String empresaId) {
    if (empresaId.isEmpty) {
      print('❌ obtenerSecciones: empresaId está VACÍO — no se puede cargar contenido web');
      return Stream.value([]);
    }
    print('📂 obtenerSecciones: escuchando empresas/$empresaId/contenido_web');
    return _firestore
        .collection('empresas')
        .doc(empresaId)
        .collection('contenido_web')
        .snapshots()
        .map((snap) {
          print('📂 contenido_web: recibidos ${snap.docs.length} documentos');
          final lista = <SeccionWeb>[];
          for (final d in snap.docs) {
            try {
              final seccion = SeccionWeb.fromMap({...d.data(), 'id': d.id});
              lista.add(seccion);
              print('  ✅ ${d.id}: tipo=${seccion.tipo.id} nombre="${seccion.nombre}"');
            } catch (e, stack) {
              print('  ⚠️ Error parseando ${d.id}: $e');
              print('     Stack: ${stack.toString().split('\n').take(3).join(' | ')}');
            }
          }
          lista.sort((a, b) {
            try {
              final docA = snap.docs.firstWhere((d) => d.id == a.id);
              final docB = snap.docs.firstWhere((d) => d.id == b.id);
              final oa = (docA.data()['orden'] as num?)?.toInt() ?? 0;
              final ob = (docB.data()['orden'] as num?)?.toInt() ?? 0;
              return oa.compareTo(ob);
            } catch (_) {
              return 0;
            }
          });
          print('📂 contenido_web: devolviendo ${lista.length} secciones válidas');
          return lista;
        })
        .handleError((e) {
          print('❌ obtenerSecciones ERROR: $e');
          return <SeccionWeb>[];
        });
  }

  /// Actualiza el timestamp de versión web de una colección.
  /// La web lo comprueba en cada carga y, si cambió, invalida su caché local.
  Future<void> _bumpWebVersion(String empresaId, String coleccion) async {
    try {
      await _firestore
          .collection('empresas').doc(empresaId)
          .collection('configuracion').doc('web_version')
          .set({coleccion: FieldValue.serverTimestamp()}, SetOptions(merge: true));
    } catch (_) {}
  }

  Future<void> guardarSeccion(String empresaId, SeccionWeb seccion) async {
    final docRef = _firestore
        .collection('empresas').doc(empresaId)
        .collection('contenido_web')
        .doc(seccion.id.isEmpty ? null : seccion.id);

    // Snapshot de la versión anterior antes de sobreescribir
    if (seccion.id.isNotEmpty) {
      try {
        final prev = await docRef.get();
        if (prev.exists && prev.data() != null) {
          final histRef = docRef.collection('historial').doc();
          await histRef.set({
            ...prev.data()!,
            'guardado_en': FieldValue.serverTimestamp(),
          });
          // Conservar máximo 10 versiones
          final old = await docRef.collection('historial')
              .orderBy('guardado_en', descending: true)
              .get();
          if (old.docs.length > 10) {
            for (final d in old.docs.skip(10)) {
              await d.reference.delete();
            }
          }
        }
      } catch (_) {}
    }

    final data = seccion.toMap();
    data['fecha_actualizacion'] = FieldValue.serverTimestamp();
    data['orden'] = data['orden'] ?? 0;
    await docRef.set(data, SetOptions(merge: true));

    // Si es galería, sincronizar automáticamente a galeria_web
    // para que galeria.html los muestre sin configuración extra.
    if (seccion.tipo == TipoSeccion.galeria) {
      _syncGaleriaWeb(empresaId, seccion.contenido.imagenesGaleria);
    }
  }

  /// Mantiene galeria_web sincronizada con los items de la sección galería.
  /// Las URLs de la sección son la fuente de verdad — añade las nuevas y
  /// elimina las que ya no están en la sección.
  Future<void> _syncGaleriaWeb(
      String empresaId, List<ItemGaleria> items) async {
    try {
      final col = _firestore
          .collection('empresas').doc(empresaId)
          .collection('galeria_web');

      final snap = await col.get();
      final existingByUrl = {
        for (final d in snap.docs)
          (d.data()['url'] as String? ?? ''): d.id
      };

      final urlsNuevas = items.map((i) => i.url).toSet();
      final batch = _firestore.batch();

      // Añadir las que no existen todavía
      for (final item in items) {
        if (!existingByUrl.containsKey(item.url)) {
          batch.set(col.doc(), {
            'url': item.url,
            'nombre': item.descripcion ?? '',
            'subida': FieldValue.serverTimestamp(),
          });
        }
      }

      // Eliminar las que ya no están en la sección
      for (final entry in existingByUrl.entries) {
        if (!urlsNuevas.contains(entry.key)) {
          batch.delete(col.doc(entry.value));
        }
      }

      await batch.commit();
    } catch (e) {
      print('⚠️ _syncGaleriaWeb: $e');
    }
  }

  Stream<List<Map<String, dynamic>>> obtenerHistorial(
      String empresaId, String seccionId) {
    return _firestore
        .collection('empresas').doc(empresaId)
        .collection('contenido_web').doc(seccionId)
        .collection('historial')
        .orderBy('guardado_en', descending: true)
        .limit(10)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => {'_id': d.id, ...d.data()})
            .toList());
  }

  Future<void> restaurarVersionSeccion(
      String empresaId, String seccionId, Map<String, dynamic> version) async {
    final data = Map<String, dynamic>.from(version)
      ..remove('_id')
      ..remove('guardado_en');
    data['fecha_actualizacion'] = FieldValue.serverTimestamp();
    await _firestore
        .collection('empresas').doc(empresaId)
        .collection('contenido_web').doc(seccionId)
        .set(data, SetOptions(merge: true));
  }

  Future<void> actualizarContenido(
      String empresaId, String seccionId, ContenidoSeccion contenido) async {
    await _firestore
        .collection('empresas')
        .doc(empresaId)
        .collection('contenido_web')
        .doc(seccionId)
        .update({
      'contenido': contenido.toMap(),
      'fecha_actualizacion': FieldValue.serverTimestamp(),
    });
  }

  Future<void> reordenarSecciones(
      String empresaId, List<SeccionWeb> secciones) async {
    final batch = _firestore.batch();
    for (var i = 0; i < secciones.length; i++) {
      final ref = _firestore
          .collection('empresas').doc(empresaId)
          .collection('contenido_web').doc(secciones[i].id);
      batch.update(ref, {'orden': i, 'fecha_actualizacion': FieldValue.serverTimestamp()});
    }
    await batch.commit();
  }

  Future<void> toggleSeccion(
      String empresaId, String seccionId, bool activa) async {
    await _firestore
        .collection('empresas')
        .doc(empresaId)
        .collection('contenido_web')
        .doc(seccionId)
        .update({
      'activa': activa,
      'fecha_actualizacion': FieldValue.serverTimestamp(),
    });
  }

  /// Elimina sección de Firestore → la web la vacía y oculta automáticamente
  Future<void> eliminarSeccion(String empresaId, String seccionId) async {
    await _firestore
        .collection('empresas')
        .doc(empresaId)
        .collection('contenido_web')
        .doc(seccionId)
        .delete();
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // IMÁGENES
  // ═══════════════════════════════════════════════════════════════════════════

  /// Abre la galería del dispositivo, sube la imagen a Storage y devuelve URL.
  /// Sube los bytes (no un `File`), así funciona también en la versión web.
  Future<String?> subirImagenDesdeGaleria(String empresaId, String carpeta,
      {double maxLado = 1200}) async {
    try {
      final XFile? img = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: maxLado,
        maxHeight: maxLado,
        imageQuality: 85,
      );
      if (img == null) return null;
      return await _subirXFile(img,
          'empresas/$empresaId/$carpeta/${DateTime.now().millisecondsSinceEpoch}');
    } catch (e) {
      print('Error subiendo imagen desde galería: $e');
      return null;
    }
  }

  /// Selecciona MÚLTIPLES imágenes de la galería, las sube y devuelve sus URLs
  /// en el orden elegido. Si se cancela devuelve []; si falla la subida lanza
  /// el error para que la pantalla lo muestre.
  Future<List<String>> subirMultiplesImagenes(String empresaId, String carpeta,
      {double maxLado = 1200, void Function(int hechas, int total)? onProgreso}) async {
    final List<XFile> imgs = await _picker.pickMultiImage(
      maxWidth: maxLado, maxHeight: maxLado, imageQuality: 85,
    );
    if (imgs.isEmpty) return [];
    final base = DateTime.now().millisecondsSinceEpoch;
    final urls = <String>[];
    onProgreso?.call(0, imgs.length);
    for (int i = 0; i < imgs.length; i++) {
      urls.add(await _subirXFile(imgs[i], 'empresas/$empresaId/$carpeta/${base}_$i'));
      onProgreso?.call(i + 1, imgs.length);
    }
    return urls;
  }

  /// Sube una imagen elegida con image_picker (Android, iOS y web).
  Future<String> _subirXFile(XFile img, String rutaSinExtension) async {
    final bytes = await img.readAsBytes();
    final mime = _mimeImagen(img);
    final ext = mime == 'image/png' ? 'png' : mime == 'image/webp' ? 'webp' : 'jpg';
    final ref = _storage.ref().child('$rutaSinExtension.$ext');
    await ref.putData(bytes, SettableMetadata(contentType: mime));
    return await ref.getDownloadURL();
  }

  static String _mimeImagen(XFile img) {
    final m = img.mimeType;
    if (m != null && m.startsWith('image/')) return m;
    final n = img.name.toLowerCase();
    if (n.endsWith('.png')) return 'image/png';
    if (n.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }

  /// Abre el selector de archivos, sube el archivo a Storage y devuelve la URL de descarga.
  Future<String?> subirArchivo(
      String empresaId, String carpeta, List<String> extensiones) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: extensiones,
        withData: true,
      );
      if (result == null || result.files.isEmpty) return null;
      final picked = result.files.first;
      final bytes = picked.bytes;
      if (bytes == null) return null;
      final ext = picked.extension ?? extensiones.first;
      final nombre = '${DateTime.now().millisecondsSinceEpoch}.$ext';
      final ref = _storage.ref().child('empresas/$empresaId/$carpeta/$nombre');
      await ref.putData(bytes, SettableMetadata(contentType: _mimeDesdeExt(ext)));
      return await ref.getDownloadURL();
    } catch (e) {
      print('Error subiendo archivo: $e');
      return null;
    }
  }

  static String _mimeDesdeExt(String ext) {
    switch (ext.toLowerCase()) {
      case 'mp3': return 'audio/mpeg';
      case 'm4a': return 'audio/mp4';
      case 'ogg': return 'audio/ogg';
      case 'wav': return 'audio/wav';
      case 'aac': return 'audio/aac';
      default:    return 'application/octet-stream';
    }
  }

  Future<String?> subirImagenSeccion(String empresaId, String seccionId) async {
    final url = await subirImagenDesdeGaleria(empresaId, 'secciones/$seccionId');
    if (url == null) return null;
    await _firestore
        .collection('empresas').doc(empresaId)
        .collection('contenido_web').doc(seccionId)
        .update({
      'contenido.imagen_url': url,
      'fecha_actualizacion': FieldValue.serverTimestamp(),
    });
    return url;
  }

  Future<void> eliminarImagenSeccion(String empresaId, String seccionId) async {
    await _firestore
        .collection('empresas').doc(empresaId)
        .collection('contenido_web').doc(seccionId)
        .update({
      'contenido.imagen_url': FieldValue.delete(),
      'fecha_actualizacion': FieldValue.serverTimestamp(),
    });
  }

  Future<String?> subirImagenItemCarta(
      String empresaId, String seccionId, String itemId) async {
    final url = await subirImagenDesdeGaleria(empresaId, 'carta/$seccionId/$itemId');
    if (url == null) return null;
    return await _actualizarImagenEnLista(empresaId, seccionId, itemId, 'items_carta', url);
  }

  Future<String?> subirImagenItemOferta(
      String empresaId, String seccionId, String itemId) async {
    final url = await subirImagenDesdeGaleria(empresaId, 'ofertas/$seccionId/$itemId');
    if (url == null) return null;
    return await _actualizarImagenEnLista(empresaId, seccionId, itemId, 'ofertas', url);
  }

  Future<void> eliminarImagenItem(
      String empresaId, String seccionId, String itemId,
      {String listaKey = 'items_carta'}) async {
    await _actualizarImagenEnLista(empresaId, seccionId, itemId, listaKey, null);
  }

  Future<String?> _actualizarImagenEnLista(String empresaId, String seccionId,
      String itemId, String listaKey, String? url) async {
    final docRef = _firestore
        .collection('empresas').doc(empresaId)
        .collection('contenido_web').doc(seccionId);
    final doc = await docRef.get();
    if (!doc.exists) return null;
    final contenido =
        Map<String, dynamic>.from(doc.data()!['contenido'] as Map? ?? {});
    final lista = List<Map<String, dynamic>>.from(
        (contenido[listaKey] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map)));
    final idx = lista.indexWhere((it) => it['id'] == itemId);
    if (idx >= 0) {
      if (url != null) {
        lista[idx] = {...lista[idx], 'imagen_url': url};
      } else {
        lista[idx] = Map<String, dynamic>.from(lista[idx])..remove('imagen_url');
      }
    }
    await docRef.update({
      'contenido.$listaKey': lista,
      'fecha_actualizacion': FieldValue.serverTimestamp(),
    });
    return url;
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // ESTADO CONTENIDO WEB
  // ═══════════════════════════════════════════════════════════════════════════

  Stream<bool> obtenerEstadoContenidoWeb(String empresaId) {
    return _firestore
        .collection('empresas')
        .doc(empresaId)
        .collection('configuracion')
        .doc('contenido_web')
        .snapshots()
        .map((doc) => doc.exists ? (doc.data()!['activo'] ?? false) : false);
  }

  Future<void> activarContenidoWeb(String empresaId) async {
    await _firestore
        .collection('empresas')
        .doc(empresaId)
        .collection('configuracion')
        .doc('contenido_web')
        .set({'activo': true, 'fecha_activacion': FieldValue.serverTimestamp()},
            SetOptions(merge: true));
  }

  Future<void> desactivarContenidoWeb(String empresaId) async {
    await _firestore
        .collection('empresas')
        .doc(empresaId)
        .collection('configuracion')
        .doc('contenido_web')
        .set({'activo': false}, SetOptions(merge: true));
  }

  Future<bool> estaActivoContenidoWeb(String empresaId) async {
    final doc = await _firestore
        .collection('empresas')
        .doc(empresaId)
        .collection('configuracion')
        .doc('contenido_web')
        .get();
    return doc.exists ? (doc.data()!['activo'] ?? false) : false;
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // DETECCIÓN DE MÓDULOS EN LA WEB
  // ═══════════════════════════════════════════════════════════════════════════

  static const _helpersInternos = {
    'campo', 'id', 'item', 'lista', 'plantilla', 'limite', 'ratio',
    'min-width', 'titulo', 'texto', 'post-id', 'libro-del-mes',
    'pagina', 'gdpr', 'item-id', 'card', 'blog-card',
  };

  /// Devuelve los nombres de módulos data-fluix-* detectados en la web
  /// de la empresa. Usa caché de 24 h en Firestore.
  Future<Set<String>> detectarModulosWeb(String empresaId) async {
    final cacheRef = _firestore
        .collection('empresas').doc(empresaId)
        .collection('config_web').doc('modulos_detectados');

    // Leer caché
    try {
      final cache = await cacheRef.get();
      if (cache.exists) {
        final ts = cache.data()!['ts'] as Timestamp?;
        if (ts != null && DateTime.now().difference(ts.toDate()).inHours < 24) {
          return Set<String>.from(
              List<String>.from(cache.data()!['modulos'] ?? []));
        }
      }
    } catch (_) {}

    // Leer sitio_web de la empresa
    final empresaDoc = await _firestore
        .collection('empresas').doc(empresaId).get();
    final sitioWeb =
        empresaDoc.data()?['sitio_web'] as String? ?? '';
    if (sitioWeb.isEmpty) return {};

    final uri = Uri.tryParse(
        sitioWeb.startsWith('http') ? sitioWeb : 'https://$sitioWeb');
    if (uri == null) return {};

    try {
      final response = await http
          .get(uri, headers: {'User-Agent': 'FluixCRM/1.0'})
          .timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) return {};

      // Eliminar bloques <script>…</script> para no detectar falsos positivos
      // que vienen de los propios strings internos del SDK (ej: detect("[data-fluix-agenda]",…))
      final bodyOnly = response.body.replaceAll(
          RegExp(r'<script[^>]*>[\s\S]*?</script>', caseSensitive: false), '');

      final modulos = <String>{};
      final regex = RegExp(r'data-fluix-([a-zA-Z0-9_-]+)');
      for (final m in regex.allMatches(bodyOnly)) {
        final name = m.group(1)!.toLowerCase();
        if (!_helpersInternos.contains(name)) modulos.add(name);
      }

      // Guardar caché
      await cacheRef.set({
        'modulos': modulos.toList(),
        'ts': FieldValue.serverTimestamp(),
        'url': uri.toString(),
      });

      // Si hay galería detectada, importar imágenes semilla si la colección está vacía
      if (modulos.contains('galeria')) {
        await _seedGaleriaIfEmpty(empresaId, bodyOnly, uri);
      }

      return modulos;
    } catch (e) {
      print('⚠️ detectarModulosWeb: $e');
      return {};
    }
  }

  /// Lee el bloque JSON `fluix-galeria-seed` de la web y, si `galeria_web`
  /// está vacía, crea un documento por cada imagen para que Fluix las muestre.
  Future<void> _seedGaleriaIfEmpty(
      String empresaId, String html, Uri baseUri) async {
    try {
      final snap = await _firestore
          .collection('empresas').doc(empresaId)
          .collection('galeria_web')
          .limit(1).get();
      if (snap.docs.isNotEmpty) return; // ya tiene imágenes

      final seedMatch = RegExp(
        r'id="fluix-galeria-seed"[^>]*>([\s\S]*?)</script>',
        caseSensitive: false,
      ).firstMatch(html);
      if (seedMatch == null) return;

      final rawJson = seedMatch.group(1)!.trim();
      final data = jsonDecode(rawJson) as Map<String, dynamic>;
      final fotos = (data['fotos'] as List<dynamic>?) ?? [];
      if (fotos.isEmpty) return;

      final batch = _firestore.batch();
      for (final foto in fotos) {
        final archivo = (foto['archivo'] as String? ?? '').trim();
        if (archivo.isEmpty) continue;
        final url = baseUri.resolve(archivo).toString();
        final nombre = (foto['nombre'] as String?)?.trim() ??
            archivo.split('/').last
                .replaceAll(RegExp(r'\.[^.]+$'), '')
                .replaceAll(RegExp(r'[_\-]+'), ' ');
        batch.set(
          _firestore
              .collection('empresas').doc(empresaId)
              .collection('galeria_web').doc(),
          {
            'url': url,
            'nombre': nombre,
            'subida': FieldValue.serverTimestamp(),
          },
        );
      }
      await batch.commit();
      print('✅ seedGaleria: ${fotos.length} imágenes importadas desde la web');
    } catch (e) {
      print('⚠️ seedGaleriaIfEmpty: $e');
    }
  }

  /// Invalida la caché para forzar una nueva detección.
  Future<void> invalidarCacheModulos(String empresaId) async {
    await _firestore
        .collection('empresas').doc(empresaId)
        .collection('config_web').doc('modulos_detectados')
        .delete();
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // GENERACIÓN DE CÓDIGO JAVASCRIPT
  // ═══════════════════════════════════════════════════════════════════════════
  //
  // render(id, html, show):
  //   - show=true  → inyecta html y muestra el div (display:'')
  //   - show=false → vacía el div y lo oculta (display:'none')
  //
  // Esto permite:
  //   ✅ Toggle ON  → div aparece con contenido en tiempo real
  //   ✅ Toggle OFF → div se vacía y oculta automáticamente
  //   ✅ Eliminar   → docChanges() detecta el borrado y oculta el div
  //   ✅ Secciones ocultas en HTML (display:none) → se revelan al activar

  Future<String> generarCodigoJavaScript(String empresaId) async {
    final secciones = await obtenerSecciones(empresaId).first;
    final activas = secciones.where((s) => s.activa).toList();
    final buf = StringBuffer();

    buf.writeln('<!-- ── FLUIX CRM: scripts de integración ──────────────────────── -->');
    buf.writeln('<script src="https://www.gstatic.com/firebasejs/9.23.0/firebase-app-compat.js"></script>');
    buf.writeln('<script src="https://www.gstatic.com/firebasejs/9.23.0/firebase-firestore-compat.js"></script>');
    buf.writeln('<!-- marked.js convierte el Markdown del blog a HTML (obligatorio) -->');
    buf.writeln('<script src="https://cdn.jsdelivr.net/npm/marked@9/marked.min.js"></script>');
    buf.writeln('<script>');
    buf.writeln('(function(){');
    buf.writeln('  const cfg={apiKey:"AIzaSyCVK8AUerxlYcr6N1fZg6t0RL8c7ajfNzU",authDomain:"planeaapp-4bea4.firebaseapp.com",projectId:"planeaapp-4bea4"};');
    buf.writeln('  if(!firebase.apps.length) firebase.initializeApp(cfg);');
    buf.writeln('  const db=firebase.firestore();');
    buf.writeln('  const EMPRESA="$empresaId";');
    buf.writeln('  function render(id,html,show){const el=document.getElementById("fluixcrm_"+id);if(!el)return;el.innerHTML=html;el.style.display=(show===false)?"none":"";}');
    // Ping de estado: solo una vez por sesión de navegador para evitar escrituras en cada visita
    buf.writeln('  if(!sessionStorage.getItem("_fx_p")){sessionStorage.setItem("_fx_p","1");db.collection("empresas").doc(EMPRESA).collection("config_web").doc("script_status").set({ultimo_ping:firebase.firestore.FieldValue.serverTimestamp(),url:window.location.href},{merge:true}).catch(function(){});}');
    buf.writeln('  db.collection("empresas").doc(EMPRESA).collection("contenido_web").onSnapshot(snap=>{');
    buf.writeln('    snap.docChanges().forEach(ch=>{ if(ch.type==="removed") render(ch.doc.id,"",false); });');
    buf.writeln('    snap.forEach(doc=>{');
    buf.writeln('      const d=doc.data(), tipo=d.tipo||"texto", c=d.contenido||{};');
    buf.writeln('      if(!d.activa) { render(doc.id,"",false); return; }');
    buf.writeln('      let html="";');
    buf.writeln('      if(tipo==="texto"){ html=`<h3>\${c.titulo||""}</h3><p>\${c.texto||""}</p>\${c.imagen_url?`<img src="\${c.imagen_url}" style="max-width:100%;border-radius:8px">`:""}`; }');
    buf.writeln('      else if(tipo==="carta"){ html=(c.items_carta||[]).filter(p=>p.disponible!==false).map(p=>`<div style="border-bottom:1px solid #eee;padding:10px 0;display:flex;gap:12px;align-items:start">\${p.imagen_url?`<img src="\${p.imagen_url}" style="width:70px;height:70px;object-fit:cover;border-radius:8px">`:""}<div style="flex:1"><div><strong style="font-size:15px">\${p.nombre}</strong><span style="float:right;font-weight:bold;color:#e65100">\${p.precio}€</span></div><p style="margin:4px 0 0;color:#666;font-size:13px;line-height:1.4">\${p.descripcion||""}</p></div></div>`).join(""); }');
    buf.writeln('      else if(tipo==="galeria"){ html=`<div style="display:grid;grid-template-columns:repeat(auto-fill,minmax(200px,1fr));gap:12px">\${(c.imagenes_galeria||[]).map(i=>`<img src="\${i.url}" style="width:100%;border-radius:8px;object-fit:cover;aspect-ratio:1" loading="lazy">`).join("")}</div>`; }');
    buf.writeln('      else if(tipo==="ofertas"){ html=(c.ofertas||[]).filter(o=>o.activa).map(o=>`<div style="border:1px solid #eee;border-radius:8px;padding:14px;margin-bottom:12px">\${o.imagen_url?`<img src="\${o.imagen_url}" style="width:100%;border-radius:6px;margin-bottom:8px">`:""}  <h4 style="margin:0 0 6px">\${o.titulo}</h4><p style="color:#666;font-size:13px">\${o.descripcion||""}</p>\${o.precio_original?`<s style="color:#999">\${o.precio_original}€</s> `:""}\${o.precio_oferta?`<strong style="color:#e53935;font-size:18px">\${o.precio_oferta}€</strong>`:""}</div>`).join(""); }');
    buf.writeln('      else if(tipo==="horarios"){ html=`<table style="width:100%;border-collapse:collapse">\${(c.horarios||[]).map(h=>`<tr style="border-bottom:1px solid #f5f5f5"><td style="padding:8px 12px;font-weight:bold">\${h.dia}</td><td style="padding:8px 12px;color:\${h.cerrado?"#e53935":"#2e7d32"}">\${h.cerrado?"Cerrado":`\${h.apertura} – \${h.cierre}`}</td></tr>`).join("")}</table>`; }');
    buf.writeln('      render(doc.id, html, true);');
    buf.writeln('    });');
    buf.writeln('  });');
    buf.writeln('})();');
    buf.writeln('</script>');

    buf.writeln();
    buf.writeln('<!-- ═══════════════════════════════════════════════════════════ -->');
    buf.writeln('<!-- DIVS donde se inyectará el contenido.                       -->');
    buf.writeln('<!-- Pega cada div en el HTML de tu web en la posición deseada.  -->');
    buf.writeln('<!-- El script solo rellena el div si existe en la página actual -->');
    buf.writeln('<!-- ═══════════════════════════════════════════════════════════ -->');

    // Agrupar por página
    final porPagina = <String, List<SeccionWeb>>{};
    for (final s in activas) {
      (porPagina[s.pagina] ??= []).add(s);
    }
    for (final entry in porPagina.entries) {
      buf.writeln();
      buf.writeln('<!-- ── Página: ${entry.key} ─────────────────────────────── -->');
      for (final s in entry.value) {
        buf.writeln('<!-- ${s.nombre} (${s.tipo.nombre}) -->');
        buf.writeln('<div id="fluixcrm_${s.id}" data-fluix-pagina="${s.pagina}"></div>');
        buf.writeln();
      }
    }

    return buf.toString();
  }

  /// Genera el código completo con SEO, Analytics, Pixel, Popup, Banner,
  /// Contacto, Secciones dinámicas y Blog.
  Future<String> generarCodigoCompleto(String empresaId) async {
    final secciones = await obtenerSecciones(empresaId).first;
    final activas = secciones.where((s) => s.activa).toList();

    final seoSnap = await _seoDoc(empresaId).get();
    final seo = seoSnap.exists ? SeoConfig.fromMap(seoSnap.data()!) : const SeoConfig();

    final cfgSnap = await _configAvanzadaDoc(empresaId).get();
    final cfg = cfgSnap.exists
        ? ConfigWebAvanzada.fromMap(cfgSnap.data()!)
        : const ConfigWebAvanzada();

    final buf = StringBuffer();

    // ── ① SEO — pegar en <head> ───────────────────────────────────────────
    buf.writeln('<!-- ① PEGA ESTO EN EL <head> ─────────────────────────── -->');
    if (seo.tituloSeo.isNotEmpty || seo.descripcionSeo.isNotEmpty) {
      buf.writeln('<!-- SEO Meta Tags -->');
      if (seo.tituloSeo.isNotEmpty) buf.writeln('<title>${seo.tituloSeo}</title>');
      if (seo.descripcionSeo.isNotEmpty)
        buf.writeln('<meta name="description" content="${seo.descripcionSeo}">');
      if (seo.palabrasClave.isNotEmpty)
        buf.writeln('<meta name="keywords" content="${seo.palabrasClave}">');
      if (seo.imagenOg != null)
        buf.writeln('<meta property="og:image" content="${seo.imagenOg}">');
      buf.writeln('<meta name="robots" content="${seo.robotsContent}">');
    }
    if (seo.googleAnalyticsId != null && seo.googleAnalyticsId!.isNotEmpty) {
      buf.writeln('<!-- Google Analytics -->');
      buf.writeln('<script async src="https://www.googletagmanager.com/gtag/js?id=${seo.googleAnalyticsId}"></script>');
      buf.writeln('<script>window.dataLayer=window.dataLayer||[];function gtag(){dataLayer.push(arguments);}gtag("js",new Date());gtag("config","${seo.googleAnalyticsId}");</script>');
    }
    if (seo.pixelFacebook != null && seo.pixelFacebook!.isNotEmpty) {
      buf.writeln('<!-- Facebook Pixel -->');
      buf.writeln('<script>!function(f,b,e,v,n,t,s){if(f.fbq)return;n=f.fbq=function(){n.callMethod?n.callMethod.apply(n,arguments):n.queue.push(arguments)};if(!f._fbq)f._fbq=n;n.push=n;n.loaded=!0;n.version="2.0";n.queue=[];t=b.createElement(e);t.async=!0;t.src=v;s=b.getElementsByTagName(e)[0];s.parentNode.insertBefore(t,s)}(window,document,"script","https://connect.facebook.net/en_US/fbevents.js");fbq("init","${seo.pixelFacebook}");fbq("track","PageView");</script>');
    }
    buf.writeln('<!-- ────────────────────────────────────────────────────── -->');
    buf.writeln();

    // ── ② Divs de contenido — poner donde quieras en el HTML ─────────────
    if (activas.isNotEmpty || cfg.contactoActivo) {
      buf.writeln('<!-- ② PON ESTOS DIVS DONDE QUIERAS EN TU WEB ─────────── -->');
      buf.writeln('<!-- TIP: añade style="display:none" para ocultar secciones. -->');
      buf.writeln('<!--      Se revelarán automáticamente al activarlas en la app -->');
      for (final s in activas) {
        buf.writeln('<!-- ${s.nombre} (${s.tipo.nombre}) -->');
        buf.writeln('<div id="fluixcrm_${s.id}"></div>');
        buf.writeln();
      }
      if (cfg.contactoActivo) {
        buf.writeln('<!-- Formulario de contacto -->');
        buf.writeln('<div id="fluixcrm_contacto"></div>');
        buf.writeln();
      }
      buf.writeln('<!-- Blog / Noticias -->');
      buf.writeln('<div id="fluixcrm_blog"></div>');
      buf.writeln('');
      buf.writeln('<!-- Reseñas de clientes (sincronizadas con la app) -->');
      buf.writeln('<div id="fluixcrm_resenas"></div>');
      buf.writeln('<!-- ────────────────────────────────────────────────────── -->');
      buf.writeln();
    }

    // ── ③ Script dinámico — pegar antes de </body> ───────────────────────
    buf.writeln('<!-- ③ PEGA ESTO ANTES DEL </body> ────────────────────── -->');
    buf.writeln('<script src="https://www.gstatic.com/firebasejs/9.23.0/firebase-app-compat.js"></script>');
    buf.writeln('<script src="https://www.gstatic.com/firebasejs/9.23.0/firebase-firestore-compat.js"></script>');
    buf.writeln('<script>');
    buf.writeln('(function(){');
    buf.writeln('  const cfg={apiKey:"AIzaSyCVK8AUerxlYcr6N1fZg6t0RL8c7ajfNzU",authDomain:"planeaapp-4bea4.firebaseapp.com",projectId:"planeaapp-4bea4"};');
    buf.writeln('  if(!firebase.apps.length) firebase.initializeApp(cfg);');
    buf.writeln('  const db=firebase.firestore();');
    buf.writeln('  const EMPRESA="$empresaId";');
    buf.writeln('  function render(id,html,show){const el=document.getElementById("fluixcrm_"+id);if(!el)return;el.innerHTML=html;el.style.display=(show===false)?"none":"";}');

    // GDPR Cookie banner
    if (cfg.gdprActivo) {
      final gdprTexto    = cfg.gdprTexto ?? 'Usamos cookies para mejorar tu experiencia en nuestra web.';
      final gdprPolitica = cfg.gdprPoliticaUrl ?? '#';
      buf.writeln('  (function(){if(localStorage.getItem("fluix_gdpr_ok"))return;var b=document.createElement("div");b.setAttribute("data-fluix-gdpr","1");b.style="position:fixed;bottom:0;left:0;right:0;background:#1e293b;color:#fff;padding:14px 20px;z-index:10000;display:flex;align-items:center;gap:14px;flex-wrap:wrap;font-family:sans-serif;";b.innerHTML=\'<span style="flex:1;font-size:13px;line-height:1.5">$gdprTexto</span><a href="$gdprPolitica" style="color:#94a3b8;font-size:12px;white-space:nowrap">Política de privacidad</a><button onclick="localStorage.setItem(\'fluix_gdpr_ok\',\'1\');this.closest(\'[data-fluix-gdpr]\').remove()" style="background:#3b82f6;color:#fff;border:none;padding:9px 18px;border-radius:6px;cursor:pointer;font-size:13px;white-space:nowrap">Aceptar</button>\';document.body.appendChild(b);})();');
    }

    // Banner
    if (cfg.bannerActivo && cfg.bannerTexto != null) {
      final bColor = cfg.bannerColor ?? '#1976D2';
      final bDest  = cfg.bannerUrlDestino ?? '#';
      buf.writeln('  (function(){const b=document.createElement("div");b.style="background:$bColor;color:#fff;padding:10px;text-align:center;font-size:14px;position:relative;z-index:999;";b.innerHTML=`<a href="$bDest" style="color:#fff;text-decoration:none;">${cfg.bannerTexto} ▸</a>`;document.body.insertBefore(b,document.body.firstChild);})();');
    }

    // Popup
    if (cfg.popupActivo && cfg.popupTitulo != null) {
      final botonHtml = cfg.popupBotonTexto != null
          ? '<a href="${cfg.popupBotonUrl ?? '#'}" style="background:#1976D2;color:#fff;padding:10px 24px;border-radius:8px;text-decoration:none;font-weight:bold">${cfg.popupBotonTexto}</a>'
          : '';
      buf.writeln('  setTimeout(function(){if(sessionStorage.getItem("fluixcrm_popup_shown"))return;sessionStorage.setItem("fluixcrm_popup_shown","1");const o=document.createElement("div");o.style="position:fixed;top:0;left:0;width:100%;height:100%;background:rgba(0,0,0,.5);z-index:9999;display:flex;align-items:center;justify-content:center;";o.innerHTML=`<div style="background:#fff;border-radius:12px;padding:28px;max-width:420px;width:90%;text-align:center;"><h3 style="margin:0 0 12px">${cfg.popupTitulo}</h3><p style="color:#555;margin:0 0 18px">${cfg.popupTexto ?? ""}</p>$botonHtml<br><button onclick="this.closest(\'.fluixcrm_overlay\').remove()" style="margin-top:14px;background:none;border:none;color:#888;cursor:pointer;font-size:13px">✕ Cerrar</button></div>\`;o.classList.add("fluixcrm_overlay");document.body.appendChild(o);o.addEventListener("click",function(e){if(e.target===o)o.remove();});},${cfg.popupRetrasoSeg * 1000});');
    }

    // WhatsApp widget flotante
    if (cfg.whatsappWidgetActivo && cfg.whatsappNumero != null) {
      final numero  = cfg.whatsappNumero!.replaceAll(RegExp(r'[^0-9+]'), '');
      final mensaje = Uri.encodeComponent(cfg.whatsappMensaje ?? 'Hola, me gustaría más información.');
      buf.writeln('  (function(){var a=document.createElement("a");a.href="https://wa.me/$numero?text=$mensaje";a.target="_blank";a.rel="noopener";a.title="WhatsApp";a.style="position:fixed;bottom:20px;right:20px;width:54px;height:54px;background:#25d366;border-radius:50%;display:flex;align-items:center;justify-content:center;z-index:9500;text-decoration:none;box-shadow:0 4px 14px rgba(0,0,0,.25);transition:transform .2s;";a.onmouseenter=function(){this.style.transform="scale(1.1)";};a.onmouseleave=function(){this.style.transform="scale(1)";};a.innerHTML=\'<svg width="26" height="26" viewBox="0 0 24 24" fill="white"><path d="M17.472 14.382c-.297-.149-1.758-.867-2.03-.967-.273-.099-.471-.148-.67.15-.197.297-.767.966-.94 1.164-.173.199-.347.223-.644.075-.297-.15-1.255-.463-2.39-1.475-.883-.788-1.48-1.761-1.653-2.059-.173-.297-.018-.458.13-.606.134-.133.298-.347.446-.52.149-.174.198-.298.298-.497.099-.198.05-.371-.025-.52-.075-.149-.669-1.612-.916-2.207-.242-.579-.487-.5-.669-.51-.173-.008-.371-.01-.57-.01-.198 0-.52.074-.792.372-.272.297-1.04 1.016-1.04 2.479 0 1.462 1.065 2.875 1.213 3.074.149.198 2.096 3.2 5.077 4.487.709.306 1.262.489 1.694.625.712.227 1.36.195 1.871.118.571-.085 1.758-.719 2.006-1.413.248-.694.248-1.289.173-1.413-.074-.124-.272-.198-.57-.347m-5.421 7.403h-.004a9.87 9.87 0 01-5.031-1.378l-.361-.214-3.741.982.998-3.648-.235-.374a9.86 9.86 0 01-1.51-5.26c.001-5.45 4.436-9.884 9.888-9.884 2.64 0 5.122 1.03 6.988 2.898a9.825 9.825 0 012.893 6.994c-.003 5.45-4.437 9.884-9.885 9.884m8.413-18.297A11.815 11.815 0 0012.05 0C5.495 0 .16 5.335.157 11.892c0 2.096.547 4.142 1.588 5.945L.057 24l6.305-1.654a11.882 11.882 0 005.683 1.448h.005c6.554 0 11.89-5.335 11.893-11.893a11.821 11.821 0 00-3.48-8.413z"/></svg>\';document.body.appendChild(a);})();');
    }

    // Formulario de contacto
    if (cfg.contactoActivo) {
      buf.writeln('  (function(){const el=document.getElementById("fluixcrm_contacto");if(!el)return;el.innerHTML=`<div style="max-width:480px"><h3>${cfg.contactoTitulo ?? "Contáctanos"}</h3><form onsubmit="fluixEnviarContacto(event)" style="display:flex;flex-direction:column;gap:12px"><input name="nombre" placeholder="Tu nombre" required style="padding:10px;border:1px solid #ddd;border-radius:8px"><input name="email" type="email" placeholder="Tu email" required style="padding:10px;border:1px solid #ddd;border-radius:8px"><textarea name="mensaje" placeholder="Tu mensaje" rows="4" required style="padding:10px;border:1px solid #ddd;border-radius:8px;resize:vertical"></textarea><button type="submit" style="background:#1976D2;color:#fff;padding:12px;border:none;border-radius:8px;cursor:pointer;font-weight:bold">Enviar mensaje</button></form></div>`;window.fluixEnviarContacto=function(e){e.preventDefault();const fd=new FormData(e.target);db.collection("empresas").doc(EMPRESA).collection("contacto_web").add({nombre:fd.get("nombre"),email:fd.get("email"),mensaje:fd.get("mensaje"),fecha:firebase.firestore.FieldValue.serverTimestamp(),leido:false}).then(()=>{e.target.innerHTML="<p style=\'color:green;font-weight:bold\'>✅ Mensaje enviado.</p>";}).catch(err=>{alert("Error: "+err.message);});};})();');
    }

    // RESERVAS WEB
    // Inyectar en #fluixcrm_reservas
    buf.writeln('  // Formulario de Reserva Web con Empleados');
    buf.writeln('  (function(){');
    buf.writeln('    const el=document.getElementById("fluixcrm_reservas");');
    buf.writeln('    if(!el) return;');
    buf.writeln('    var empleados=[];var empleadoSel=null;');
    // Perfil público del equipo (sin datos personales; ver profesionalesPublicos.ts)
    buf.writeln('    function esc(t){return String(t==null?"":t).replace(/&/g,"&amp;").replace(/</g,"&lt;").replace(/>/g,"&gt;").replace(/"/g,"&quot;").replace(/\'/g,"&#39;");}');
    buf.writeln('    db.collection("empresas").doc(EMPRESA).collection("profesionales_publicos").where("origen","==","empleados").where("activo","==",true).get().then(function(snap){');
    buf.writeln('      empleados=snap.docs.map(function(d){return{id:d.id,nombre:d.data().nombre||d.data().nombre_completo||"Sin nombre"};});');
    buf.writeln('      renderFormulario();');
    buf.writeln('    }).catch(function(){renderFormulario();});');
    buf.writeln('    function renderFormulario(){');
    buf.writeln('      var empleadosHTML=empleados.length>0?"<label style=\\"font-size:13px;color:#555;margin:8px 0 4px;display:block\\">Empleado preferido (opcional)</label><select name=\\"empleado\\" style=\\"padding:12px;border:1px solid #ddd;border-radius:8px;width:100%\\"><option value=\\"\\">Sin preferencia</option>"+empleados.map(function(e){return"<option value=\\""+esc(e.id)+"\\">"+esc(e.nombre)+"</option>";}).join("")+"</select>":"";');
    buf.writeln('      el.innerHTML="<div style=\\"max-width:480px;border:1px solid #eee;padding:24px;border-radius:12px\\"><h3>📅 Reservar Mesa / Cita</h3><form onsubmit=\\"fluixReserva(event)\\" style=\\"display:flex;flex-direction:column;gap:14px\\"><input name=\\"nombre\\" placeholder=\\"Tu nombre\\" required style=\\"padding:12px;border:1px solid #ddd;border-radius:8px\\"><input name=\\"telefono\\" type=\\"tel\\" placeholder=\\"Tu teléfono\\" required style=\\"padding:12px;border:1px solid #ddd;border-radius:8px\\"><div style=\\"display:flex;gap:10px\\"><input name=\\"fecha\\" type=\\"date\\" required style=\\"padding:12px;border:1px solid #ddd;border-radius:8px;flex:1\\"><input name=\\"hora\\" type=\\"time\\" required style=\\"padding:12px;border:1px solid #ddd;border-radius:8px;flex:1\\"></div><input name=\\"personas\\" type=\\"number\\" min=\\"1\\" placeholder=\\"Nº Personas\\" style=\\"padding:12px;border:1px solid #ddd;border-radius:8px\\">"+empleadosHTML+"<button type=\\"submit\\" style=\\"background:#1976D2;color:#fff;padding:14px;border:none;border-radius:8px;cursor:pointer;font-weight:bold;font-size:16px\\">Solicitar Reserva</button></form></div>";');
    buf.writeln('    }');
    buf.writeln('    window.fluixReserva=function(e){');
    buf.writeln('      e.preventDefault();');
    buf.writeln('      const fd=new FormData(e.target);');
    buf.writeln('      const fechaStr = fd.get("fecha") + "T" + fd.get("hora") + ":00";');
    buf.writeln('      const fecha = new Date(fechaStr);');
    buf.writeln('      const empleadoId=fd.get("empleado")||null;');
    buf.writeln('      const empleadoNombre=empleadoId?empleados.find(function(e){return e.id===empleadoId;})?.nombre:null;');
    // Puerta única de entrada (Cloud Function crearReservaWeb): valida, aplica
    // anti-spam y aforo, decide confirmada/pendiente y avisa a negocio y cliente.
    buf.writeln('      var btn=e.target.querySelector("button");if(btn){btn.disabled=true;btn.textContent="Enviando...";}');
    buf.writeln('      fetch("https://europe-west1-planeaapp-4bea4.cloudfunctions.net/crearReservaWeb",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({');
    buf.writeln('        empresaId: EMPRESA, nombre: fd.get("nombre"), telefono: fd.get("telefono"), email: fd.get("email")||null,');
    buf.writeln('        fechaHora: fecha.toISOString(), personas: fd.get("personas")?parseInt(fd.get("personas"),10):null,');
    buf.writeln('        profesionalId: empleadoId, profesionalNombre: empleadoNombre||null, website: fd.get("website")||""');
    buf.writeln('      })}).then(function(res){return res.json().catch(function(){return{};}).then(function(r){if(!res.ok||!r.ok)throw new Error(r.error||"Error");return r;});})');
    buf.writeln('      .then(function(r){');
    buf.writeln('        e.target.innerHTML=r.estado==="confirmada"?"<div style=\'text-align:center;padding:20px\'><h3 style=\'color:green\'>✅ ¡Reserva confirmada!</h3><p>Te esperamos.</p></div>":"<div style=\'text-align:center;padding:20px\'><h3 style=\'color:green\'>✅ ¡Solicitud enviada!</h3><p>Te confirmaremos pronto.</p></div>";');
    buf.writeln('      }).catch(function(err){alert((err&&err.message?err.message:"Error")+". Inténtalo de nuevo o llámanos.");if(btn){btn.disabled=false;btn.textContent="Solicitar Reserva";}});');
    buf.writeln('    };');
    buf.writeln('  })();');

    // Secciones dinámicas con control de visibilidad y detección de eliminados
    buf.writeln('  db.collection("empresas").doc(EMPRESA).collection("contenido_web").onSnapshot(snap=>{');
    buf.writeln('    snap.docChanges().forEach(ch=>{ if(ch.type==="removed") render(ch.doc.id,"",false); });');
    buf.writeln('    snap.forEach(doc=>{');
    buf.writeln('      const d=doc.data(), tipo=d.tipo||"texto", c=d.contenido||{};');
    buf.writeln('      if(!d.activa) { render(doc.id,"",false); return; }');
    buf.writeln('      let html="";');
    buf.writeln('      if(tipo==="texto"){ html=`<h3>\${c.titulo||""}</h3><p>\${c.texto||""}</p>\${c.imagen_url?`<img src="\${c.imagen_url}" style="max-width:100%;border-radius:8px">`:""}`; }');
    buf.writeln('      else if(tipo==="carta"){ html=(c.items_carta||[]).filter(p=>p.disponible!==false).map(p=>`<div style="border-bottom:1px solid #eee;padding:10px 0;display:flex;gap:12px;align-items:start">\${p.imagen_url?`<img src="\${p.imagen_url}" style="width:70px;height:70px;object-fit:cover;border-radius:8px">`:""}<div style="flex:1"><div><strong style="font-size:15px">\${p.nombre}</strong><span style="float:right;font-weight:bold;color:#e65100">\${p.precio}€</span></div><p style="margin:4px 0 0;color:#666;font-size:13px;line-height:1.4">\${p.descripcion||""}</p></div></div>`).join(""); }');
    buf.writeln('      else if(tipo==="galeria"){ html=`<div style="display:grid;grid-template-columns:repeat(auto-fill,minmax(200px,1fr));gap:12px">\${(c.imagenes_galeria||[]).map(i=>`<img src="\${i.url}" style="width:100%;border-radius:8px;object-fit:cover;aspect-ratio:1" loading="lazy">`).join("")}</div>`; }');
    buf.writeln('      else if(tipo==="ofertas"){ html=(c.ofertas||[]).filter(o=>o.activa).map(o=>`<div style="border:1px solid #eee;border-radius:8px;padding:14px;margin-bottom:12px">\${o.imagen_url?`<img src="\${o.imagen_url}" style="width:100%;border-radius:6px;margin-bottom:8px">`:""}  <h4 style="margin:0 0 6px">\${o.titulo}</h4><p style="color:#666;font-size:13px">\${o.descripcion||""}</p>\${o.precio_original?`<s style="color:#999">\${o.precio_original}€</s> `:""}\${o.precio_oferta?`<strong style="color:#e53935;font-size:18px">\${o.precio_oferta}€</strong>`:""}</div>`).join(""); }');
    buf.writeln('      else if(tipo==="horarios"){ html=`<table style="width:100%;border-collapse:collapse">\${(c.horarios||[]).map(h=>`<tr style="border-bottom:1px solid #f5f5f5"><td style="padding:8px 12px;font-weight:bold">\${h.dia}</td><td style="padding:8px 12px;color:\${h.cerrado?"#e53935":"#2e7d32"}">\${h.cerrado?"Cerrado":`\${h.apertura} – \${h.cierre}`}</td></tr>`).join("")}</table>`; }');
    buf.writeln('      render(doc.id, html, true);');
    buf.writeln('    });');
    buf.writeln('  });');

    // Reseñas / Valoraciones
    buf.writeln('  (function(){');
    buf.writeln('    var el=document.getElementById("fluixcrm_resenas");if(!el)return;');
    buf.writeln('    el.innerHTML="<p style=\'color:#999;text-align:center\'>Cargando reseñas…</p>";');
    buf.writeln('    db.collection("empresas").doc(EMPRESA).collection("valoraciones").orderBy("fecha_creacion","desc").limit(10).get().then(function(snap){');
    buf.writeln('      if(snap.empty){el.innerHTML="";return;}');
    buf.writeln('      var total=snap.size,suma=0;');
    buf.writeln('      var items=snap.docs.map(function(d){var v=d.data();suma+=v.estrellas||v.calificacion||0;return v;});');
    buf.writeln('      var media=(suma/total).toFixed(1);');
    buf.writeln('      var estrellas=function(n){var s="";for(var i=1;i<=5;i++)s+=\'<svg width="14" height="14" viewBox="0 0 24 24" fill="\'+(i<=Math.round(n)?"#c9a24a":"#e2d8c9")+\'" xmlns="http://www.w3.org/2000/svg"><polygon points="12 2 15.09 8.26 22 9.27 17 14.14 18.18 21.02 12 17.77 5.82 21.02 7 14.14 2 9.27 8.91 8.26 12 2"/></svg>\';return s;};');
    buf.writeln('      var html=\'<div style="font-family:var(--font-sans,sans-serif)">\'+');
    buf.writeln('        \'<div style="display:flex;align-items:center;gap:12px;margin-bottom:1.5rem;padding-bottom:1rem;border-bottom:1px solid var(--border,#e2d8c9)">\'+');
    buf.writeln('          \'<span style="font-family:var(--font-serif,serif);font-size:3rem;font-weight:400;line-height:1">\'+media+\'</span>\'+');
    buf.writeln('          \'<div><div style="display:flex;gap:2px">\'+estrellas(parseFloat(media))+\'</div><div style="font-size:12px;color:var(--muted,#8a7b6e);margin-top:4px">\'+total+\' reseña\'+(total!==1?"s":"")+\'</div></div>\'+');
    buf.writeln('        \'</div>\'+');
    buf.writeln('        items.slice(0,5).map(function(v){');
    buf.writeln('          var stars=v.estrellas||v.calificacion||0;');
    buf.writeln('          var nombre=v.cliente_nombre||v.nombre||v.autor||"Cliente";');
    buf.writeln('          var texto=v.comentario||v.texto||v.resena||"";');
    buf.writeln('          var fecha=v.fecha_creacion?.toDate?v.fecha_creacion.toDate().toLocaleDateString("es-ES"):"";');
    buf.writeln('          return\'<div style="padding:1rem 0;border-bottom:1px solid var(--border,#e2d8c9)">\'+');
    buf.writeln('            \'<div style="display:flex;justify-content:space-between;margin-bottom:6px">\'+');
    buf.writeln('              \'<div style="display:flex;gap:2px">\'+estrellas(stars)+\'</div>\'+');
    buf.writeln('              \'<span style="font-size:11px;color:var(--muted,#8a7b6e)">\'+fecha+\'</span>\'+');
    buf.writeln('            \'</div>\'+');
    buf.writeln('            (texto?\'<p style="font-size:.88rem;line-height:1.6;margin:0 0 6px">\'+texto+\'</p>\':\'\') +');
    buf.writeln('            \'<span style="font-size:.78rem;font-weight:600;color:var(--primary,#6b1e2a)">\'+nombre+\'</span>\'+');
    buf.writeln('          \'</div>\';');
    buf.writeln('        }).join("")+');
    buf.writeln('      \'</div>\';');
    buf.writeln('      el.innerHTML=html;');
    buf.writeln('    }).catch(function(){el.innerHTML="";});');
    buf.writeln('  })();');
    buf.writeln('');

    // Blog
    buf.writeln('  db.collection("empresas").doc(EMPRESA).collection("blog").where("publicada","==",true).orderBy("fecha_publicacion","desc").limit(6).onSnapshot(snap=>{');
    buf.writeln('    const el=document.getElementById("fluixcrm_blog");if(!el)return;');
    buf.writeln('    if(snap.empty){el.innerHTML="<p>Sin noticias por el momento.</p>";return;}');
    buf.writeln('    el.innerHTML=`<div style="display:grid;grid-template-columns:repeat(auto-fill,minmax(280px,1fr));gap:18px">\${snap.docs.map(d=>{const b=d.data();return`<article style="border:1px solid #eee;border-radius:10px;overflow:hidden">\${b.imagen_url?`<img src="\${b.imagen_url}" style="width:100%;height:160px;object-fit:cover">`:"<div style=\\"height:6px;background:#1976D2\\"></div>"}<div style="padding:14px"><h4 style="margin:0 0 8px">\${b.titulo}</h4><p style="color:#666;font-size:13px;margin:0 0 10px">\${b.resumen||""}</p><small style="color:#999">\${new Date(b.fecha_publicacion?.toDate?.()??b.fecha_publicacion).toLocaleDateString("es-ES")}</small></div></article>`}).join("")}</div>`;');
    buf.writeln('  });');

    buf.writeln('})();');
    buf.writeln('</script>');
    buf.writeln('<!-- ────────────────────────────────────────────────────── -->');

    return buf.toString();
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // ITEMS GENÉRICOS (data-fluix)
  // ═══════════════════════════════════════════════════════════════════════════

  /// Guarda la lista de items genéricos de una sección de tipo `generico`
  Future<void> guardarItemsGenericos(
      String empresaId, String seccionId, List<Map<String, dynamic>> items) async {
    await _firestore
        .collection('empresas')
        .doc(empresaId)
        .collection('contenido_web')
        .doc(seccionId)
        .update({
      'contenido.items': items,
      'fecha_actualizacion': FieldValue.serverTimestamp(),
    });
  }

  /// Actualiza el nombre de una sección
  Future<void> actualizarNombreSeccion(
      String empresaId, String seccionId, String nombre) async {
    await _firestore
        .collection('empresas')
        .doc(empresaId)
        .collection('contenido_web')
        .doc(seccionId)
        .update({
      'nombre': nombre,
      'fecha_actualizacion': FieldValue.serverTimestamp(),
    });
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // GENERADOR DE SCRIPT HOSTINGER (data-fluix)
  // ═══════════════════════════════════════════════════════════════════════════

  // ── Fluix Web SDK — script completo ─────────────────────────────────────
  // Detecta módulos data-fluix-* en el DOM y conecta con Firestore.
  // Uso en HTML: <div data-fluix-agenda></div>  → agenda en tiempo real
  //              <div data-fluix-catalogo></div> → catálogo
  //              <div data-fluix-blog></div>      → blog/noticias (filtra por ?categoria=slug)
  //              <nav data-fluix-blog-categorias></nav> → filtros por categoría del blog
  //              <div data-fluix-contacto></div>  → formulario de contacto
  //              <div data-fluix-resenas></div>   → valoraciones
  //              <div data-fluix-seccion="id"></div> → sección personalizada
  // Atributos de config: data-fluix-limite, data-fluix-tipo, data-fluix-ciudad, data-fluix-categoria

  /// Genera el Fluix Web SDK para Hostinger (snippet inline — uso legacy)
  String generarScriptHostinger(String empresaId) {
    final sdk = _fluixWebSdk.replaceAll('__EMPRESA__', empresaId);
    return '<script src="https://www.gstatic.com/firebasejs/9.23.0/firebase-app-compat.js"></script>\n'
        '<script src="https://www.gstatic.com/firebasejs/9.23.0/firebase-firestore-compat.js"></script>\n'
        '<script src="https://www.gstatic.com/firebasejs/9.23.0/firebase-auth-compat.js"></script>\n'
        '<script src="https://www.gstatic.com/firebasejs/9.23.0/firebase-messaging-compat.js"></script>\n'
        '<script>\n$sdk\n</script>\n';
  }

  /// URL pública del script en Firebase Storage (nunca cambia para una empresa).
  /// El HTML solo necesita este <script src> una vez.
  static String urlScript(String empresaId) {
    final path = Uri.encodeComponent('empresas/$empresaId/fluix-sdk.js');
    return 'https://firebasestorage.googleapis.com/v0/b/planeaapp-4bea4.appspot.com/o/$path?alt=media';
  }

  /// Snippet HTML listo para pegar en Hostinger (usa URL en lugar de inline)
  static String snippetHtmlScript(String empresaId) {
    final url = urlScript(empresaId);
    return '<script src="https://www.gstatic.com/firebasejs/9.23.0/firebase-app-compat.js"></script>\n'
        '<script src="https://www.gstatic.com/firebasejs/9.23.0/firebase-firestore-compat.js"></script>\n'
        '<script src="https://www.gstatic.com/firebasejs/9.23.0/firebase-auth-compat.js"></script>\n'
        '<script src="https://www.gstatic.com/firebasejs/9.23.0/firebase-messaging-compat.js"></script>\n'
        '<script src="$url"></script>';
  }

  /// Sube el JS a Firebase Storage. Solo re-sube si el contenido cambió (hash distinto).
  /// Llamar al abrir el módulo web — se ejecuta en ~500ms y no bloquea la UI.
  Future<void> desplegarScript(String empresaId) async {
    // Saltar en desktop: el SDK JS es solo para la web pública, no para la app
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.windows ||
         defaultTargetPlatform == TargetPlatform.macOS ||
         defaultTargetPlatform == TargetPlatform.linux)) return;
    try {
      final contenido = _fluixWebSdk.replaceAll('__EMPRESA__', empresaId);
      final hash = sha256.convert(utf8.encode(contenido)).toString();

      final versionRef = _firestore
          .collection('empresas').doc(empresaId)
          .collection('config_web').doc('script_version');
      final snap = await versionRef.get();
      if (snap.exists && snap.data()?['hash'] == hash) return; // ya actualizado

      final ref = _storage.ref('empresas/$empresaId/fluix-sdk.js');
      await ref.putData(
        Uint8List.fromList(utf8.encode(contenido)),
        SettableMetadata(
          contentType: 'application/javascript',
          cacheControl: 'public, max-age=300',
        ),
      );
      await versionRef.set({
        'hash': hash,
        'actualizado': FieldValue.serverTimestamp(),
      });
    } catch (_) {} // no bloquea si hay error de permisos o red
  }

  // ── CACHÉ WEB ESTÁTICA ───────────────────────────────────────────────────────
  // Genera catalogo-data.js, autores-data.js y eventos-data.js en Firebase Storage.
  // La web los carga como <script> estático → 0 lecturas Firestore por visita.
  // Se llama (unawaited) después de cada guardar/eliminar/toggle en las 3 colecciones.

  Future<void> publicarCacheWeb(String empresaId) async {
    // DESACTIVADO (2026-12): la caché de las webs la regenera ahora SOLO la Cloud Function
    // (functions/src/nazariCache.ts) cada vez que cambia Firestore. Esta versión leía 3
    // colecciones completas desde el móvil en cada edición, escribía en otra ruta
    // (cache/{empresaId}/…) que ninguna web usa y con otro formato, y pisaba nada útil.
    // Se deja el método (y sus llamadas) para no tocar más código; no hace nada.
    if (!_cacheDesdeAppActiva) return;

    // En Windows/macOS/Linux los uploads de Storage pueden crashear el proceso
    // nativo. El caché JS se regenera igualmente desde los triggers de Cloud
    // Functions (nazariCache.ts) al cambiar Firestore. No es necesario aquí.
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.windows ||
         defaultTargetPlatform == TargetPlatform.macOS ||
         defaultTargetPlatform == TargetPlatform.linux)) return;

    try {
      final results = await Future.wait([
        _firestore.collection('empresas').doc(empresaId)
            .collection('catalogo_web').where('activo', isEqualTo: true).get(),
        _firestore.collection('empresas').doc(empresaId)
            .collection('autores').get(),
        _firestore.collection('empresas').doc(empresaId)
            .collection('eventos').get(),
      ]);

      final ts = DateTime.now().millisecondsSinceEpoch;

      final catalogo = results[0].docs
          .map((d) => _toJsonMap({...d.data(), 'id': d.id}))
          .toList();
      final autores = results[1].docs
          .where((d) => d.data()['eliminado'] != true && d.data()['activo'] != false)
          .map((d) => _toJsonMap({...d.data(), 'id': d.id}))
          .toList();
      final eventos = results[2].docs
          .where((d) => d.data()['eliminado'] != true)
          .map((d) => _toJsonMap({...d.data(), 'id': d.id}))
          .toList();

      // Paths por empresa — evita contaminación entre clientes Fluix.
      // catalogo-data.js exporta LIBROS (catalogo.html legacy) + _NAZ_CAT_CACHE (index.html)
      final catalogoJson = jsonEncode(catalogo);
      await Future.wait([
        _subirJsCache('cache/$empresaId/catalogo-data.js',
            'var LIBROS=$catalogoJson;window._NAZ_CAT_CACHE={docs:LIBROS,ts:$ts};'),
        _subirJsCache('cache/$empresaId/autores-data.js',
            'window._NAZ_AUT_CACHE=${jsonEncode({'docs': autores, 'ts': ts})};'),
        _subirJsCache('cache/$empresaId/eventos-data.js',
            'window._NAZ_EVT_CACHE=${jsonEncode({'docs': eventos, 'ts': ts})};'),
      ]);
      print('✅ publicarCacheWeb: cache estática actualizada');
    } catch (e) {
      print('⚠️ publicarCacheWeb: $e');
    }
  }

  Future<void> _subirJsCache(String path, String contenido) async {
    final ref = _storage.ref(path);
    await ref.putData(
      Uint8List.fromList(utf8.encode(contenido)),
      SettableMetadata(
        contentType: 'application/javascript',
        cacheControl: 'public, max-age=300',
      ),
    );
  }

  /// Convierte un Map de Firestore a un Map JSON-serializable.
  /// Timestamps → milliseconds, FieldValue y tipos no serializables → null.
  static Map<String, dynamic> _toJsonMap(Map<String, dynamic> m) =>
      m.map((k, v) => MapEntry(k, _toJsonValue(v)));

  static dynamic _toJsonValue(dynamic v) {
    if (v == null || v is String || v is num || v is bool) return v;
    if (v is Timestamp) return v.millisecondsSinceEpoch;
    if (v is DateTime) return v.millisecondsSinceEpoch;
    if (v is Map) return (v as Map).map((k, val) => MapEntry(k.toString(), _toJsonValue(val)));
    if (v is List) return v.map(_toJsonValue).toList();
    return null; // FieldValue, GeoPoint y otros no serializables
  }

  // ── FIN CACHÉ WEB ESTÁTICA ───────────────────────────────────────────────────

  /// Contenido del service worker que el cliente debe subir a /firebase-messaging-sw.js
  static String generarServiceWorkerPush() => '''
importScripts('https://www.gstatic.com/firebasejs/9.23.0/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/9.23.0/firebase-messaging-compat.js');
firebase.initializeApp({
  apiKey:"AIzaSyCVK8AUerxlYcr6N1fZg6t0RL8c7ajfNzU",
  authDomain:"planeaapp-4bea4.firebaseapp.com",
  projectId:"planeaapp-4bea4",
  messagingSenderId:"1085482191658",
  appId:"1:1085482191658:web:c5461353b123ab92d62c53"
});
const messaging = firebase.messaging();
messaging.onBackgroundMessage(function(payload) {
  const n = payload.notification || {};
  self.registration.showNotification(n.title || 'Nueva actualización', {
    body: n.body || '',
    icon: n.icon || '/favicon.ico',
    badge: '/favicon.ico',
    data: payload.data || {}
  });
});
''';

  // ── Push config ──────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>?> obtenerConfigPush(String empresaId) async {
    final doc = await _firestore
        .collection('empresas').doc(empresaId)
        .collection('config_web').doc('push_config')
        .get();
    return doc.exists ? doc.data() : null;
  }

  Future<void> guardarConfigPush(String empresaId, String vapidKey) async {
    await _firestore
        .collection('empresas').doc(empresaId)
        .collection('config_web').doc('push_config')
        .set({'vapid_key': vapidKey}, SetOptions(merge: true));
  }

  // ── CDN config ───────────────────────────────────────────────────────────────

  Stream<Map<String, dynamic>> obtenerConfigCdn(String empresaId) {
    return _firestore
        .collection('empresas').doc(empresaId)
        .collection('config_web').doc('cdn_config')
        .snapshots()
        .map((doc) => doc.exists ? doc.data()! : <String, dynamic>{});
  }

  Future<void> guardarConfigCdn(String empresaId, Map<String, String> cfg) async {
    await _firestore
        .collection('empresas').doc(empresaId)
        .collection('config_web').doc('cdn_config')
        .set(cfg, SetOptions(merge: true));
  }

  // Raw JS SDK — usa __EMPRESA__ como placeholder; se reemplaza en tiempo real
  static const String _fluixWebSdk = r'''
(function(){
  /* ── Firebase ── */
  var CFG={apiKey:"AIzaSyCVK8AUerxlYcr6N1fZg6t0RL8c7ajfNzU",authDomain:"planeaapp-4bea4.firebaseapp.com",projectId:"planeaapp-4bea4",storageBucket:"planeaapp-4bea4.firebasestorage.app",messagingSenderId:"1085482191658",appId:"1:1085482191658:web:c5461353b123ab92d62c53"};
  var app=(firebase.apps||[]).find(function(a){return a&&a.name==="FluixApp";})||firebase.initializeApp(CFG,"FluixApp");
  var db=firebase.firestore();
  var auth=firebase.auth();
  var EMPRESA="__EMPRESA__";

  /* ── Helpers ── */
  function fcfg(el,k,def){return el.getAttribute("data-fluix-"+k)||def||"";}
  function fmtFecha(ts){
    var d=ts&&ts.toDate?ts.toDate():(ts?new Date(ts):null);
    if(!d||isNaN(d))return"";
    return d.toLocaleDateString("es-ES",{day:"2-digit",month:"2-digit",year:"numeric"});
  }
  function fmtCarta(ts){
    var d=ts&&ts.toDate?ts.toDate():(ts?new Date(ts):null);
    if(!d||isNaN(d))return{dia:"",mes:"",anio:""};
    var M=["ENE","FEB","MAR","ABR","MAY","JUN","JUL","AGO","SEP","OCT","NOV","DIC"];
    return{dia:String(d.getDate()).padStart(2,"0"),mes:M[d.getMonth()],anio:d.getFullYear()};
  }
  function wField(ce,campo,item){
    var v=item[campo],tag=ce.tagName.toLowerCase();
    // Para 'categoria': preferir el array 'categorias' si existe
    if(campo==="categoria"&&item.categorias&&item.categorias.length){v=item.categorias.join(", ");}
    if(v===undefined||v===null){if(tag==="img")ce.style.display="none";return;}
    if(campo==="fecha"){ce.textContent=fmtFecha(v);return;}
    if(tag==="img"){ce.src=v||"";ce.style.display=v?"":"none";return;}
    if(tag==="a"){ce.href=v||"#";return;}
    if(Array.isArray(v)){ce.textContent=v.map(function(a){return typeof a==="object"?a.nombre||"":String(a);}).filter(Boolean).join(", ");return;}
    ce.textContent=v;
  }
  function fillFields(root,item){
    root.querySelectorAll("[data-fluix-campo]").forEach(function(ce){wField(ce,ce.getAttribute("data-fluix-campo"),item);});
  }
  function renderTpl(container,tpl,items){
    var cur={};
    container.querySelectorAll("[data-fluix-id]").forEach(function(el){cur[el.getAttribute("data-fluix-id")]=el;});
    var del=Object.assign({},cur);
    items.forEach(function(item){
      var id=item.id||Math.random().toString(36).slice(2),el=cur[id];
      if(!el){var cl=tpl.content.cloneNode(true);el=cl.firstElementChild;el.setAttribute("data-fluix-id",id);container.appendChild(el);}
      delete del[id];
      fillFields(el,item);
    });
    Object.values(del).forEach(function(el){el.remove();});
  }

  /* ── SEO automático: inyecta <title>, meta y JSON-LD por contenido ── */
  function injectSeo(titulo,desc,img,jsonld){
    var h=document.head;
    if(titulo)document.title=titulo;
    function setM(sel,attr,val,content){if(!val)return;var m=h.querySelector(sel)||document.createElement("meta");m.setAttribute(attr,val);if(content!==undefined)m.content=content;if(!m.parentNode)h.appendChild(m);}
    setM('meta[name="description"]',"name","description",desc||"");
    setM('meta[property="og:title"]',"property","og:title",titulo||"");
    setM('meta[property="og:description"]',"property","og:description",desc||"");
    if(img)setM('meta[property="og:image"]',"property","og:image",img);
    setM('meta[property="og:type"]',"property","og:type","website");
    if(jsonld){var s=document.getElementById("fluix-jsonld")||document.createElement("script");s.id="fluix-jsonld";s.type="application/ld+json";s.textContent=JSON.stringify(jsonld);if(!s.parentNode)h.appendChild(s);}
  }

  /* ══ Módulo: data-fluix-agenda ══════════════════════════════════════ */
  function modAgenda(){
    document.querySelectorAll("[data-fluix-agenda]").forEach(function(el){
      var limite=parseInt(fcfg(el,"limite","50")),tipos=fcfg(el,"tipo","").split(",").map(function(s){return s.trim();}).filter(Boolean),ciudad=fcfg(el,"ciudad",""),detalleUrl=fcfg(el,"detalle-url","?evento="),tpl=el.querySelector("template[data-fluix-item]");
      db.collection("empresas").doc(EMPRESA).collection("eventos").where("activo","==",true).orderBy("fecha").onSnapshot(function(snap){
        var items=[];
        snap.forEach(function(doc){var d=doc.data();d.id=doc.id;if(d.eliminado)return;if(d.activo===false||(!d.activo&&d.publicado===false))return;if(tipos.length&&tipos.indexOf(d.tipo||"")<0)return;if(ciudad&&d.ciudad!==ciudad)return;items.push(d);});
        items=items.slice(0,limite);
        if(!items.length){el.innerHTML='<p class="fluix-vacio">Sin eventos próximos.</p>';return;}
        // Añadir data-tipo y data-fecha para que los filtros client-side funcionen
        if(tpl){
          renderTpl(el,tpl,items);
          el.querySelectorAll("[data-fluix-id]").forEach(function(card,i){
            if(i<items.length){card.setAttribute("data-tipo",items[i].tipo||"");card.setAttribute("data-fecha",items[i].fecha&&items[i].fecha.toDate?items[i].fecha.toDate().toISOString():(items[i].fecha||""));}
          });
          return;
        }
        el.innerHTML=items.map(function(ev){
          var f=fmtCarta(ev.fecha),img=ev.imagen_url?'<img class="ev-img" src="'+ev.imagen_url+'" alt="" loading="lazy">':'';
          var fechaISO=ev.fecha&&ev.fecha.toDate?ev.fecha.toDate().toISOString():"";
          return'<a class="ev-card" href="'+detalleUrl+ev.id+'" data-fluix-id="'+ev.id+'" data-tipo="'+(ev.tipo||"")+'" data-ciudad="'+(ev.ciudad||"")+'" data-fecha="'+fechaISO+'">'
            +'<div class="ev-left">'+img+'<div class="ev-date"><span class="ev-dmes">'+f.mes+'</span><span class="ev-dnum">'+f.dia+'</span><span class="ev-danio">'+f.anio+'</span></div></div>'
            +'<div class="ev-body"><span class="ev-tipo">'+(ev.tipo||"Evento")+'</span>'
            +'<div class="ev-titulo">'+(ev.titulo||"")+'</div>'
            +(ev.subtitulo?'<div class="ev-subtitulo">'+ev.subtitulo+'</div>':"")
            +(ev.lugar?'<div class="ev-lugar">'+ev.lugar+(ev.ciudad&&ev.ciudad!==ev.lugar?", "+ev.ciudad:"")+'</div>':"")
            +'<div class="ev-foot"><span class="ev-hora">'+(ev.hora||"")+'</span><span class="ev-btn">Ver más</span></div>'
            +'</div></a>';
        }).join("");
      });
    });
  }

  /* ══ Módulo: data-fluix-agenda-detalle ══════════════════════════════ */
  function modAgendaDetalle(){
    var el=document.querySelector("[data-fluix-agenda-detalle]");if(!el)return;
    var id=new URLSearchParams(window.location.search).get("evento");
    if(!id){el.style.display="none";return;}
    el.style.display="";
    var base=window.location.pathname;
    var pEv=db.collection("empresas").doc(EMPRESA).collection("eventos").doc(id).get();
    var pTodos=db.collection("empresas").doc(EMPRESA).collection("eventos").where("activo","==",true).orderBy("fecha").get();
    Promise.all([pEv,pTodos]).then(function(res){
      var doc=res[0],snap=res[1];
      if(!doc.exists){el.innerHTML="<p>Evento no encontrado.</p>";return;}
      var todos=[];snap.forEach(function(d){if(!d.data().eliminado)todos.push({id:d.id,titulo:d.data().titulo});});
      var idx=todos.findIndex(function(e){return e.id===id;});
      var prev=idx>0?todos[idx-1]:null;
      var next=idx>=0&&idx<todos.length-1?todos[idx+1]:null;
      function setNav(attr,ev){
        el.querySelectorAll("["+attr+"]").forEach(function(a){
          if(ev){a.href=base+"?evento="+ev.id;a.removeAttribute("hidden");a.style.visibility="";}
          else{a.setAttribute("hidden","");a.style.visibility="hidden";}
        });
      }
      setNav("data-fluix-nav-anterior",prev);
      setNav("data-fluix-nav-siguiente",next);
      var navBar=el.querySelector("[data-fluix-nav]");
      if(navBar){navBar.innerHTML=(prev?'<a class="fluix-nav-prev" href="'+base+"?evento="+prev.id+'">← '+(prev.titulo||"Anterior")+'</a>':'<span></span>')+(next?'<a class="fluix-nav-next" href="'+base+"?evento="+next.id+'">'+(next.titulo||"Siguiente")+' →</a>':'<span></span>');}
      var ev=doc.data();ev.id=doc.id;
      ev.fecha_fmt=fmtFecha(ev.fecha);
      var tpl=el.querySelector("template[data-fluix-item]");
      if(tpl){var cl=tpl.content.cloneNode(true);fillFields(cl.firstElementChild,ev);el.appendChild(cl);}
      else fillFields(el,ev);
      injectSeo(ev.titulo,ev.descripcion||ev.subtitulo,ev.imagen_url,{"@context":"https://schema.org","@type":"Event",name:ev.titulo||"",description:ev.descripcion||ev.subtitulo||"",image:ev.imagen_url||"",startDate:ev.fecha&&ev.fecha.toDate?ev.fecha.toDate().toISOString():""});
    });
  }

  /* ══ Módulo: data-fluix-catalogo ════════════════════════════════════ */
  function modCatalogo(){
    document.querySelectorAll("[data-fluix-catalogo]").forEach(function(el){
      var limite=parseInt(fcfg(el,"limite","50")),cat=fcfg(el,"categoria",""),tpl=el.querySelector("template[data-fluix-item]");
      db.collection("empresas").doc(EMPRESA).collection("catalogo_web").where("activo","==",true).onSnapshot(function(snap){
        var items=[];
        snap.forEach(function(doc){
          var d=doc.data();d.id=doc.id;
          if(cat){
            var cats=(d.categorias&&d.categorias.length)
              ?d.categorias.map(function(c){return String(c).trim().toLowerCase();})
              :(d.categoria||"").split("/").map(function(s){return s.trim().toLowerCase();});
            if(!cats.some(function(c){return c===cat.toLowerCase();}))return;
          }
          items.push(d);
        });
        items.sort(function(a,b){return((a.orden==null?9999:a.orden)-(b.orden==null?9999:b.orden));});
        items=items.slice(0,limite);
        if(!items.length){el.innerHTML="";return;}
        if(tpl){renderTpl(el,tpl,items);return;}
        el.innerHTML=items.map(function(it){
          return'<div class="fluix-cat-item" data-fluix-id="'+it.id+'">'
            +(it.imagen_url?'<img class="fluix-cat-img" src="'+it.imagen_url+'" alt="'+it.nombre+'" loading="lazy">':"")
            +'<div class="fluix-cat-body">'
            +(it.tag?'<span class="fluix-cat-tag">'+it.tag+'</span>':"")
            +'<h3 class="fluix-cat-nombre">'+it.nombre+'</h3>'
            +(function(){var a=(it.autores&&it.autores.length?it.autores.map(function(x){return x.nombre||"";}).filter(Boolean).join(", "):it.campo_autor||"");return a?'<span class="fluix-cat-autor">'+a+'</span>':"";})()
            +(it.descripcion?'<p class="fluix-cat-desc">'+it.descripcion+'</p>':"")
            +(it.precio?'<span class="fluix-cat-precio">'+it.precio+'</span>':"")
            +(it.precio_digital?'<span class="fluix-cat-precio-digital">'+it.precio_digital+'</span>':"")
            +(it.stripe_link?'<a href="'+it.stripe_link+'" target="_blank" rel="noopener" class="fluix-cat-comprar">Comprar</a>':"")
            +'</div></div>';
        }).join("");
      });
    });
  }

  /* ══ Módulo: data-fluix-catalogo-detalle ════════════════════════════ */
  function modCatalogoDetalle(){
    var el=document.querySelector("[data-fluix-catalogo-detalle]");if(!el)return;
    var id=new URLSearchParams(window.location.search).get("item");
    if(!id){el.style.display="none";return;}
    el.style.display="";
    db.collection("empresas").doc(EMPRESA).collection("catalogo_web").doc(id).get().then(function(doc){
      if(!doc.exists){el.innerHTML="<p>Elemento no encontrado.</p>";return;}
      var it=doc.data();it.id=doc.id;
      fillFields(el,it);
      injectSeo(it.nombre,it.descripcion,it.imagen_url,{"@context":"https://schema.org","@type":"Product",name:it.nombre||"",description:it.descripcion||"",image:it.imagen_url||""});
    });
  }

  /* ── Categorías del blog: empresas/{id}/blog_categorias (una sola escucha) ── */
  var _bc=null,_bcSubs=[],_bcOn=false;
  function slugCat(t){return String(t||"").toLowerCase().normalize("NFD").replace(/[̀-ͯ]/g,"").replace(/[^a-z0-9\s-]/g,"").trim().replace(/[\s-]+/g,"-");}
  function blogCats(cb){
    _bcSubs.push(cb);if(_bc)cb(_bc);
    if(_bcOn)return;_bcOn=true;
    function emitir(m){_bc=m;_bcSubs.forEach(function(f){f(m);});}
    db.collection("empresas").doc(EMPRESA).collection("blog_categorias").onSnapshot(function(snap){
      var m={lista:[],porId:{},porSlug:{}};
      snap.forEach(function(d){var c=d.data();if(c.eliminado)return;c.id=d.id;c.slug=c.slug||slugCat(c.nombre);m.lista.push(c);m.porId[d.id]=c;m.porSlug[c.slug]=c;});
      m.lista.sort(function(a,b){return((a.orden||0)-(b.orden||0))||String(a.nombre||"").localeCompare(String(b.nombre||""),"es");});
      emitir(m);
    },function(){emitir({lista:[],porId:{},porSlug:{}});});
  }
  // Categoría de un post: por id; si el post guarda un nombre suelto (datos antiguos), se usa tal cual.
  function catDe(b,m){var id=b.categoria_id||"";if(!id)return null;return m.porId[id]||m.porSlug[id]||{id:id,nombre:id,slug:slugCat(id)};}
  function urlCategoria(slug){var u=new URL(window.location.href);u.searchParams.delete("post");if(slug)u.searchParams.set("categoria",slug);else u.searchParams.delete("categoria");return u.toString();}
  function catDeUrl(){return new URLSearchParams(window.location.search).get("categoria")||"";}

  /* ══ Módulo: data-fluix-blog ════════════════════════════════════════ */
  // data-fluix-categoria="slug" fija la categoría; si no, se usa ?categoria=slug de la URL.
  // Campos extra de la tarjeta: data-fluix-campo="categoria" (nombre) y "categoria_link" (enlace al filtro).
  function modBlog(){
    document.querySelectorAll("[data-fluix-blog]").forEach(function(el){
      var limite=parseInt(fcfg(el,"limite","10")),tipo=fcfg(el,"tipo",""),cat=fcfg(el,"categoria","")||catDeUrl();
      var tpl=el.querySelector("template[data-fluix-blog-card]")||el.querySelector("template[data-fluix-item]");
      if(!tpl)return;
      var docs=null,cats=null;
      function pintar(){
        if(!docs||!cats)return;
        el.querySelectorAll("[data-fluix-post-id],.fluix-blog-vacio").forEach(function(e){e.remove();});
        var n=0;
        docs.forEach(function(doc){
          if(n>=limite)return;
          var b=doc.data();b.id=doc.id;
          if(b.eliminado)return;
          if(tipo&&b.tipo!==tipo)return;
          var cc=catDe(b,cats);
          if(cat&&(!cc||cc.slug!==cat))return;
          n++;
          var cl=tpl.content.cloneNode(true),art=cl.firstElementChild;
          art.setAttribute("data-fluix-post-id",doc.id);
          if(cc)art.setAttribute("data-fluix-categoria-slug",cc.slug);
          art.querySelectorAll("[data-fluix-campo]").forEach(function(ce){
            var c=ce.getAttribute("data-fluix-campo");
            if(c==="imagen_url"){ce.src=b.imagen_url||"";ce.alt=b.imagen_alt||b.titulo||"";ce.style.display=b.imagen_url?"":"none";}
            else if(c==="link"){var u=new URL(window.location.href);u.searchParams.delete("categoria");u.searchParams.set("post",b.slug||doc.id);ce.href=u.toString();}
            else if(c==="fecha"){var ts=b.fecha_publicacion,d=ts&&ts.toDate?ts.toDate():new Date(ts);ce.textContent=d.toLocaleDateString("es-ES");}
            else if(c==="categoria"){ce.textContent=cc?cc.nombre:"";ce.style.display=cc?"":"none";}
            else if(c==="categoria_link"){if(cc){ce.href=urlCategoria(cc.slug);}else{ce.style.display="none";}}
            else ce.textContent=b[c]||"";
          });
          el.appendChild(cl);
        });
        if(!n){var p=document.createElement("p");p.className="fluix-blog-vacio";p.textContent=fcfg(el,"vacio",cat?"Todavía no hay artículos en esta categoría.":"Todavía no hay artículos publicados.");el.appendChild(p);}
      }
      blogCats(function(m){cats=m;pintar();});
      db.collection("empresas").doc(EMPRESA).collection("blog").where("publicada","==",true).orderBy("fecha_publicacion","desc").onSnapshot(function(snap){docs=snap.docs;pintar();});
    });
  }

  /* ══ Módulo: data-fluix-blog-categorias ═════════════════════════════ */
  // Barra de filtros con «Todas» + cada categoría creada en la app (en tiempo real).
  // Opcional: <template data-fluix-item> con data-fluix-campo="link" y "nombre";
  // data-fluix-todas="Texto" (vacío = sin botón «Todas»).
  // [data-fluix-blog-categoria-titulo] muestra el nombre de la categoría elegida.
  function modBlogCategorias(){
    var actual=catDeUrl(),tituloBase=document.title,enPost=!!new URLSearchParams(window.location.search).get("post");
    blogCats(function(m){
      var sel=m.porSlug[actual];
      document.querySelectorAll("[data-fluix-blog-categoria-titulo]").forEach(function(t){t.textContent=sel?sel.nombre:"";t.hidden=!sel;});
      if(!enPost)document.title=sel?sel.nombre+" · "+tituloBase:tituloBase;
      document.querySelectorAll("[data-fluix-blog-categorias]").forEach(function(el){
        var tpl=el.querySelector("template[data-fluix-item]");
        el.querySelectorAll("[data-fluix-cat]").forEach(function(e){e.remove();});
        var todas=el.hasAttribute("data-fluix-todas")?el.getAttribute("data-fluix-todas"):"Todas";
        var items=(todas?[{nombre:todas,slug:""}]:[]).concat(m.lista);
        items.forEach(function(c){
          var nodo;
          if(tpl){nodo=tpl.content.cloneNode(true).firstElementChild;}
          else{nodo=document.createElement("a");nodo.className="fluix-cat";nodo.setAttribute("data-fluix-campo","link");var sp=document.createElement("span");sp.setAttribute("data-fluix-campo","nombre");nodo.appendChild(sp);}
          nodo.setAttribute("data-fluix-cat",c.slug||"todas");
          var activo=(c.slug||"")===(sel?actual:"");
          var enl=nodo.matches("a")?[nodo]:Array.prototype.slice.call(nodo.querySelectorAll('a,[data-fluix-campo="link"]'));
          nodo.querySelectorAll('[data-fluix-campo="nombre"]').forEach(function(t){t.textContent=c.nombre||"";});
          enl.forEach(function(a){a.href=urlCategoria(c.slug);if(activo)a.setAttribute("aria-current","page");});
          if(activo)nodo.classList.add("activa");
          el.appendChild(nodo);
        });
      });
    });
  }

  /* ══ Módulo: data-fluix-blog-post ═══════════════════════════════════ */
  function modBlogPost(){
    var el=document.querySelector("[data-fluix-blog-post]");if(!el)return;
    var slug=new URLSearchParams(window.location.search).get("post");
    if(!slug)return;
    el.style.display="";
    db.collection("empresas").doc(EMPRESA).collection("blog").where("slug","==",slug).where("publicada","==",true).limit(1).get().then(function(snap){
      if(snap.empty){el.innerHTML="<p>Artículo no encontrado.</p>";return;}
      var b=snap.docs[0].data();
      var todasImgs=[b.imagen_url].concat(b.imagenes||[]).filter(Boolean);
      el.querySelectorAll("[data-fluix-campo]").forEach(function(ce){
        var c=ce.getAttribute("data-fluix-campo");
        if(c==="imagen_url"){
          if(todasImgs.length>1){
            ce.outerHTML=_buildCarousel(todasImgs,"fluix-post-carousel");
          } else {
            ce.src=b.imagen_url||"";ce.alt=b.imagen_alt||b.titulo||"";ce.style.display=b.imagen_url?"":"none";
          }
        } else if(c==="contenido"){var _bh=b.contenido_html||"";var _bc=b.contenido||"";if(_bh){ce.innerHTML=_bh;}else if(window.marked&&_bc&&!_bc.trim().startsWith("[")){ce.innerHTML=marked.parse(_bc,{breaks:true});}else if(_bh||_bc){ce.innerHTML=_bh||"";/* Delta JSON sin html pre-renderizado */}}
        else if(c==="fecha"){var ts=b.fecha_publicacion,d=ts&&ts.toDate?ts.toDate():new Date(ts);ce.textContent=d.toLocaleDateString("es-ES");}
        else if(c==="categoria"||c==="categoria_link"){(function(ce,c){ce.style.display="none";blogCats(function(m){var cc=catDe(b,m);ce.style.display=cc?"":"none";if(!cc)return;if(c==="categoria")ce.textContent=cc.nombre;else ce.href=urlCategoria(cc.slug);});})(ce,c);}
        else ce.textContent=b[c]||"";
      });
      var seo=b.seo||{},art={"@context":"https://schema.org","@type":"Article",headline:b.titulo||"",description:seo.meta_description||b.resumen||"",image:b.imagen_url||"",datePublished:b.fecha_publicacion&&b.fecha_publicacion.toDate?b.fecha_publicacion.toDate().toISOString():"",author:b.autor?{"@type":"Person",name:b.autor}:undefined};
      var faq=(b.faq||[]).filter(function(f){return f&&f.pregunta&&f.respuesta;});
      injectSeo(seo.meta_title||b.titulo,seo.meta_description||b.resumen,b.imagen_url,faq.length?{"@context":"https://schema.org","@graph":[art,{"@type":"FAQPage",mainEntity:faq.map(function(f){return{"@type":"Question",name:f.pregunta,acceptedAnswer:{"@type":"Answer",text:f.respuesta}};})}]}:art);
      if(seo.keywords&&seo.keywords.length){var mk=document.head.querySelector('meta[name="keywords"]')||document.createElement("meta");mk.name="keywords";mk.content=seo.keywords.join(", ");if(!mk.parentNode)document.head.appendChild(mk);}
    });
  }

  /* ── Helper: carrusel HTML ligero ────────────────────────────────── */
  function _buildCarousel(imgs,idPrefix){
    var id=idPrefix+Math.random().toString(36).slice(2);
    var slides=imgs.map(function(u,i){return'<div class="fluix-slide" style="min-width:100%;scroll-snap-align:start"><img src="'+u+'" style="width:100%;height:100%;object-fit:cover" loading="lazy"></div>';}).join("");
    var dots=imgs.map(function(_,i){return'<span class="fluix-dot" data-i="'+i+'" style="display:inline-block;width:8px;height:8px;border-radius:50%;background:'+(i===0?"#fff":"rgba(255,255,255,.5)")+';margin:0 3px;cursor:pointer;transition:all .2s"></span>';}).join("");
    setTimeout(function(){
      var wrap=document.getElementById(id);if(!wrap)return;
      var track=wrap.querySelector(".fluix-track");
      var dotEls=wrap.querySelectorAll(".fluix-dot");
      var cur=0;
      function go(n){cur=Math.max(0,Math.min(n,imgs.length-1));track.scrollTo({left:cur*track.offsetWidth,behavior:"smooth"});dotEls.forEach(function(d,i){d.style.background=i===cur?"#fff":"rgba(255,255,255,.5)";d.style.width=i===cur?"18px":"8px";});}
      dotEls.forEach(function(d){d.addEventListener("click",function(){go(parseInt(d.getAttribute("data-i")));});});
      wrap.querySelector(".fluix-prev").addEventListener("click",function(){go(cur-1);});
      wrap.querySelector(".fluix-next").addEventListener("click",function(){go(cur+1);});
    },0);
    return '<div id="'+id+'" style="position:relative;overflow:hidden;border-radius:inherit">'
      +'<div class="fluix-track" style="display:flex;overflow:hidden;scroll-snap-type:x mandatory;height:100%">'+slides+'</div>'
      +'<button class="fluix-prev" style="position:absolute;left:8px;top:50%;transform:translateY(-50%);background:rgba(0,0,0,.4);color:#fff;border:none;border-radius:50%;width:32px;height:32px;cursor:pointer;font-size:16px">‹</button>'
      +'<button class="fluix-next" style="position:absolute;right:8px;top:50%;transform:translateY(-50%);background:rgba(0,0,0,.4);color:#fff;border:none;border-radius:50%;width:32px;height:32px;cursor:pointer;font-size:16px">›</button>'
      +'<div style="position:absolute;bottom:10px;left:0;right:0;text-align:center">'+dots+'</div>'
      +'</div>';
  }

  /* ══ Módulo: data-fluix-contacto ════════════════════════════════════ */
  function modContacto(){
    document.querySelectorAll("[data-fluix-contacto]").forEach(function(el){
      var titulo=fcfg(el,"titulo","Contáctanos");
      var form=el.tagName.toLowerCase()==="form"?el:el.querySelector("form");
      if(!form){
        el.innerHTML='<form><h3>'+titulo+'</h3>'
          +'<input name="nombre" placeholder="Tu nombre" required style="display:block;width:100%;padding:10px;margin:6px 0;border:1px solid #ddd;border-radius:6px">'
          +'<input name="email" type="email" placeholder="Tu email" required style="display:block;width:100%;padding:10px;margin:6px 0;border:1px solid #ddd;border-radius:6px">'
          +'<textarea name="mensaje" rows="4" placeholder="Tu mensaje" required style="display:block;width:100%;padding:10px;margin:6px 0;border:1px solid #ddd;border-radius:6px;resize:vertical"></textarea>'
          +'<button type="submit" style="background:#1976D2;color:#fff;border:none;padding:12px 24px;border-radius:6px;cursor:pointer;font-size:14px">Enviar</button></form>';
        form=el.querySelector("form");
      }
      form.addEventListener("submit",function(e){
        e.preventDefault();
        var fd=new FormData(e.target);
        db.collection("empresas").doc(EMPRESA).collection("contacto_web").add({
          nombre:fd.get("nombre"),email:fd.get("email"),mensaje:fd.get("mensaje"),
          fecha:firebase.firestore.FieldValue.serverTimestamp(),leido:false
        }).then(function(){e.target.innerHTML='<p style="color:green;font-weight:bold">✅ Mensaje enviado.</p>';})
          .catch(function(err){alert("Error: "+err.message);});
      });
    });
  }

  /* ══ Módulo: data-fluix-resenas ═════════════════════════════════════ */
  function modResenas(){
    document.querySelectorAll("[data-fluix-resenas]").forEach(function(el){
      var limite=parseInt(fcfg(el,"limite","5")),tpl=el.querySelector("template[data-fluix-item]");
      db.collection("empresas").doc(EMPRESA).collection("valoraciones").orderBy("fecha_creacion","desc").limit(limite).get().then(function(snap){
        if(snap.empty){el.innerHTML="";return;}
        var suma=0,items=snap.docs.map(function(d){var v=d.data();v.id=d.id;suma+=v.estrellas||v.calificacion||0;return v;});
        if(tpl){
          items.forEach(function(v){
            v.fecha=fmtFecha(v.fecha_creacion);
            v.nombre=v.cliente_nombre||v.nombre||"Cliente";
            v.texto=v.comentario||v.texto||"";
            var cl=tpl.content.cloneNode(true);fillFields(cl.firstElementChild,v);el.appendChild(cl);
          });
          return;
        }
        var media=(suma/items.length).toFixed(1);
        el.innerHTML='<div style="font-size:2rem;font-weight:700">'+media+' ★</div><p>'+items.length+' reseña'+(items.length!==1?'s':"")+'</p>'
          +items.map(function(v){
            return'<div style="padding:1rem 0;border-bottom:1px solid #eee">'
              +'<div>'+"★".repeat(Math.round(v.estrellas||v.calificacion||0))+'</div>'
              +(v.comentario||v.texto?'<p style="margin:.5rem 0">'+(v.comentario||v.texto)+'</p>':"")
              +'<strong>'+(v.cliente_nombre||v.nombre||"Cliente")+'</strong>'
              +'</div>';
          }).join("");
      });
    });
  }

  /* ══ Módulo: data-fluix-seccion ═════════════════════════════════════ */
  function modSecciones(){
    document.querySelectorAll("[data-fluix-seccion]").forEach(function(el){
      var sid=el.getAttribute("data-fluix-seccion"),tpl=el.querySelector("template[data-fluix-plantilla]"),lista=tpl?el.querySelector("[data-fluix-lista]"):null;
      db.collection("empresas").doc(EMPRESA).collection("contenido_web").doc(sid).onSnapshot(function(doc){
        if(!doc.exists)return;
        var d=doc.data();
        el.style.display=d.activa===false?"none":"";
        var items=(d.contenido&&d.contenido.items)||[];
        if(tpl&&lista){
          var cur={};
          lista.querySelectorAll("[data-fluix-item]").forEach(function(e){cur[e.getAttribute("data-fluix-item")]=e;});
          var del=Object.assign({},cur);
          items.forEach(function(item){
            var e=cur[item.id];
            if(!e){var cl=tpl.content.cloneNode(true);e=cl.firstElementChild;e.setAttribute("data-fluix-item",item.id);lista.appendChild(e);}
            delete del[item.id];
            e.style.display=item.disponible===false?"none":"";
            fillFields(e,item);
          });
          Object.values(del).forEach(function(e){e.remove();});
        }
      });
    });
  }

  /* ══ Módulo: data-fluix-push ════════════════════════════════════════ */
  function modPush(){
    document.querySelectorAll("[data-fluix-push]").forEach(function(el){
      if(!("Notification" in window)){el.style.display="none";return;}
      var texto=el.getAttribute("data-fluix-texto")||"Activar notificaciones";
      var btn=document.createElement("button");
      btn.textContent=texto;
      btn.style.cssText="background:#E11D48;color:#fff;border:none;padding:12px 24px;border-radius:8px;cursor:pointer;font-size:14px;font-weight:600";
      function marcarActivo(){btn.textContent="✓ Notificaciones activadas";btn.disabled=true;btn.style.background="#10B981";}
      function marcarBloqueado(){btn.textContent="Notificaciones bloqueadas";btn.disabled=true;btn.style.background="#94A3B8";}
      function suscribir(){
        db.collection("empresas").doc(EMPRESA).collection("config_web").doc("push_config").get().then(function(doc){
          var vapidKey=doc.exists&&doc.data()?doc.data().vapid_key:null;
          if(!vapidKey||!firebase.messaging){return;}
          navigator.serviceWorker.ready.then(function(sw){
            firebase.messaging().getToken({vapidKey:vapidKey,serviceWorkerRegistration:sw}).then(function(token){
              if(!token)return;
              db.collection("empresas").doc(EMPRESA).collection("suscriptores_web").doc(token).set({token:token,fecha:firebase.firestore.FieldValue.serverTimestamp(),url:window.location.href,activo:true},{merge:true});
            }).catch(function(){});
          }).catch(function(){});
        }).catch(function(){});
      }
      if(Notification.permission==="granted"){marcarActivo();suscribir();}
      else if(Notification.permission==="denied"){marcarBloqueado();}
      else{btn.addEventListener("click",function(){Notification.requestPermission().then(function(p){if(p==="granted"){marcarActivo();suscribir();}else marcarBloqueado();});});}
      el.innerHTML="";el.appendChild(btn);
    });
  }

  /* ══ Módulo: data-fluix-seleccion-nazari ═══════════════════════════ */
  function modSeleccionNazari(){
    document.querySelectorAll("[data-fluix-seleccion-nazari]").forEach(function(el){
      var limite=parseInt(fcfg(el,"limite","50"));
      var soloLibroMes=el.getAttribute("data-fluix-libro-del-mes")==="true";
      var tpl=el.querySelector("template[data-fluix-item]");
      db.collection("empresas").doc(EMPRESA).collection("seleccion_nazari")
        .where("activo","==",true)
        .orderBy("orden")
        .onSnapshot(function(snap){
          var items=[];
          snap.forEach(function(doc){
            var d=doc.data();d.id=doc.id;
            if(soloLibroMes&&!d.es_libro_del_mes)return;
            items.push(d);
          });
          items=items.slice(0,limite);
          if(!items.length){el.innerHTML="";return;}
          if(tpl){
            renderTpl(el,tpl,items.map(function(it){
              return Object.assign({},it,{imagen_url:it.imagen||it.imagen_url});
            }));
            return;
          }
          el.innerHTML=items.map(function(it){
            var esLibroMes=it.es_libro_del_mes;
            return'<div class="fluix-naz-item" data-fluix-id="'+it.id+'">'
              +(it.imagen?'<div class="fluix-naz-cover" style="position:relative">'
                +(esLibroMes?'<span class="fluix-naz-badge">Libro del mes</span>':"")
                +'<img class="fluix-naz-img" src="'+it.imagen+'" alt="'+it.titulo+'" loading="lazy">'
                +'</div>':"")
              +'<div class="fluix-naz-body">'
              +'<h3 class="fluix-naz-titulo">'+it.titulo+'</h3>'
              +(it.autor?'<span class="fluix-naz-autor">'+it.autor+'</span>':"")
              +(it.nota_editorial?'<p class="fluix-naz-nota">'+it.nota_editorial+'</p>':"")
              +'</div></div>';
          }).join("");
        });
    });
  }

  /* ══ Módulo: data-fluix-carta ══════════════════════════════════════ */
  function modCarta(){
    document.querySelectorAll("[data-fluix-carta]").forEach(function(el){
      var limite=parseInt(fcfg(el,"limite","200")),cat=fcfg(el,"categoria",""),tpl=el.querySelector("template[data-fluix-item]");
      db.collection("empresas").doc(EMPRESA).collection("carta_web")
        .orderBy("categoria").orderBy("orden")
        .onSnapshot(function(snap){
          var items=[];
          snap.forEach(function(doc){
            var d=doc.data();d.id=doc.id;
            if(d.disponible===false)return;
            if(cat&&d.categoria!==cat)return;
            items.push(d);
          });
          items=items.slice(0,limite);
          if(!items.length){el.innerHTML='<p class="fluix-vacio">Carta no disponible.</p>';return;}
          if(tpl){renderTpl(el,tpl,items);return;}
          var cats={};
          items.forEach(function(it){var c=it.categoria||"General";if(!cats[c])cats[c]=[];cats[c].push(it);});
          el.innerHTML=Object.keys(cats).sort().map(function(c){
            return'<div class="fluix-carta-cat">'
              +'<h3 class="fluix-carta-cat-nombre">'+c+'</h3>'
              +cats[c].map(function(it){
                return'<div class="fluix-carta-item" data-fluix-id="'+it.id+'">'
                  +(it.imagen_url?'<img class="fluix-carta-img" src="'+it.imagen_url+'" alt="'+it.nombre+'" loading="lazy">':"")
                  +'<div class="fluix-carta-body">'
                  +'<span class="fluix-carta-nombre">'+it.nombre+'</span>'
                  +(it.descripcion?'<p class="fluix-carta-desc">'+it.descripcion+'</p>':"")
                  +'</div>'
                  +'<span class="fluix-carta-precio">'+(it.precio>0?(it.precio+'€'):"Consultar")+'</span>'
                  +'</div>';
              }).join("")
              +'</div>';
          }).join("");
        });
    });
  }

  /* ══ Módulo: data-fluix-menu-semanal ════════════════════════════════ */
  function modMenuSemanal(){
    document.querySelectorAll("[data-fluix-menu-semanal]").forEach(function(el){
      db.collection("empresas").doc(EMPRESA).collection("menu_semanal")
        .where("activo","==",true)
        .orderBy("orden")
        .onSnapshot(function(snap){
          if(snap.empty){el.innerHTML='<p class="fluix-vacio">Sin menú disponible esta semana.</p>';return;}
          el.innerHTML=snap.docs.map(function(doc){
            var d=doc.data();
            var prim=(d.primeros||[]).map(function(p){return'<li>'+p+'</li>';}).join("");
            var seg=(d.segundos||[]).map(function(p){return'<li>'+p+'</li>';}).join("");
            var post=(d.postres||[]).map(function(p){return'<li>'+p+'</li>';}).join("");
            return'<div class="fluix-menu-dia">'
              +'<div class="fluix-menu-dia-header">'
              +'<strong class="fluix-menu-dia-nombre">'+d.dia.charAt(0).toUpperCase()+d.dia.slice(1)+'</strong>'
              +(d.precio?'<span class="fluix-menu-precio">'+d.precio+'€</span>':"")
              +'</div>'
              +(prim?'<div class="fluix-menu-seccion"><strong>Primeros:</strong><ul>'+prim+'</ul></div>':"")
              +(seg?'<div class="fluix-menu-seccion"><strong>Segundos:</strong><ul>'+seg+'</ul></div>':"")
              +(post?'<div class="fluix-menu-seccion"><strong>Postre:</strong><ul>'+post+'</ul></div>':"")
              +(d.bebida?'<div class="fluix-menu-bebida"><strong>Bebida:</strong> '+d.bebida+'</div>':"")
              +(d.nota?'<p class="fluix-menu-nota">'+d.nota+'</p>':"")
              +'</div>';
          }).join("");
        });
    });
  }

  /* ══ Módulo: data-fluix-autores ════════════════════════════════════ */
  function modAutores(){
    document.querySelectorAll("[data-fluix-autores]").forEach(function(el){
      var limite=parseInt(fcfg(el,"limite","200")),rolFiltro=fcfg(el,"rol",""),tpl=el.querySelector("template[data-fluix-item]");
      function esc2(s){return String(s||"").replace(/&/g,"&amp;").replace(/</g,"&lt;").replace(/>/g,"&gt;").replace(/"/g,"&quot;");}
      function rolLabel(r){r=(r||"").toLowerCase();if(r.startsWith("ilustrador"))return"Ilustrador/a";if(r==="editor"||r==="editora")return"Editor/a";if(r==="autora")return"Autora";return"Autor/a";}
      db.collection("empresas").doc(EMPRESA).collection("autores")
        .orderBy("nombre").limit(limite)
        .onSnapshot(function(snap){
          var items=[];
          snap.forEach(function(doc){
            var d=doc.data();d.id=doc.id;
            if(d.activo===false)return;
            if(rolFiltro){var rk=(d.rol||"autor").toLowerCase();if(rk!==rolFiltro&&!(rolFiltro==="autor"&&rk==="autora"))return;}
            if(d.foto_url&&d.foto_url.indexOf("https://")===0)d.foto=d.foto_url;
            else if(!d.foto&&d.foto_url)d.foto=d.foto_url;
            items.push(d);
          });
          if(!items.length){el.innerHTML="";return;}
          if(tpl){renderTpl(el,tpl,items);return;}
          var html="";
          items.forEach(function(a){
            var foto=a.foto||"";
            var desc=((a.descripcion||a.bio||"")).substring(0,120);if(desc.length===120)desc+="…";
            html+='<div class="fluix-autor-card" data-fluix-id="'+esc2(a.id)+'">'
              +(foto?'<img class="fluix-autor-img" src="'+esc2(foto)+'" alt="'+esc2(a.nombre)+'" loading="lazy" style="width:100%;aspect-ratio:2/3;object-fit:cover;border-radius:4px">':"")
              +'<div style="padding:.6rem 0">'
              +(a.genero?'<span style="font-size:10px;letter-spacing:.25em;text-transform:uppercase;opacity:.6">'+esc2(a.genero)+'</span><br>':"")
              +'<strong style="font-size:.95rem">'+esc2(a.nombre)+'</strong>'
              +(a.lugar?'<br><small style="opacity:.6">'+esc2(a.lugar)+'</small>':"")
              +(desc?'<p style="font-size:.82rem;margin:.35rem 0 0;opacity:.75;line-height:1.45">'+esc2(desc)+'</p>':"")
              +'</div></div>';
          });
          el.innerHTML='<div style="display:grid;grid-template-columns:repeat(auto-fill,minmax(160px,1fr));gap:1.5rem">'+html+'</div>';
        });
    });
  }

  /* ══ Módulo: data-fluix-galeria ════════════════════════════════════ */
  function modGaleria(){
    document.querySelectorAll("[data-fluix-galeria]").forEach(function(el){
      var limite=parseInt(el.getAttribute("data-fluix-limite")||"200");
      var cols=el.getAttribute("data-fluix-cols")||"auto";
      var minW=el.getAttribute("data-fluix-min-width")||"200px";
      var ratio=el.getAttribute("data-fluix-ratio")||"1 / 1";
      el.style.cssText=(el.style.cssText||"")+"display:grid;grid-template-columns:repeat("+cols+",minmax("+minW+",1fr));gap:12px;";
      db.collection("empresas").doc(EMPRESA).collection("galeria_web")
        .orderBy("subida","desc").limit(limite)
        .onSnapshot(function(snap){
          var cur={};
          el.querySelectorAll("[data-fluix-galeria-id]").forEach(function(e){cur[e.getAttribute("data-fluix-galeria-id")]=e;});
          var del=Object.assign({},cur);
          snap.forEach(function(doc){
            var d=doc.data();
            if(!d.url)return;
            var id=doc.id,img=cur[id];
            if(!img){
              img=document.createElement("img");
              img.setAttribute("data-fluix-galeria-id",id);
              img.loading="lazy";
              img.style.cssText="width:100%;aspect-ratio:"+ratio+";object-fit:cover;border-radius:8px;transition:opacity .3s";
              el.appendChild(img);
            }
            delete del[id];
            img.src=d.url;
            img.alt=d.nombre||"";
          });
          Object.values(del).forEach(function(e){e.remove();});
        });
    });
  }

  /* ══ Popup dinámico (lee web_avanzada en Firestore) ════════════════ */
  function modPopup(){
    db.collection("empresas").doc(EMPRESA).collection("configuracion").doc("web_avanzada")
      .get().then(function(doc){
        if(!doc.exists)return;
        var cfg=doc.data();
        if(!cfg.popup_activo)return;
        var sk="fluix_popup_"+EMPRESA;
        var frec=parseInt(cfg.popup_frecuencia_dias||"0");
        if(frec===0){if(sessionStorage.getItem(sk))return;}
        else{var ls=localStorage.getItem(sk);if(ls&&(Date.now()-parseInt(ls))/86400000<frec)return;}
        var retraso=(parseInt(cfg.popup_retraso_seg||"5"))*1000;
        var disp=cfg.popup_dispositivo||"todos";
        var mob=window.innerWidth<768;
        if(disp==="mobile"&&!mob)return;
        if(disp==="desktop"&&mob)return;
        function marcarVisto(){frec===0?sessionStorage.setItem(sk,"1"):localStorage.setItem(sk,Date.now().toString());}
        function renderPopup(titulo,contenidoHtml,btnTxt,btnUrl){
          if(document.querySelector("[data-fluix-popup]"))return;
          var ov=document.createElement("div");
          ov.setAttribute("data-fluix-popup","1");
          ov.style.cssText="position:fixed;top:0;left:0;width:100%;height:100%;background:rgba(0,0,0,.55);z-index:99999;display:flex;align-items:center;justify-content:center;padding:16px;box-sizing:border-box";
          var box=document.createElement("div");
          box.style.cssText="background:#fff;border-radius:16px;padding:28px;max-width:480px;width:100%;text-align:center;box-shadow:0 8px 32px rgba(0,0,0,.2);position:relative;max-height:80vh;overflow-y:auto";
          var btn=btnTxt?'<a href="'+(btnUrl||"#")+'" style="display:inline-block;margin-top:16px;background:#E11D48;color:#fff;padding:10px 24px;border-radius:8px;text-decoration:none;font-weight:bold">'+btnTxt+'</a>':"";
          box.innerHTML='<button onclick="this.closest(\'[data-fluix-popup]\').remove()" style="position:absolute;top:10px;right:12px;background:none;border:none;font-size:22px;cursor:pointer;color:#666">&times;</button>'
            +(titulo?'<h3 style="margin:0 0 12px;font-size:1.15rem;color:#1a1a1a">'+titulo+'</h3>':"")
            +contenidoHtml+btn;
          box.querySelector("button").addEventListener("click",marcarVisto);
          ov.appendChild(box);
          document.body.appendChild(ov);
          marcarVisto();
        }
        setTimeout(function(){
          if(cfg.popup_tipo==="menu_semanal"){
            db.collection("empresas").doc(EMPRESA).collection("menu_semanal")
              .where("activo","==",true).orderBy("orden")
              .get().then(function(snap){
                if(snap.empty)return;
                var html=snap.docs.map(function(d){
                  var r=d.data();
                  var p=(r.primeros||[]).map(function(x){return"<li>"+x+"</li>";}).join("");
                  var s=(r.segundos||[]).map(function(x){return"<li>"+x+"</li>";}).join("");
                  var po=(r.postres||[]).map(function(x){return"<li>"+x+"</li>";}).join("");
                  return'<div style="text-align:left;border-bottom:1px solid #f0f0f0;padding:8px 0">'
                    +'<strong style="font-size:.9rem;color:#374151">'+r.dia.charAt(0).toUpperCase()+r.dia.slice(1)+'</strong>'
                    +(r.precio?' <span style="font-size:.8rem;color:#059669;font-weight:600">'+r.precio+"€</span>":"")
                    +(p?'<div style="font-size:.8rem;color:#6b7280;margin-top:4px"><b>Primeros:</b><ul style="margin:2px 0 2px 14px;padding:0">'+p+'</ul></div>':"")
                    +(s?'<div style="font-size:.8rem;color:#6b7280"><b>Segundos:</b><ul style="margin:2px 0 2px 14px;padding:0">'+s+'</ul></div>':"")
                    +(po?'<div style="font-size:.8rem;color:#6b7280"><b>Postre:</b><ul style="margin:2px 0 2px 14px;padding:0">'+po+'</ul></div>':"")
                    +'</div>';
                }).join("");
                renderPopup("🍽️ Menú de la semana",html,cfg.popup_boton_texto,cfg.popup_boton_url);
              }).catch(function(){});
          } else if(cfg.popup_titulo){
            renderPopup(cfg.popup_titulo,cfg.popup_texto?'<p style="color:#555;line-height:1.5;margin:0">'+cfg.popup_texto+'</p>':"",cfg.popup_boton_texto,cfg.popup_boton_url);
          }
        },retraso);
      }).catch(function(){});
  }

  /* ══ Bootstrap: detectar módulos y arrancar ═════════════════════════ */
  auth.signInAnonymously().then(function(){
    modPopup();
    var mods=[];
    function detect(sel,fn,id){if(document.querySelector(sel)){fn();mods.push(id);}}
    detect("[data-fluix-agenda]",               modAgenda,            "agenda");
    detect("[data-fluix-agenda-detalle]",       modAgendaDetalle,     "agenda-detalle");
    detect("[data-fluix-catalogo]",             modCatalogo,          "catalogo");
    detect("[data-fluix-catalogo-detalle]",     modCatalogoDetalle,   "catalogo-detalle");
    detect("[data-fluix-blog]",                 modBlog,              "blog");
    detect("[data-fluix-blog-post]",            modBlogPost,          "blog-post");
    detect("[data-fluix-blog-categorias],[data-fluix-blog-categoria-titulo]", modBlogCategorias, "blog-categorias");
    detect("[data-fluix-contacto]",             modContacto,          "contacto");
    detect("[data-fluix-resenas]",              modResenas,           "resenas");
    detect("[data-fluix-seccion]",              modSecciones,         "secciones");
    detect("[data-fluix-push]",                 modPush,              "push");
    detect("[data-fluix-seleccion-nazari]",     modSeleccionNazari,   "seleccion-nazari");
    detect("[data-fluix-autores]",              modAutores,           "autores");
    detect("[data-fluix-carta]",                modCarta,             "carta");
    detect("[data-fluix-menu-semanal]",         modMenuSemanal,       "menu-semanal");
    detect("[data-fluix-galeria]",              modGaleria,           "galeria");
    // Reportar módulos detectados en Firestore
    if(mods.length){
      db.collection("empresas").doc(EMPRESA).collection("config_web").doc("sdk_status").set({
        modulos:mods,url:window.location.href,ts:firebase.firestore.FieldValue.serverTimestamp()
      },{merge:true}).catch(function(){});
    }
    console.log("%cFluix Web SDK%c activo · "+mods.length+" módulo(s): ["+mods.join(", ")+"]","color:#1976D2;font-weight:bold","color:inherit");
  }).catch(function(e){console.error("Fluix SDK: "+e.message);});

})();
''';


  // ═══════════════════════════════════════════════════════════════════════════
  // SDK_STATUS — módulos detectados en la web
  // ═══════════════════════════════════════════════════════════════════════════

  Stream<Map<String, dynamic>> obtenerSdkStatus(String empresaId) {
    return _firestore
        .collection('empresas').doc(empresaId)
        .collection('config_web').doc('sdk_status')
        .snapshots()
        .map((doc) => doc.exists ? doc.data()! : <String, dynamic>{});
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // BLOG / NOTICIAS
  // ═══════════════════════════════════════════════════════════════════════════

  /// Devuelve los dos bloques HTML que el admin pega UNA VEZ en su web.
  /// El script (generarScriptHostinger) los detecta y rellena desde Firestore.
  Map<String, String> generarPlantillaBlog() {
    const listado = '''<!-- ── BLOQUE 1: Lista de artículos del blog ──────────── -->
<!-- Pega donde quieras mostrar las tarjetas de posts.      -->
<!-- Diseña .blog-card con tu propio CSS.                   -->
<!-- Opcional: añade marked.js en el <head> para Markdown   -->
<!--   <script src="https://cdn.jsdelivr.net/npm/marked/marked.min.js"></script> -->
<div data-fluix-blog>
  <template data-fluix-blog-card>
    <article class="blog-card">
      <a data-fluix-campo="link">
        <img data-fluix-campo="imagen_url" alt="">
        <div class="blog-card-body">
          <span data-fluix-campo="categoria" class="badge"></span>
          <h3 data-fluix-campo="titulo"></h3>
          <p data-fluix-campo="resumen"></p>
          <div class="blog-card-meta">
            <span data-fluix-campo="autor"></span>
            <span data-fluix-campo="fecha"></span>
          </div>
        </div>
      </a>
    </article>
  </template>
</div>''';

    const articulo = '''<!-- ── BLOQUE 2: Artículo completo ───────────────────── -->
<!-- Pega en la misma página o en una página de detalle.    -->
<!-- Se muestra cuando la URL contiene ?post=slug-del-post  -->
<div data-fluix-blog-post style="display:none">
  <img data-fluix-campo="imagen_url" class="post-hero" alt="">
  <span data-fluix-campo="categoria" class="badge"></span>
  <h1 data-fluix-campo="titulo"></h1>
  <div class="post-meta">
    <span data-fluix-campo="autor"></span>
    <span data-fluix-campo="fecha"></span>
  </div>
  <div data-fluix-campo="contenido" class="post-content"></div>
  <div data-fluix-campo="etiquetas" class="post-tags"></div>
</div>''';

    return {'listado': listado, 'articulo': articulo};
  }

  CollectionReference<Map<String, dynamic>> _blogCol(String empresaId) =>
      _firestore.collection('empresas').doc(empresaId).collection('blog');

  CollectionReference<Map<String, dynamic>> _categoriasCol(String empresaId) =>
      _firestore.collection('empresas').doc(empresaId).collection('blog_categorias');

  /// Stream de entradas NO eliminadas.
  /// Sin orderBy en Firestore para incluir documentos importados de WP que
  /// no tienen campo fecha_publicacion (Firestore excluye esos docs con orderBy).
  /// Ordenamos y filtramos client-side, igual que hace el blog.html de la web.
  Stream<List<EntradaBlog>> obtenerBlog(String empresaId, {int limite = 2000}) {
    return _blogCol(empresaId)
        .limit(limite)
        .snapshots()
        .map((s) {
          final lista = s.docs
              .where((d) {
                final data = d.data();
                if (data['eliminado'] == true) return false;
                if ((data['estado'] as String? ?? '') == 'eliminado') return false;
                return true;
              })
              .map((d) => EntradaBlog.fromMap({...d.data(), 'id': d.id}))
              .toList();
          lista.sort((a, b) => b.fechaPublicacion.compareTo(a.fechaPublicacion));
          return lista;
        });
  }

  /// Stream filtrado por tipo — 300 más recientes, sort client-side
  Stream<List<EntradaBlog>> obtenerBlogPorTipo(String empresaId, String tipo, {int limite = 300}) {
    return _blogCol(empresaId)
        .where('tipo', isEqualTo: tipo)
        .limit(limite)
        .snapshots()
        .map((s) {
          final lista = s.docs
              .map((d) => EntradaBlog.fromMap({...d.data(), 'id': d.id}))
              .where((e) => !e.eliminado)
              .toList();
          lista.sort((a, b) => b.fechaPublicacion.compareTo(a.fechaPublicacion));
          return lista;
        });
  }

  /// Borradores y programados (no salen en la web). La lista paginada solo
  /// trae publicados, así que estos se muestran aparte y en tiempo real.
  Stream<List<EntradaBlog>> obtenerBlogNoPublicados(String empresaId) {
    return _blogCol(empresaId)
        .where('publicada', isEqualTo: false)
        .limit(300)
        .snapshots()
        .map((s) => s.docs
            .map((d) => EntradaBlog.fromMap({...d.data(), 'id': d.id}))
            .where((e) => !e.eliminado)
            .toList());
  }

  /// Paginación server-side: devuelve una página de entradas.
  /// [cursor] = último DocumentSnapshot de la página anterior (null = primera página).
  Future<({List<EntradaBlog> items, DocumentSnapshot<Map<String,dynamic>>? nextCursor})>
  fetchBlogPaginado(
    String empresaId, {
    required int limit,
    DocumentSnapshot<Map<String,dynamic>>? cursor,
    String? tipo,
  }) async {
    // Ordenar por ID de documento (cronológico, siempre presente en todos los docs)
    var q = _blogCol(empresaId)
        .where('publicada', isEqualTo: true)
        .orderBy(FieldPath.documentId, descending: true)
        .limit(limit);
    if (tipo != null && tipo.isNotEmpty) {
      q = _blogCol(empresaId)
          .where('tipo', isEqualTo: tipo)
          .where('publicada', isEqualTo: true)
          .orderBy(FieldPath.documentId, descending: true)
          .limit(limit);
    }
    if (cursor != null) q = q.startAfterDocument(cursor);
    final snap = await q.get();
    final items = snap.docs
        .map((d) => EntradaBlog.fromMap({...d.data(), 'id': d.id}))
        .where((e) => !e.eliminado)
        .toList();
    final nextCursor = snap.docs.isNotEmpty
        ? snap.docs.last as DocumentSnapshot<Map<String,dynamic>>
        : null;
    return (items: items, nextCursor: nextCursor);
  }

/// Stream filtrado por seccion_id (secciones dinámicas data-fluix)
  Stream<List<EntradaBlog>> obtenerBlogSeccion(String empresaId, String seccionId) {
    return _blogCol(empresaId)
        .where('seccion_id', isEqualTo: seccionId)
        .where('eliminado', isEqualTo: false)
        .orderBy('fecha_publicacion', descending: true)
        .limit(100)
        .snapshots()
        .map((s) => s.docs
            .map((d) => EntradaBlog.fromMap({...d.data(), 'id': d.id}))
            .toList());
  }

  Future<EntradaBlog?> obtenerEntradaBlogPorId(String empresaId, String id) async {
    if (id.isEmpty) return null;
    final doc = await _blogCol(empresaId).doc(id).get();
    if (!doc.exists) return null;
    return EntradaBlog.fromMap({...doc.data()!, 'id': doc.id});
  }

  /// Crea o actualiza una entrada. [fijarFecha]: la fecha de publicación de
  /// [entrada] sustituye a la guardada (al programar, al publicar por primera
  /// vez o si el usuario la cambia). Si no, al editar se conserva la original
  /// para no alterar el orden del blog.
  Future<String> guardarEntradaBlog(String empresaId, EntradaBlog entrada,
      {String? htmlContent, bool fijarFecha = false}) async {
    final data = entrada.toMap();
    data.remove('id');
    data['contenido_html'] = htmlContent ?? _htmlDeContenido(entrada.contenido);
    if (entrada.id.isEmpty) {
      data['fecha_creacion'] = FieldValue.serverTimestamp();
    } else {
      // Las visitas y el «destacado» se cambian desde otros sitios mientras
      // el editor está abierto: no se pisan con la copia del editor.
      data.remove('visitas');
      data.remove('destacado');
      final existing = await _guardarVersionAnterior(empresaId, entrada.id);
      final previa = existing?['fecha_publicacion'];
      if (!fijarFecha && previa != null) {
        // Fechas antiguas guardadas como texto: se pasan a Timestamp para que
        // la web y el programador de publicaciones las ordenen y comparen bien.
        final fecha = previa is Timestamp
            ? previa
            : previa is String && DateTime.tryParse(previa) != null
                ? Timestamp.fromDate(DateTime.parse(previa))
                : null;
        if (fecha != null) data['fecha_publicacion'] = fecha;
      }
    }
    data['fecha_actualizacion'] = FieldValue.serverTimestamp();
    final ref = _blogCol(empresaId).doc(entrada.id.isEmpty ? null : entrada.id);
    await ref.set(data, SetOptions(merge: true));
    unawaited(_bumpWebVersion(empresaId, 'blog'));
    return ref.id;
  }

  /// HTML para la web cuando quien guarda no lo trae hecho: el contenido en
  /// HTML se usa tal cual y el Markdown se convierte (la web no siempre carga
  /// marked.js). El Delta de Quill necesita el HTML del editor.
  static String _htmlDeContenido(String contenido) {
    final c = contenido.trim();
    if (c.isEmpty || c.startsWith('[')) return '';
    if (c.startsWith('<')) return c;
    return md.markdownToHtml(c, extensionSet: md.ExtensionSet.gitHubWeb);
  }

  /// Actualiza campos adicionales de una entrada de blog (ej: contenido_html pre-renderizado).
  Future<void> actualizarCamposExtra(
      String empresaId, String entradaId, Map<String, dynamic> campos) async {
    if (entradaId.isEmpty) return;
    await _blogCol(empresaId).doc(entradaId).update({
      ...campos,
      'fecha_actualizacion': FieldValue.serverTimestamp(),
    });
  }

  /// Guarda una snapshot de la versión actual antes de sobrescribir.
  Future<Map<String, dynamic>?> _guardarVersionAnterior(String empresaId, String entradaId) async {
    try {
      final doc = await _blogCol(empresaId).doc(entradaId).get();
      if (!doc.exists) return null;
      final existingData = doc.data()!;
      final versionesCol = _blogCol(empresaId).doc(entradaId).collection('versiones');
      await versionesCol.add({
        ...existingData,
        'guardada_en': FieldValue.serverTimestamp(),
      });
      final allVers = await versionesCol.orderBy('guardada_en', descending: true).get();
      if (allVers.docs.length > 10) {
        for (final d in allVers.docs.skip(10)) await d.reference.delete();
      }
      return existingData;
    } catch (_) {
      return null;
    }
  }

  /// Obtiene el historial de versiones de una entrada.
  Future<List<Map<String, dynamic>>> obtenerVersiones(String empresaId, String entradaId) async {
    final snap = await _blogCol(empresaId)
        .doc(entradaId)
        .collection('versiones')
        .orderBy('guardada_en', descending: true)
        .limit(10)
        .get();
    return snap.docs.map((d) => {...d.data(), 'version_id': d.id}).toList();
  }

  /// Restaura una versión anterior como contenido actual.
  Future<void> restaurarVersion(String empresaId, String entradaId, Map<String, dynamic> versionData) async {
    final data = Map<String, dynamic>.from(versionData)
      ..remove('version_id')
      ..remove('guardada_en');
    data['fecha_actualizacion'] = FieldValue.serverTimestamp();
    await _blogCol(empresaId).doc(entradaId).set(data, SetOptions(merge: true));
  }

  Future<void> crearEntradaBlogEjemplo(String empresaId) async {
    final entrada = EntradaBlog(
      id: '',
      titulo: '¡Bienvenidos a nuestro blog!',
      slug: 'bienvenidos-a-nuestro-blog',
      resumen: 'Este es nuestro primer artículo. Aquí compartiremos novedades, consejos y todo lo relacionado con nuestro negocio.',
      contenido: '# ¡Bienvenidos a nuestro blog!\n\n'
          'Estamos muy emocionados de lanzar este espacio donde compartiremos todo lo relacionado con nuestro negocio.\n\n'
          '## ¿Qué encontrarás aquí?\n\n'
          '- **Novedades**: Las últimas noticias sobre nuestros productos y servicios.\n'
          '- **Consejos**: Tips y trucos para sacar el máximo partido a lo que ofrecemos.\n'
          '- **Historias**: Casos de éxito y testimonios de nuestros clientes.\n\n'
          '## Sobre nosotros\n\n'
          'Llevamos años trabajando con pasión para ofrecer el mejor servicio posible. '
          'Este blog es una extensión de ese compromiso: queremos estar más cerca de ti '
          'y compartir lo que nos mueve cada día.\n\n'
          '---\n\n'
          '*¡No olvides suscribirte para no perderte ninguna actualización!*',
      estado: EstadoBlog.publicado,
      fechaPublicacion: DateTime.now(),
      autor: 'Equipo',
      etiquetas: ['bienvenida', 'novedades'],
      destacado: true,
      seoMetaTitle: 'Bienvenidos a nuestro blog — Noticias y consejos',
      seoMetaDescription: 'Descubre las últimas novedades, consejos y noticias de nuestro negocio en nuestro blog oficial.',
      seoKeywords: ['blog', 'novedades', 'noticias'],
    );
    await guardarEntradaBlog(empresaId, entrada);
  }

  /// Soft-delete: marca eliminado=true y publicada=false para que desaparezca de la web
  Future<void> eliminarEntradaBlog(String empresaId, String entradaId) async {
    await _blogCol(empresaId).doc(entradaId).update({
      'eliminado': true,
      'publicada': false,
      'estado': 'eliminado',
      'fecha_eliminacion': FieldValue.serverTimestamp(),
    });
    unawaited(_bumpWebVersion(empresaId, 'blog'));
  }

  /// Stream de entradas en papelera (eliminado=true) ordenadas por fecha de eliminación
  Stream<List<EntradaBlog>> obtenerPapeleraBlog(String empresaId, {String? tipo}) {
    Query<Map<String, dynamic>> q = _blogCol(empresaId).where('eliminado', isEqualTo: true);
    if (tipo != null) q = q.where('tipo', isEqualTo: tipo);
    return q.snapshots().map((snap) {
      final list = snap.docs.map((d) => EntradaBlog.fromMap({'id': d.id, ...d.data()})).toList();
      list.sort((a, b) => (b.fechaEliminacion ?? b.fechaPublicacion)
          .compareTo(a.fechaEliminacion ?? a.fechaPublicacion));
      return list;
    }).handleError((_) => <EntradaBlog>[]);
  }

  /// Restaura una entrada de la papelera (la vuelve a borrador)
  Future<void> restaurarEntradaBlog(String empresaId, String entradaId) async {
    await _blogCol(empresaId).doc(entradaId).update({
      'eliminado': false,
      'estado': 'borrador',
      'fecha_eliminacion': FieldValue.delete(),
    });
    unawaited(_bumpWebVersion(empresaId, 'blog'));
  }

  /// Elimina permanentemente una entrada de la papelera
  Future<void> eliminarPermanenteEntradaBlog(String empresaId, String entradaId) async {
    await _blogCol(empresaId).doc(entradaId).delete();
    unawaited(_bumpWebVersion(empresaId, 'blog'));
  }

  Future<void> actualizarCampoEntradaBlog(
      String empresaId, String entradaId, Map<String, dynamic> campos) async {
    await _blogCol(empresaId).doc(entradaId).update(campos);
  }

  Future<void> togglePublicarBlog(
      String empresaId, String entradaId, bool publicar) async {
    final ref = _blogCol(empresaId).doc(entradaId);
    // Un borrador o programado que se publica ahora sale con la fecha de hoy.
    final yaPublicado = publicar &&
        ((await ref.get()).data()?['publicada'] as bool? ?? false);
    await ref.update({
      'estado': publicar ? 'publicado' : 'borrador',
      'publicada': publicar,
      if (publicar && !yaPublicado) 'fecha_publicacion': Timestamp.now(),
      'fecha_actualizacion': FieldValue.serverTimestamp(),
    });
    unawaited(_bumpWebVersion(empresaId, 'blog'));
  }

  Future<void> toggleDestacadoBlog(
      String empresaId, String entradaId, bool destacado) async {
    await _blogCol(empresaId).doc(entradaId).update({
      'destacado': destacado,
      'fecha_actualizacion': FieldValue.serverTimestamp(),
    });
  }

  /// Aplica una operación en lote a una lista de entradas
  Future<void> accionEnLote({
    required String empresaId,
    required List<String> ids,
    required String accion, // 'publicar' | 'borrador' | 'eliminar' | 'categoria:{id}'
  }) async {
    final batches = <WriteBatch>[];
    var batch = _firestore.batch();
    var ops = 0;
    for (final id in ids) {
      final ref = _blogCol(empresaId).doc(id);
      if (accion == 'publicar') {
        batch.update(ref, {
          'estado': 'publicado', 'publicada': true,
          'fecha_actualizacion': FieldValue.serverTimestamp(),
        });
      } else if (accion == 'borrador') {
        batch.update(ref, {
          'estado': 'borrador', 'publicada': false,
          'fecha_actualizacion': FieldValue.serverTimestamp(),
        });
      } else if (accion == 'eliminar') {
        batch.update(ref, {
          'eliminado': true,
          'fecha_eliminacion': FieldValue.serverTimestamp(),
        });
      } else if (accion.startsWith('categoria:')) {
        batch.update(ref, {
          'categoria_id': accion.substring(10),
          'fecha_actualizacion': FieldValue.serverTimestamp(),
        });
      }
      ops++;
      if (ops == 500) {
        batches.add(batch);
        batch = _firestore.batch();
        ops = 0;
      }
    }
    if (ops > 0) batches.add(batch);
    for (final b in batches) {
      await b.commit();
    }
  }

  /// Duplica una entrada: nuevo slug con sufijo -copia, estado borrador
  Future<void> duplicarEntradaBlog(String empresaId, EntradaBlog original) async {
    final baseSlug = original.slug.isEmpty
        ? _slugFromTitle(original.titulo)
        : original.slug;
    final newSlug = await _slugUnico(empresaId, baseSlug);
    final data = original.toMap();
    data.remove('id');
    data['titulo'] = '${original.titulo} (copia)';
    data['slug'] = newSlug;
    data['estado'] = 'borrador';
    data['publicada'] = false;
    data['eliminado'] = false;
    data['fecha_creacion'] = FieldValue.serverTimestamp();
    data['fecha_actualizacion'] = FieldValue.serverTimestamp();
    data['fecha_publicacion'] = Timestamp.fromDate(DateTime.now());
    data['visitas'] = 0;
    await _blogCol(empresaId).add(data);
  }

  Future<bool> slugDisponible(
      String empresaId, String slug, {String? excludeId}) async {
    final snap = await _blogCol(empresaId)
        .where('slug', isEqualTo: slug)
        .limit(5)
        .get();
    final docs = snap.docs.where((d) {
      if (d.id == excludeId) return false;
      return d.data()['eliminado'] != true;
    }).toList();
    return docs.isEmpty;
  }

  Future<String> _slugUnico(String empresaId, String base) async {
    if (await slugDisponible(empresaId, base)) return base;
    var i = 2;
    while (true) {
      final candidate = '$base-copia${i > 2 ? '-$i' : ''}';
      if (await slugDisponible(empresaId, candidate)) return candidate;
      i++;
    }
  }

  String slugFromTituloPublic(String titulo) => _slugFromTitle(titulo);

  String _slugFromTitle(String titulo) {
    return titulo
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
        .replaceAll(RegExp(r'[\s-]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
  }

  // ── Eventos ─────────────────────────────────────────────────────────────────

  CollectionReference<Map<String, dynamic>> _eventosCol(String empresaId) =>
      _firestore.collection('empresas').doc(empresaId).collection('eventos');

  Stream<List<EventoWeb>> obtenerEventos(String empresaId) {
    return _eventosCol(empresaId)
        .where('eliminado', isEqualTo: false)
        .orderBy('fecha')
        .limit(500)
        .snapshots()
        .map((s) => s.docs
            .map((d) => EventoWeb.fromMap({...d.data(), 'id': d.id}))
            .toList());
  }

  Future<void> guardarEvento(String empresaId, EventoWeb evento) async {
    final data = evento.toMap();
    data['fecha_actualizacion'] = FieldValue.serverTimestamp();
    if (evento.id.isEmpty) data['fecha_creacion'] = FieldValue.serverTimestamp();
    await _eventosCol(empresaId)
        .doc(evento.id.isEmpty ? null : evento.id)
        .set(data, SetOptions(merge: true));
    unawaited(_bumpWebVersion(empresaId, 'eventos'));
    unawaited(publicarCacheWeb(empresaId));
  }

  Future<void> duplicarEvento(String empresaId, EventoWeb evento) async {
    final data = evento.toMap()
      ..remove('id')
      ..['titulo'] = '${evento.titulo} (copia)'
      ..['activo'] = false
      ..['fecha_creacion'] = FieldValue.serverTimestamp()
      ..['fecha_actualizacion'] = FieldValue.serverTimestamp();
    await _eventosCol(empresaId).add(data);
  }

  Future<void> eliminarEvento(String empresaId, String eventoId) async {
    await _eventosCol(empresaId).doc(eventoId).update({
      'eliminado': true,
      'activo': false,
      'fecha_eliminacion': FieldValue.serverTimestamp(),
    });
    unawaited(_bumpWebVersion(empresaId, 'eventos'));
    unawaited(publicarCacheWeb(empresaId));
  }

  Stream<List<EventoWeb>> obtenerPapeleraEventos(String empresaId) {
    return _eventosCol(empresaId)
        .where('eliminado', isEqualTo: true)
        .snapshots()
        .map((snap) {
          final list = snap.docs
              .map((d) => EventoWeb.fromMap({...d.data(), 'id': d.id}))
              .toList();
          list.sort((a, b) => b.fecha.compareTo(a.fecha));
          return list;
        })
        .handleError((_) => <EventoWeb>[]);
  }

  Future<void> restaurarEvento(String empresaId, String eventoId) async {
    await _eventosCol(empresaId).doc(eventoId).update({
      'eliminado': false,
      'activo': false,
      'fecha_eliminacion': FieldValue.delete(),
    });
    unawaited(_bumpWebVersion(empresaId, 'eventos'));
    unawaited(publicarCacheWeb(empresaId));
  }

  Future<void> eliminarPermanenteEvento(String empresaId, String eventoId) async {
    await _eventosCol(empresaId).doc(eventoId).delete();
    unawaited(_bumpWebVersion(empresaId, 'eventos'));
    unawaited(publicarCacheWeb(empresaId));
  }

  Future<void> toggleActivoEvento(String empresaId, String eventoId, bool activo) async {
    await _eventosCol(empresaId).doc(eventoId).update({
      'activo': activo,
      'fecha_actualizacion': FieldValue.serverTimestamp(),
    });
    unawaited(_bumpWebVersion(empresaId, 'eventos'));
    unawaited(publicarCacheWeb(empresaId));
  }

  Future<void> crearEventosEjemplo(String empresaId) async {
    final ahora = DateTime.now();
    final eventos = [
      EventoWeb(
        id: '', titulo: 'Presentación: La Granada Invisible',
        descripcion: 'Carmen Ruiz Lozano presenta su nueva novela con lectura de fragmentos y firma de ejemplares.',
        fecha: ahora.add(const Duration(days: 14)),
        lugar: 'Librería Picasso, Granada',
        tipo: TipoEvento.presentacion,
        hora: '19:00 h',
        ciudad: 'Granada',
        activo: true,
      ),
      EventoWeb(
        id: '', titulo: 'Feria del Libro de Granada 2026',
        descripcion: 'Editorial Nazarí estará presente con caseta propia. Descuentos y firmas durante todos los días.',
        fecha: ahora.add(const Duration(days: 42)),
        lugar: 'Paseo del Salón',
        tipo: TipoEvento.feria,
        hora: '10:00 – 21:30 h',
        ciudad: 'Granada',
        activo: true,
      ),
      EventoWeb(
        id: '', titulo: 'Taller de Escritura Creativa',
        descripcion: 'Taller intensivo de dos jornadas sobre narrativa andaluza contemporánea. Plazas limitadas.',
        fecha: ahora.add(const Duration(days: 21)),
        lugar: 'Casa de los Tiros, Granada',
        tipo: TipoEvento.taller,
        hora: '10:00 – 14:00 h',
        ciudad: 'Granada',
        activo: true,
      ),
    ];
    for (final ev in eventos) {
      await guardarEvento(empresaId, ev);
    }
  }

  // ── Importación masiva — datos web Editorial Nazarí ─────────────────────────

  /// Retorna true si ya hay datos importados de la web.
  Future<bool> hayDatosImportadosNazari(String empresaId) async {
    final snap = await _eventosCol(empresaId)
        .where('_importado', isEqualTo: true)
        .limit(1)
        .get();
    return snap.docs.isNotEmpty;
  }

  Future<void> importarEventosNazariDesdeWeb(String empresaId) async {
    final eventos = _eventosNazariData();
    final col = _eventosCol(empresaId);
    var batch = _firestore.batch();
    var cnt = 0;
    for (final ev in eventos) {
      final doc = col.doc(ev['id'] as String);
      batch.set(doc, {
        'titulo':      ev['titulo'],
        'subtitulo':   ev['subtitulo'] ?? '',
        'descripcion': ev['descripcion'] ?? '',
        'fecha':       Timestamp.fromDate(DateTime.parse('${ev['fecha']}T12:00:00')),
        'lugar':       ev['lugar'] ?? '',
        'ciudad':      ev['ciudad'] ?? '',
        'hora':        ev['hora'] ?? '',
        'tipo':        ev['tipo'],
        'activo':      true,
        'eliminado':   false,
        '_importado':  true,
        '_fuente':     'web-nazari',
        if ((ev['autor_nombre'] as String?)?.isNotEmpty == true)
          'autor_nombre': ev['autor_nombre'],
        'fecha_creacion': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      cnt++;
      if (cnt == 400) {
        await batch.commit();
        batch = _firestore.batch();
        cnt = 0;
      }
    }
    if (cnt > 0) await batch.commit();
  }

  Future<void> importarBlogNazariDesdeWeb(String empresaId) async {
    final entradas = _blogNazariData();
    final col = _blogCol(empresaId);
    var batch = _firestore.batch();
    var cnt = 0;
    for (final p in entradas) {
      final doc = col.doc(p['id'] as String);
      batch.set(doc, {
        'titulo':            p['titulo'],
        'slug':              p['slug'],
        'resumen':           p['resumen'] ?? '',
        'contenido':         '',
        'autor':             p['autor'] ?? '',
        'categoria_id':      p['tipo'] == 'entrevista' ? 'Entrevistas' : 'Noticias',
        'tipo':              p['tipo'],
        'estado':            'publicado',
        'publicada':         true,
        'fecha_publicacion': Timestamp.fromDate(DateTime.parse('${p['fecha']}T12:00:00')),
        'etiquetas':         <String>[],
        'imagenes':          <String>[],
        'destacado':         false,
        'visitas':           0,
        'eliminado':         false,
        'seo':               {'meta_title': '', 'meta_description': '', 'keywords': <String>[]},
        if ((p['imagen_url'] as String?)?.isNotEmpty == true) 'imagen_url': p['imagen_url'],
        if ((p['url_externa'] as String?)?.isNotEmpty == true) 'url_externa': p['url_externa'],
        '_importado':  true,
        '_fuente':     'web-nazari',
        'fecha_creacion': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      cnt++;
      if (cnt == 400) {
        await batch.commit();
        batch = _firestore.batch();
        cnt = 0;
      }
    }
    if (cnt > 0) await batch.commit();

    // FIFO: mantener máximo 150 entradas por tipo (noticia / entrevista)
    await _recortarBlogPorTipo(col, 'noticia', 150);
    await _recortarBlogPorTipo(col, 'entrevista', 150);
  }

  Future<void> _recortarBlogPorTipo(
      CollectionReference<Map<String, dynamic>> col,
      String tipo,
      int maximo) async {
    final snap = await col
        .orderBy('fecha_publicacion', descending: true)
        .get();
    final deTipo = snap.docs
        .where((d) => d.data()['tipo'] == tipo && d.data()['eliminado'] != true)
        .toList();
    if (deTipo.length <= maximo) return;
    final sobran = deTipo.sublist(maximo); // los más antiguos
    var delBatch = _firestore.batch();
    var delCnt = 0;
    for (final d in sobran) {
      delBatch.delete(d.reference);
      delCnt++;
      if (delCnt == 400) {
        await delBatch.commit();
        delBatch = _firestore.batch();
        delCnt = 0;
      }
    }
    if (delCnt > 0) await delBatch.commit();
  }

  // ── Datos estáticos de la web Nazarí ─────────────────────────────────────────

  static List<Map<String, dynamic>> _eventosNazariData() => [
    {'id':'ev-001','tipo':'Presentación','titulo':"'El canto triste del cuervo' en la Feria del Libro de Jaén",'subtitulo':'José Prados Osuna firma ejemplares','fecha':'2026-05-16','hora':'18:30 – 20:25 h','lugar':'Feria del Libro de Jaén, c/ Roldán y Marín','ciudad':'Jaén','descripcion':'José Prados Osuna firma ejemplares de su última novela El canto triste del cuervo en la Feria del Libro de Jaén.'},
    {'id':'ev-002','tipo':'Presentación','titulo':"'Intramuros' en Sevilla",'subtitulo':'José Piñero Mira presenta su colección de relatos','fecha':'2026-05-16','hora':'20:30 – 22:00 h','lugar':'Sala Griot, c/ Factores 18','ciudad':'Sevilla','descripcion':'Presentación de Intramuros, colección de relatos de José Piñero Mira.'},
    {'id':'ev-003','tipo':'Presentación','titulo':"'Noviembre' en Salar",'subtitulo':'Juan de Dios Villanueva Roa presenta su poemario','fecha':'2026-05-22','hora':'19:30 – 21:00 h','lugar':'Salón de Plenos del Ayuntamiento de Salar','ciudad':'Salar (Granada)','descripcion':'Presentación de Noviembre, último poemario de Juan de Dios Villanueva Roa.'},
    {'id':'ev-004','tipo':'Presentación','titulo':"'Las doce cosechas' en Algeciras",'subtitulo':'Maite Cuesta presenta su nueva novela','fecha':'2026-05-22','hora':'20:00 – 21:30 h','lugar':'Casa Regional de Ceuta en Algeciras, c/ José Luis Cano 1','ciudad':'Algeciras (Cádiz)','descripcion':'Presentación de Las doce cosechas, nueva novela de Maite Cuesta.'},
    {'id':'ev-005','tipo':'Presentación','titulo':"'Caminando con tus ojos' en Atarfe",'subtitulo':'Irene Bosch Blanco presenta su primera novela','fecha':'2026-05-27','hora':'19:30 – 21:00 h','lugar':'Centro Cultural Medina Elvira, Avda. de la Diputación S/N','ciudad':'Atarfe (Granada)','descripcion':'Presentación de Caminando con tus ojos, ópera prima de Irene Bosch Blanco.'},
    {'id':'ev-006','tipo':'Presentación','titulo':"'La gestión del silencio' en Gijón",'subtitulo':'Manuel Bayona presenta sus artículos sobre gestión sanitaria','fecha':'2026-05-28','hora':'19:00 – 20:30 h','lugar':'Salón de actos de la Escuela de Comercio, c/ Francisco Tomás y Valiente 1','ciudad':'Gijón (Asturias)','descripcion':'Presentación de La gestión del silencio de Manuel Bayona.'},
    {'id':'ev-007','tipo':'Presentación','titulo':"'Creo que te quiero' en la Feria del Libro de Pegalajar",'subtitulo':'Dulce López Rodríguez firma ejemplares','fecha':'2026-05-30','hora':'11:00 – 14:00 y 16:00 – 19:30 h','lugar':'Feria del Libro de Pegalajar, Parque de La Charca','ciudad':'Pegalajar (Jaén)','descripcion':'Dulce López Rodríguez firma ejemplares de Creo que te quiero en Pegalajar.'},
    {'id':'ev-008','tipo':'Presentación','titulo':"'La habitación 320' en Barcelona",'subtitulo':'El Grupo Bojador presenta su colección de relatos','fecha':'2026-05-31','hora':'12:00 – 14:00 h','lugar':'Café de la Ópera, La Rambla 74','ciudad':'Barcelona','descripcion':'El Grupo Bojador presenta La habitación 320 en el Café de la Ópera de Barcelona.'},
    {'id':'ev-009','tipo':'Presentación','titulo':"'La gestión del silencio' en Oviedo",'subtitulo':'Manuel Bayona en el Aula Clarín de la Universidad de Oviedo','fecha':'2026-06-01','hora':'19:00 – 20:30 h','lugar':'Aula Clarín, edificio histórico Universidad, c/ San Francisco','ciudad':'Oviedo (Asturias)','descripcion':'Presentación de La gestión del silencio en el Aula Clarín de la Universidad de Oviedo.'},
    {'id':'ev-010','tipo':'Presentación','titulo':"'La gestión del silencio' en Madrid",'subtitulo':'Manuel Bayona ante directivos del Ministerio de Sanidad','fecha':'2026-06-09','hora':'13:00 – 14:30 h','lugar':'Plató de TV de Redacción Médica, c/ Rufino González 23 BIS','ciudad':'Madrid','descripcion':'Presentación de La gestión del silencio con el Director General de Ordenación Profesional del Ministerio de Sanidad.'},
    {'id':'ev-011','tipo':'Presentación','titulo':"'Espejos' en Madrid",'subtitulo':'Óscar Vázquez Mínguez presenta su poemario de 52 poemas','fecha':'2026-06-09','hora':'19:00 – 20:30 h','lugar':'Biblioteca Pública Manuel Vázquez Montalbán, c/ Francos Rodríguez 67','ciudad':'Madrid','descripcion':'Óscar Vázquez Mínguez presenta Espejos, acompañado por Carolina Illescas y el editor Alejandro Santiago.'},
    {'id':'ev-012','tipo':'Presentación','titulo':"Premio Volantones 2026 de Microrrelatos en Granada",'subtitulo':'Concesión del premio de la Asociación de Amigos de la Base Aérea de Armilla','fecha':'2026-06-05','hora':'19:00 – 20:30 h','lugar':'Sala Val del Omar, Biblioteca de Andalucía, c/ Profesor Sainz Cantero 6','ciudad':'Granada','descripcion':'Presentación del Premio Volantones 2026 de Microrrelatos y concesión del galardón.'},
    {'id':'ev-013','tipo':'Presentación','titulo':"'Trampantojos' en la Feria del Libro de Madrid",'subtitulo':'Ana Grandal firma su colección de 75 microrrelatos','fecha':'2026-06-10','hora':'17:30 – 18:00 h','lugar':'Caseta 170 de Sin Tarima Libros, Feria del Libro de Madrid','ciudad':'Madrid','descripcion':'Ana Grandal firma ejemplares de Trampantojos en la Feria del Libro de Madrid.'},
    {'id':'ev-014','tipo':'Presentación','titulo':"'Destilación' en Granada",'subtitulo':'Paula R. Bouzas presenta su poemario en el Colegio de Farmacéuticos','fecha':'2026-06-17','hora':'20:00 – 21:30 h','lugar':'Colegio Oficial de Farmacéuticos de Granada, c/ San Jerónimo 16','ciudad':'Granada','descripcion':'Presentación de Destilación, poemario de Paula R. Bouzas.'},
    {'id':'ev-015','tipo':'Presentación','titulo':"'Al tercer día' en Isla Cristina",'subtitulo':'David Macías Gómez presenta su novela histórica','fecha':'2026-07-13','hora':'21:00 – 22:30 h','lugar':'CIT Garum, Muelle Marina S/N','ciudad':'Isla Cristina (Huelva)','descripcion':'Presentación de Al tercer día, nueva novela de David Macías Gómez.'},
    {'id':'ev-016','tipo':'Presentación','titulo':"Conferencia «Cátaros en el Pirineo catalán»",'subtitulo':'Jesús Ávila Granados, autor de El holocausto cátaro','fecha':'2026-08-08','hora':'18:00 – 19:30 h','lugar':"Casals de Jubilats de Tírvia, Carrer de la Plaça de la Monja 1",'ciudad':"Tírvia (Lleida)",'descripcion':"Conferencia «Cátaros en el Pirineo catalán» a cargo de Jesús Ávila Granados."},
    {'id':'ev-017','tipo':'Presentación','titulo':"'Al tercer día' en la Feria del Libro de Alájar",'subtitulo':'David Macías Gómez presenta su novela histórica','fecha':'2026-08-12','hora':'20:00 – 21:30 h','lugar':"Biblioteca Pública Municipal «Arias Montano» (Centro Multifuncional)",'ciudad':'Alájar (Huelva)','descripcion':'Presentación de Al tercer día en la Feria del Libro de Alájar.'},
    {'id':'ev-018','tipo':'Presentación','titulo':"'La gestión del silencio' en Candás",'subtitulo':'Manuel Bayona presenta su obra sobre gestión sanitaria','fecha':'2026-09-17','hora':'19:00 – 20:30 h','lugar':"Biblioteca Pública Municipal «Carlos González Posada», Sala Benito d'Auxa",'ciudad':'Candás (Asturias)','descripcion':'Presentación de La gestión del silencio de Manuel Bayona en Candás.','autor_nombre':'Manuel Bayona García'},
    {'id':'ev-019','tipo':'Presentación','titulo':"'Destilación' en Ribadavia",'subtitulo':'Paula R. Bouzas presenta su poemario','fecha':'2026-08-14','hora':'','lugar':'Ribadavia','ciudad':'Ribadavia (Ourense)','descripcion':'Presentación de Destilación, poemario de Paula R. Bouzas, en Ribadavia.'},
    {'id':'ev-020','tipo':'Presentación','titulo':"'El mundial que España no ganó' en Torrelavega",'subtitulo':'Presentación en Torrelavega','fecha':'2026-08-14','hora':'','lugar':'Torrelavega','ciudad':'Torrelavega (Cantabria)','descripcion':'Presentación de El mundial que España no ganó en Torrelavega.'},
    {'id':'ev-021','tipo':'Presentación','titulo':"'El mundial que España no ganó' en Granada",'subtitulo':'Javier Ruiz Barquín presenta su diario íntimo','fecha':'2026-09-16','hora':'','lugar':'Granada','ciudad':'Granada','descripcion':'Presentación de El mundial que España no ganó en Granada.','autor_nombre':'Javier Ruiz Barquín'},
    {'id':'ev-022','tipo':'Presentación','titulo':"'La habitación 320' en Granada",'subtitulo':'El Grupo Bojador presenta su colección de relatos','fecha':'2026-09-24','hora':'','lugar':'Granada','ciudad':'Granada','descripcion':'El Grupo Bojador presenta La habitación 320 en Granada.'},
    {'id':'ev-023','tipo':'Presentación','titulo':"'El jardín de Irene' en Granada",'subtitulo':'Presentación en el barrio de La Chana, Granada','fecha':'2026-10-23','hora':'','lugar':'La Chana, Granada','ciudad':'Granada','descripcion':'Presentación de El jardín de Irene en el barrio de La Chana de Granada.'},
    {'id':'ev-024','tipo':'Presentación','titulo':"'Mujeres y guerra' en Granada",'subtitulo':'Presentación en Granada','fecha':'2026-05-01','hora':'','lugar':'Granada','ciudad':'Granada','descripcion':'Presentación del libro Mujeres y guerra en Granada.'},
    {'id':'ev-025','tipo':'Presentación','titulo':"'Huyendo a Granada' — Ruta literaria",'subtitulo':'Ruta literaria por la ciudad de Granada','fecha':'2026-05-03','hora':'','lugar':'Granada','ciudad':'Granada','descripcion':'Ruta literaria por los escenarios de Huyendo a Granada, con Victoria Eugenia Muñoz.'},
    {'id':'ev-026','tipo':'Presentación','titulo':"'Maneras de estar tumbada' en Granada",'subtitulo':'Presentación en Granada','fecha':'2026-05-05','hora':'','lugar':'Granada','ciudad':'Granada','descripcion':'Presentación del libro de Mar Navarro G.'},
    {'id':'ev-027','tipo':'Presentación','titulo':"'Al tercer día' en Granada",'subtitulo':'David Macías Gómez presenta su novela histórica','fecha':'2026-05-06','hora':'','lugar':'Granada','ciudad':'Granada','descripcion':'Presentación de Al tercer día, novela histórica de David Macías Gómez, en Granada.'},
    {'id':'ev-028','tipo':'Presentación','titulo':"'Cómodamente adormecido' en Granada",'subtitulo':'Juan Quero presenta su novela','fecha':'2026-05-10','hora':'','lugar':'Granada','ciudad':'Granada','descripcion':'Presentación de Cómodamente adormecido de Juan Quero en Granada.'},
    {'id':'ev-029','tipo':'Presentación','titulo':"'Al tercer día' — segunda presentación",'subtitulo':'David Macías Gómez presenta su novela','fecha':'2026-05-11','hora':'','lugar':'Granada','ciudad':'Granada','descripcion':'Segunda presentación de Al tercer día de David Macías Gómez.'},
    {'id':'ev-030','tipo':'Presentación','titulo':"'Los ríos nunca miran atrás' en Granada",'subtitulo':'José Luis Monroy Antón presenta su novela','fecha':'2026-05-14','hora':'','lugar':'Granada','ciudad':'Granada','descripcion':'Presentación de Los ríos nunca miran atrás en Granada.'},
    {'id':'ev-031','tipo':'Presentación','titulo':"'Nostalgias' en Granada",'subtitulo':'Susana Collado Vázquez presenta su poemario','fecha':'2026-05-14','hora':'','lugar':'Granada','ciudad':'Granada','descripcion':'Presentación del poemario Nostalgias de Susana Collado Vázquez en Granada.'},
    {'id':'ev-032','tipo':'Presentación','titulo':"'Caminando con tus ojos' en el Café Literario de Atarfe",'subtitulo':'Irene Bosch Blanco presenta su novela','fecha':'2026-04-22','hora':'','lugar':'Café Literario de Atarfe','ciudad':'Atarfe (Granada)','descripcion':'Encuentro con autores durante la semana del libro en Atarfe.'},
    {'id':'ev-033','tipo':'Presentación','titulo':"'Caminando con tus ojos' en La Ciutadella",'subtitulo':'Irene Bosch Blanco presenta su novela en Menorca','fecha':'2026-04-17','hora':'','lugar':'Antigua farmacia Llabrés','ciudad':'Ciutadella (Menorca)','descripcion':'Irene Bosch Blanco presentó su novela en la antigua farmacia Llabrés de Ciutadella.'},
    {'id':'ev-034','tipo':'Presentación','titulo':"'Caminando con tus ojos' en Ferrerías",'subtitulo':'Presentación en la Biblioteca de Ferrerías','fecha':'2026-04-16','hora':'','lugar':'Biblioteca Municipal de Ferrerías','ciudad':'Ferrerías (Menorca)','descripcion':'Irene Bosch Blanco presentó su novela en la Biblioteca de Ferrerías.'},
    {'id':'ev-035','tipo':'Presentación','titulo':"'Caminando con tus ojos' en Es Migjorn Gran",'subtitulo':'Encuentro con el Club de Jubilados','fecha':'2026-04-15','hora':'','lugar':'Club de Jubilados','ciudad':'Es Migjorn Gran (Menorca)','descripcion':'El Club de Jubilados de Es Migjorn Gran recibió a Irene Bosch Blanco para presentar su libro.'},
    {'id':'ev-036','tipo':'Presentación','titulo':"'Las doce cosechas' en Ceuta",'subtitulo':'Maite Cuesta presenta su novela','fecha':'2026-04-15','hora':'','lugar':'Biblioteca Pública del Estado','ciudad':'Ceuta','descripcion':'Presentación de la novela de Maite Cuesta en la Biblioteca Pública del Estado en Ceuta.'},
    {'id':'ev-037','tipo':'Presentación','titulo':"'Caminando con tus ojos' en el CEIP Pere Casasnovas",'subtitulo':'Taller literario para alumnos de primaria','fecha':'2026-04-14','hora':'','lugar':'CEIP Pere Casasnovas','ciudad':'Ciutadella (Menorca)','descripcion':'Irene Bosch Blanco realizó un taller para alumnos de sexto de primaria.'},
    {'id':'ev-038','tipo':'Presentación','titulo':"'Tú y el amor' en Orihuela",'subtitulo':'Jesús Paredes Ortiz presenta su poemario','fecha':'2026-04-13','hora':'','lugar':'Biblioteca Pública Municipal María Moliner','ciudad':'Orihuela (Alicante)','descripcion':'Presentación del poemario de Jesús Paredes Ortiz.'},
    {'id':'ev-039','tipo':'Presentación','titulo':"'El canto triste del cuervo' en Granada",'subtitulo':'José Prados Osuna presenta su novela histórica','fecha':'2026-04-10','hora':'','lugar':'Biblioteca de Andalucía','ciudad':'Granada','descripcion':'Presentación de la novela histórica de José Prados Osuna en la Biblioteca de Andalucía.'},
    {'id':'ev-040','tipo':'Presentación','titulo':"'La gestión del silencio' en Málaga",'subtitulo':'Manuel Bayona presenta su libro','fecha':'2026-03-26','hora':'','lugar':'Colegio Oficial de Médicos de Málaga','ciudad':'Málaga','descripcion':'Presentación del libro de Manuel Bayona en el Colegio Oficial de Médicos de Málaga.'},
    {'id':'ev-041','tipo':'Presentación','titulo':"'Lagrimaciendo sobre el vacío' en Íllora",'subtitulo':'Ana Barea Arco presenta su poemario','fecha':'2026-04-10','hora':'','lugar':'Biblioteca Pública Municipal','ciudad':'Íllora (Granada)','descripcion':'Presentación del poemario de Ana Barea Arco en Íllora.'},
    {'id':'ev-042','tipo':'Presentación','titulo':"'Destilación' en el Carmen de la Victoria (Granada)",'subtitulo':'Paula R. Bouzas presenta su poemario','fecha':'2026-03-27','hora':'','lugar':'Carmen de la Victoria','ciudad':'Granada','descripcion':'Presentación en un espacio íntimo de Granada.'},
    {'id':'ev-043','tipo':'Presentación','titulo':"'La vieja inquietud del aire' en Córdoba",'subtitulo':'Diego Castillo Barco presenta su libro','fecha':'2026-03-21','hora':'','lugar':'Biblioteca Pública Grupo Cántico','ciudad':'Córdoba','descripcion':'Presentación del libro de Diego Castillo Barco en Córdoba.'},
    {'id':'ev-044','tipo':'Presentación','titulo':"'La gestión del silencio' en Huelma",'subtitulo':'Manuel Bayona presenta su libro','fecha':'2026-03-20','hora':'','lugar':'Huelma','ciudad':'Huelma (Jaén)','descripcion':'Presentación de la obra de Manuel Bayona García en Huelma.'},
    {'id':'ev-045','tipo':'Presentación','titulo':"'Las doce cosechas' en Granada",'subtitulo':'Maite Cuesta presenta su novela','fecha':'2026-03-25','hora':'','lugar':'Biblioteca Pública Municipal Francisco Ayala','ciudad':'Granada','descripcion':'Presentación de la nueva novela de Maite Cuesta en la Biblioteca Francisco Ayala.'},
    {'id':'ev-046','tipo':'Presentación','titulo':"'Los ríos nunca miran atrás' en Jerte",'subtitulo':'José Luis Monroy Antón en el Festival Despierta 26','fecha':'2026-03-25','hora':'','lugar':'Festival Despierta 26','ciudad':'Jerte (Cáceres)','descripcion':'Presentación de la obra de José Luis Monroy Antón en el Festival Literario Despierta 26.'},
    {'id':'ev-047','tipo':'Presentación','titulo':"'Caminando con tus ojos' en la ONCE (Granada)",'subtitulo':'Irene Bosch Blanco presenta su novela','fecha':'2026-03-19','hora':'','lugar':'Sede de la ONCE en Granada','ciudad':'Granada','descripcion':'Irene Bosch Blanco presentó su libro en la sede de la ONCE en Granada.'},
    {'id':'ev-048','tipo':'Presentación','titulo':"'Los ríos nunca miran atrás' en Granada",'subtitulo':'Presentación en el Cuarto Real de Santo Domingo','fecha':'2026-04-15','hora':'','lugar':'Cuarto Real de Santo Domingo','ciudad':'Granada','descripcion':'Presentación de la novela de José Luis Monroy Antón.'},
    {'id':'ev-049','tipo':'Presentación','titulo':"'Caminando con tus ojos' en La Cocina de Molinos",'subtitulo':'Presentación en Granada','fecha':'2026-03-12','hora':'','lugar':'La Cocina de Molinos','ciudad':'Granada','descripcion':'Presentación en el corazón de Granada ante un público con conocimiento personal de la discapacidad.'},
    {'id':'ev-050','tipo':'Presentación','titulo':"'Caminando con tus ojos' en el CEIP La Inmaculada",'subtitulo':'Taller con alumnos','fecha':'2026-03-09','hora':'','lugar':'CEIP Ecoescuela La Inmaculada','ciudad':'Granada','descripcion':'Encuentro entre Irene Bosch y alumnos del colegio.'},
    {'id':'ev-051','tipo':'Presentación','titulo':"'La gestión del silencio' en Granada",'subtitulo':'Manuel Bayona presenta su libro','fecha':'2026-02-27','hora':'','lugar':'Atrio del Hotel Palacio Santa Paula','ciudad':'Granada','descripcion':'Presentación de Manuel Bayona en el Hotel Palacio Santa Paula de Granada.'},
    {'id':'ev-052','tipo':'Presentación','titulo':"'Crónica de un profesor de instituto' en Salobreña",'subtitulo':'Daniel Morales Escobar presenta su libro','fecha':'2026-02-27','hora':'','lugar':'Salobreña','ciudad':'Salobreña (Granada)','descripcion':'Presentación en Salobreña de la obra de Daniel Morales Escobar.'},
    {'id':'ev-053','tipo':'Presentación','titulo':"'Crónica de un profesor de instituto' en Granada",'subtitulo':'Presentación del libro de Daniel Morales Escobar','fecha':'2026-02-20','hora':'','lugar':'Granada','ciudad':'Granada','descripcion':'Presentación de Crónica de un profesor de instituto en Granada.'},
    {'id':'ev-054','tipo':'Presentación','titulo':"'Cómodamente adormecido' en el ciclo Letras Compartidas de Mijas",'subtitulo':'Juan Quero presenta su novela en Mijas','fecha':'2025-04-22','hora':'','lugar':'Ciclo Letras Compartidas','ciudad':'Mijas (Málaga)','descripcion':'Presentación de Cómodamente adormecido en el ciclo Letras Compartidas de Mijas.'},
    {'id':'ev-055','tipo':'Presentación','titulo':"'Cómodamente adormecido' en El Patio de Fuengirola",'subtitulo':'Juan Quero presenta su novela','fecha':'2025-04-22','hora':'','lugar':'El Patio, Fuengirola TV','ciudad':'Fuengirola (Málaga)','descripcion':'Entrevista y presentación de Juan Quero en El Patio de Fuengirola TV.'},
    {'id':'ev-056','tipo':'Presentación','titulo':"'El jardín de Estocolmo' en Melilla",'subtitulo':'Antonio César Morón presenta su novela','fecha':'2023-06-14','hora':'','lugar':'La Librería de Melilla','ciudad':'Melilla','descripcion':'Presentación de El jardín de Estocolmo en La Librería de Melilla.'},
  ];

  static List<Map<String, dynamic>> _blogNazariData() => [];

  // ── Autores (colección `autores`) ────────────────────────────────────────────

  Stream<List<Map<String, dynamic>>> obtenerAutores(String empresaId) {
    return _firestore
        .collection('empresas').doc(empresaId)
        .collection('autores')
        .orderBy('nombre')
        .snapshots()
        .map((s) => s.docs.map((d) => {'id': d.id, ...d.data()}).toList());
  }

  // ── Categorías ──────────────────────────────────────────────────────────────

  Stream<List<CategoriaBlog>> obtenerCategorias(String empresaId) {
    return _categoriasCol(empresaId)
        .orderBy('orden')
        .snapshots()
        .map((s) => s.docs
            .map((d) => CategoriaBlog.fromMap({...d.data(), 'id': d.id}))
            .where((c) => !c.eliminado)
            .toList())
        .handleError((_) {
          // Sin índice: fallback sin orden
          return _categoriasCol(empresaId).snapshots().map((s) => s.docs
              .map((d) => CategoriaBlog.fromMap({...d.data(), 'id': d.id}))
              .where((c) => !c.eliminado)
              .toList());
        });
  }

  /// Crea (id vacío) o actualiza una categoría. Devuelve su id.
  Future<String> guardarCategoria(String empresaId, CategoriaBlog cat) async {
    final ref = _categoriasCol(empresaId).doc(cat.id.isEmpty ? null : cat.id);
    await ref.set(cat.toMap(), SetOptions(merge: true));
    return ref.id;
  }

  Future<void> eliminarCategoria(String empresaId, String catId) async {
    // Verifica si hay artículos en uso (filtro eliminado en cliente)
    final uso = await _blogCol(empresaId)
        .where('categoria_id', isEqualTo: catId)
        .limit(5)
        .get();
    final enUso = uso.docs.any((d) => d.data()['eliminado'] != true);
    if (enUso) {
      throw Exception('No se puede eliminar: hay artículos en esta categoría');
    }
    await _categoriasCol(empresaId).doc(catId).update({'eliminado': true});
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // SEO
  // ═══════════════════════════════════════════════════════════════════════════

  DocumentReference<Map<String, dynamic>> _seoDoc(String empresaId) =>
      _firestore
          .collection('empresas')
          .doc(empresaId)
          .collection('configuracion')
          .doc('seo_web');

  Stream<SeoConfig> obtenerSeoConfig(String empresaId) {
    return _seoDoc(empresaId).snapshots().map((doc) =>
        doc.exists ? SeoConfig.fromMap(doc.data()!) : const SeoConfig());
  }

  Future<void> guardarSeoConfig(String empresaId, SeoConfig seo) async {
    await _seoDoc(empresaId).set(
        {...seo.toMap(), 'actualizado': FieldValue.serverTimestamp()},
        SetOptions(merge: true));
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // CONFIGURACIÓN AVANZADA (popup, banner, contacto)
  // ═══════════════════════════════════════════════════════════════════════════

  DocumentReference<Map<String, dynamic>> _configAvanzadaDoc(String empresaId) =>
      _firestore
          .collection('empresas')
          .doc(empresaId)
          .collection('configuracion')
          .doc('web_avanzada');

  Stream<ConfigWebAvanzada> obtenerConfigAvanzada(String empresaId) {
    return _configAvanzadaDoc(empresaId).snapshots().map((doc) =>
        doc.exists
            ? ConfigWebAvanzada.fromMap(doc.data()!)
            : const ConfigWebAvanzada());
  }

  Future<void> guardarConfigAvanzada(
      String empresaId, ConfigWebAvanzada config) async {
    await _configAvanzadaDoc(empresaId).set(
        {...config.toMap(), 'actualizado': FieldValue.serverTimestamp()},
        SetOptions(merge: true));
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // CONFIGURACIÓN FORMULARIO DE RESERVAS WEB
  // Guarda en: empresas/{id}/configuracion/reservas_web
  // El formulario HTML la lee en tiempo real para bloquear horas/fechas
  // ══════════════════════════════���════════════════════════════════════════════

  DocumentReference<Map<String, dynamic>> _configReservasWebDoc(String empresaId) =>
      _firestore
          .collection('empresas')
          .doc(empresaId)
          .collection('configuracion')
          .doc('reservas_web');

  Stream<ConfigReservasWeb> obtenerConfigReservasWeb(String empresaId) {
    return _configReservasWebDoc(empresaId).snapshots().map((doc) =>
        doc.exists
            ? ConfigReservasWeb.fromMap(doc.data()!)
            : const ConfigReservasWeb());
  }

  Future<void> guardarConfigReservasWeb(
      String empresaId, ConfigReservasWeb config) async {
    await _configReservasWebDoc(empresaId).set(
        {...config.toMap(), 'actualizado': FieldValue.serverTimestamp()},
        SetOptions(merge: true));
  }

  // ── Galería de imágenes web ───────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> obtenerGaleria(String empresaId) async {
    final snap = await _firestore
        .collection('empresas').doc(empresaId)
        .collection('galeria_web')
        .orderBy('subida', descending: true)
        .limit(100)
        .get();
    return snap.docs.map((d) => {'id': d.id, ...d.data()}).toList();
  }

  Future<void> agregarAGaleria(String empresaId, String url) async {
    await _firestore
        .collection('empresas').doc(empresaId)
        .collection('galeria_web')
        .add({'url': url, 'subida': FieldValue.serverTimestamp()});
  }

  Future<void> eliminarDeGaleria(String empresaId, String id) async {
    await _firestore
        .collection('empresas').doc(empresaId)
        .collection('galeria_web').doc(id).delete();
  }

  // ── Estado del script en la web ───────────────────────────────────────────

  Stream<DateTime?> obtenerUltimoPingScript(String empresaId) {
    return _firestore
        .collection('empresas').doc(empresaId)
        .collection('config_web').doc('script_status')
        .snapshots()
        .map((doc) {
          if (!doc.exists) return null;
          final ts = doc.data()?['ultimo_ping'];
          if (ts is Timestamp) return ts.toDate();
          return null;
        });
  }

  Stream<List<Map<String, dynamic>>> obtenerGaleriaStream(String empresaId) {
    return _firestore
        .collection('empresas').doc(empresaId)
        .collection('galeria_web')
        .orderBy('subida', descending: true)
        .limit(50)
        .snapshots()
        .map((snap) => snap.docs.map((d) => {'id': d.id, ...d.data()}).toList());
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // CATÁLOGO EDITORIAL (libros + autores)
  // ═══════════════════════════════════════════════════════════════════════════

  Stream<List<Map<String, dynamic>>> obtenerLibros(String empresaId) {
    return _catalogoCol(empresaId)
        .snapshots()
        .map((snap) {
          final docs = snap.docs.map((d) => {'id': d.id, ...d.data()}).toList();
          docs.sort((a, b) {
            final ta = (a['titulo'] as String? ?? a['nombre'] as String? ?? '').toLowerCase();
            final tb = (b['titulo'] as String? ?? b['nombre'] as String? ?? '').toLowerCase();
            return ta.compareTo(tb);
          });
          return docs;
        });
  }

  Future<void> guardarLibro(
      String empresaId, String? slug, Map<String, dynamic> data) async {
    final col = _firestore.collection('empresas').doc(empresaId).collection('libros');
    final id = (slug != null && slug.isNotEmpty) ? slug : null;
    if (id != null) {
      await col.doc(id).set({...data, 'fecha_actualizacion': FieldValue.serverTimestamp()},
          SetOptions(merge: true));
    } else {
      await col.add({...data, 'fecha_creacion': FieldValue.serverTimestamp()});
    }
  }

  Future<void> toggleActivoLibro(String empresaId, String slug, bool activo) async {
    await _firestore
        .collection('empresas').doc(empresaId)
        .collection('libros').doc(slug)
        .update({'activo': activo});
  }

  Future<void> eliminarLibro(String empresaId, String slug) async {
    await _firestore
        .collection('empresas').doc(empresaId)
        .collection('libros').doc(slug)
        .delete();
  }

  /// Genera un ID de Firestore determinista desde el nombre del autor,
  /// igual que el script de importación (`naz-${slug}`).
  static String _autorSlugId(String nombre) {
    final slug = nombre.toLowerCase()
        .replaceAll(RegExp(r'[àáâãäåā]'), 'a')
        .replaceAll(RegExp(r'[èéêëē]'), 'e')
        .replaceAll(RegExp(r'[ìíîïī]'), 'i')
        .replaceAll(RegExp(r'[òóôõöō]'), 'o')
        .replaceAll(RegExp(r'[ùúûüū]'), 'u')
        .replaceAll(RegExp(r'[ñ]'), 'n')
        .replaceAll(RegExp(r'[ç]'), 'c')
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-|-$'), '');
    return 'naz-$slug';
  }

  Future<void> guardarAutor(
      String empresaId, String? docId, Map<String, dynamic> data) async {
    final col = _firestore.collection('empresas').doc(empresaId).collection('autores');
    final nombre = data['nombre'] as String? ?? '';

    // Usar ID determinista para evitar duplicados al crear nuevos autores
    final id = (docId != null && docId.isNotEmpty)
        ? docId
        : _autorSlugId(nombre);

    final isNew = docId == null || docId.isEmpty;
    if (isNew) {
      // Insertar al principio: desplazar prioridad de todos los existentes con prioridad > 0
      try {
        final snap = await col.get();
        final shiftBatch = _firestore.batch();
        for (final doc in snap.docs) {
          final p = (doc.data()['prioridad'] as num?)?.toInt() ?? 0;
          if (p > 0) shiftBatch.update(doc.reference, {'prioridad': p + 1});
        }
        await shiftBatch.commit();
      } catch (_) {}
      await col.doc(id).set({
        ...data,
        'prioridad': 1,
        'fecha_creacion': FieldValue.serverTimestamp(),
        'fecha_actualizacion': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } else {
      await col.doc(id).set({
        ...data,
        'fecha_actualizacion': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    }
    unawaited(_bumpWebVersion(empresaId, 'autores'));
    unawaited(publicarCacheWeb(empresaId));
  }

  Future<void> eliminarAutor(String empresaId, String docId) async {
    await _firestore
        .collection('empresas').doc(empresaId)
        .collection('autores').doc(docId)
        .delete();
    unawaited(_bumpWebVersion(empresaId, 'autores'));
    unawaited(publicarCacheWeb(empresaId));
  }

  /// Elimina autores duplicados (mismo nombre normalizado) conservando
  /// el registro con más datos (bio + foto + género + lugar).
  /// Devuelve el número de documentos eliminados.
  Future<int> dedupAutores(String empresaId) async {
    final col  = _firestore.collection('empresas').doc(empresaId).collection('autores');
    final snap = await col.get();

    // Agrupar por nombre normalizado
    final grupos = <String, List<DocumentSnapshot>>{};
    for (final doc in snap.docs) {
      final d      = doc.data();
      final nombre = (d['nombre'] as String? ?? '').trim();
      if (nombre.isEmpty) continue;
      final key = _autorSlugId(nombre); // mismo hash que el ID determinista
      grupos[key] = [...(grupos[key] ?? []), doc];
    }

    var batch   = _firestore.batch();
    var cnt     = 0;
    var deleted = 0;

    for (final grupo in grupos.values) {
      if (grupo.length <= 1) continue;

      // Puntuar cada doc: más datos = mayor puntuación
      int score(DocumentSnapshot doc) {
        final d = doc.data() as Map<String, dynamic>;
        int s = 0;
        if ((d['bio']         as String? ?? '').isNotEmpty) s += 6;
        if ((d['foto']        as String? ?? '').isNotEmpty) s += 5;
        if ((d['foto_url']    as String? ?? '').isNotEmpty) s += 5;
        if ((d['descripcion'] as String? ?? '').isNotEmpty) s += 3;
        if ((d['genero']      as String? ?? '').isNotEmpty) s += 2;
        if ((d['lugar']       as String? ?? '').isNotEmpty) s += 2;
        // Preferir IDs con prefijo naz- (importación canónica)
        if (doc.id.startsWith('naz-')) s += 10;
        return s;
      }

      final sorted = [...grupo]..sort((a, b) => score(b) - score(a));

      // Conservar el más rico; si su ID no es determinista, re-escribirlo
      final keeper = sorted.first;
      final keepId = _autorSlugId(
          ((keeper.data() as Map<String, dynamic>)['nombre'] as String? ?? ''));
      if (keeper.id != keepId) {
        // Mover al ID canónico
        final kData = keeper.data() as Map<String, dynamic>;
        batch.set(col.doc(keepId), {
          ...kData,
          'fecha_actualizacion': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
        batch.delete(keeper.reference);
        cnt += 2;
      }

      // Eliminar el resto
      for (final dup in sorted.skip(1)) {
        batch.delete(dup.reference);
        deleted++;
        cnt++;
        if (cnt >= 490) {
          await batch.commit();
          batch = _firestore.batch();
          cnt   = 0;
        }
      }
    }
    if (cnt > 0) await batch.commit();
    return deleted;
  }

  /// Elimina entradas de blog duplicadas por slug o título dentro de un tipo.
  /// Conserva la entrada con más contenido (con imagen, mayor contenido, etc.).
  /// Devuelve el número de documentos eliminados.
  Future<int> dedupBlogPorTipo(String empresaId, String tipo) async {
    final col  = _blogCol(empresaId);
    final snap = await col.where('tipo', isEqualTo: tipo).get();

    // Normalizar para comparar (sin acentos, minúsculas)
    String normStr(String s) => s.toLowerCase().trim()
        .replaceAll(RegExp(r'[àáâãäåā]'), 'a')
        .replaceAll(RegExp(r'[èéêëē]'), 'e')
        .replaceAll(RegExp(r'[ìíîïī]'), 'i')
        .replaceAll(RegExp(r'[òóôõöō]'), 'o')
        .replaceAll(RegExp(r'[ùúûüū]'), 'u')
        .replaceAll(RegExp(r'[^\w\s]'), '');

    // Agrupar por slug (primero) o por título normalizado (como fallback)
    final grupos = <String, List<QueryDocumentSnapshot<Map<String, dynamic>>>>{};
    for (final doc in snap.docs) {
      final d     = doc.data();
      final slug  = (d['slug'] as String? ?? '').trim();
      final titulo = normStr(d['titulo'] as String? ?? '');
      final clave  = slug.isNotEmpty ? 'slug:$slug' : (titulo.isNotEmpty ? 'tit:$titulo' : 'id:${doc.id}');
      groups(clave, doc, grupos);
    }

    int score(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
      final d = doc.data();
      int s = 0;
      if ((d['imagen_url'] as String? ?? '').isNotEmpty) s += 5;
      if ((d['contenido'] as String? ?? '').length > 100) s += 4;
      if ((d['resumen'] as String? ?? '').isNotEmpty) s += 3;
      if (d['publicada'] == true) s += 2;
      if ((d['slug'] as String? ?? '').isNotEmpty) s += 1;
      return s;
    }

    var batch   = _firestore.batch();
    var cnt     = 0;
    var deleted = 0;

    for (final grupo in grupos.values) {
      if (grupo.length <= 1) continue;
      final sorted = [...grupo]..sort((a, b) => score(b) - score(a));
      for (final dup in sorted.skip(1)) {
        batch.delete(dup.reference);
        deleted++;
        cnt++;
        if (cnt >= 490) {
          await batch.commit();
          batch = _firestore.batch();
          cnt   = 0;
        }
      }
    }
    if (cnt > 0) await batch.commit();
    return deleted;
  }

  static void groups(String clave, QueryDocumentSnapshot<Map<String, dynamic>> doc,
      Map<String, List<QueryDocumentSnapshot<Map<String, dynamic>>>> grupos) {
    (grupos[clave] ??= []).add(doc);
  }

  /// Lee `catalogo_web`, agrupa las categorías de cada libro por autor, y
  /// actualiza el campo `genero` de cada autor con sus categorías únicas.
  /// Vincula por `campo_autor_id` si existe, si no por `campo_autor` (nombre).
  /// Devuelve el número de autores actualizados.
  Future<int> sincronizarGenerosAutores(String empresaId) async {
    final librosSnap = await _firestore
        .collection('empresas').doc(empresaId)
        .collection('catalogo_web').get();

    final porId     = <String, Set<String>>{};
    final porNombre = <String, Set<String>>{};

    for (final doc in librosSnap.docs) {
      final d = doc.data();
      // Extraer categorías del libro
      final cats = <String>{};
      final arr = d['categorias'];
      if (arr is List && arr.isNotEmpty) {
        for (final c in arr) {
          final s = c.toString().trim();
          if (s.isNotEmpty) cats.add(s);
        }
      } else {
        for (final part in (d['categoria'] as String? ?? '').split('/')) {
          final s = part.trim();
          if (s.isNotEmpty) cats.add(s);
        }
      }
      if (cats.isEmpty) continue;

      final autorId     = (d['campo_autor_id'] as String? ?? '').trim();
      final autorNombre = (d['campo_autor']    as String? ?? '').trim();
      if (autorId.isNotEmpty) {
        porId[autorId] = {...(porId[autorId] ?? {}), ...cats};
      } else if (autorNombre.isNotEmpty) {
        porNombre[autorNombre] = {...(porNombre[autorNombre] ?? {}), ...cats};
      }
    }

    if (porId.isEmpty && porNombre.isEmpty) return 0;

    final autoresSnap = await _firestore
        .collection('empresas').doc(empresaId)
        .collection('autores').get();

    var batch   = _firestore.batch();
    var cnt     = 0;
    var updated = 0;

    for (final doc in autoresSnap.docs) {
      final nombre = ((doc.data())['nombre'] as String? ?? '').trim();
      Set<String>? cats;
      if (porId.containsKey(doc.id))             cats = porId[doc.id];
      if (cats == null && porNombre.containsKey(nombre)) cats = porNombre[nombre];
      if (cats == null || cats.isEmpty) continue;

      final generoStr = (cats.toList()..sort()).join(' / ');
      batch.update(doc.reference, {
        'genero': generoStr,
        'fecha_actualizacion': FieldValue.serverTimestamp(),
      });
      updated++;
      cnt++;
      if (cnt >= 490) {
        await batch.commit();
        batch = _firestore.batch();
        cnt   = 0;
      }
    }

    if (cnt > 0) await batch.commit();
    return updated;
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // CATÁLOGO WEB GENÉRICO — catalogo_web (sync tiempo real a la web)
  // ═══════════════════════════════════════════════════════════════════════════

  CollectionReference<Map<String, dynamic>> _catalogoCol(String empresaId) =>
      _firestore.collection('empresas').doc(empresaId).collection('catalogo_web');

  Stream<List<Map<String, dynamic>>> obtenerCatalogoWeb(String empresaId) {
    return _catalogoCol(empresaId)
        .snapshots()
        .map((snap) {
          final docs = snap.docs.map((d) => {'id': d.id, ...d.data()}).toList();
          docs.sort((a, b) =>
              ((a['orden'] as num?)?.toInt() ?? 9999)
              .compareTo((b['orden'] as num?)?.toInt() ?? 9999));
          return docs;
        });
  }

  /// Stream de catálogo filtrado por seccion_id (secciones dinámicas data-fluix)
  Stream<List<Map<String, dynamic>>> obtenerCatalogoWebSeccion(
      String empresaId, String seccionId) {
    return _catalogoCol(empresaId)
        .where('seccion_id', isEqualTo: seccionId)
        .snapshots()
        .map((snap) {
          final docs = snap.docs.map((d) => {'id': d.id, ...d.data()}).toList();
          docs.sort((a, b) =>
              ((a['orden'] as num?)?.toInt() ?? 9999)
              .compareTo((b['orden'] as num?)?.toInt() ?? 9999));
          return docs;
        });
  }

  Future<void> guardarItemCatalogo(
      String empresaId, String? docId, Map<String, dynamic> data) async {
    if (docId != null && docId.isNotEmpty) {
      await _catalogoCol(empresaId).doc(docId).set(
          {...data, 'fecha_actualizacion': FieldValue.serverTimestamp()},
          SetOptions(merge: true));
      // Sincronizar datos en seleccion_nazari si el libro está en la Selección
      unawaited(_sincronizarEnSeleccion(empresaId, docId, data));
    } else {
      // Insertar al principio: desplazar orden de todos los existentes +1
      try {
        final existingSnap = await _catalogoCol(empresaId).get();
        if (existingSnap.docs.isNotEmpty) {
          final shiftBatch = _firestore.batch();
          for (final doc in existingSnap.docs) {
            final cur = (doc.data()['orden'] as num?)?.toInt() ?? 0;
            shiftBatch.update(doc.reference, {'orden': cur + 1});
          }
          await shiftBatch.commit();
        }
      } catch (_) {}
      data['orden'] = 0;
      await _catalogoCol(empresaId)
          .add({...data, 'fecha_creacion': FieldValue.serverTimestamp()});
    }
    unawaited(_bumpWebVersion(empresaId, 'catalogo_web'));
    unawaited(publicarCacheWeb(empresaId));
  }

  Future<void> _sincronizarEnSeleccion(
      String empresaId, String catalogoId, Map<String, dynamic> data) async {
    try {
      final snap = await _firestore
          .collection('empresas').doc(empresaId)
          .collection('seleccion_nazari')
          .where('catalogo_id', isEqualTo: catalogoId)
          .get();
      if (snap.docs.isEmpty) return;
      final titulo  = data['nombre']      as String? ?? data['titulo'] as String? ?? '';
      final autor   = data['campo_autor'] as String? ?? data['autor']  as String? ?? '';
      final imagen  = data['imagen_url']  as String? ?? data['imagen'] as String? ?? '';
      final precio  = data['precio']?.toString() ?? '';
      final stripe  = data['stripe_link'] as String? ?? '';
      final slug    = (data['slug'] as String?)?.isNotEmpty == true
          ? data['slug'] as String : catalogoId;
      final batch = _firestore.batch();
      for (final doc in snap.docs) {
        batch.update(doc.reference, {
          if (titulo.isNotEmpty)  'titulo': titulo,
          if (autor.isNotEmpty)   'autor':  autor,
          if (imagen.isNotEmpty)  'imagen': imagen,
          if (precio.isNotEmpty)  'precio': precio,
          if (stripe.isNotEmpty)  'stripe_link': stripe,
          'slug': slug,
        });
      }
      await batch.commit();
    } catch (_) {}
  }

  Future<void> toggleActivoItemCatalogo(
      String empresaId, String docId, bool activo) async {
    final col = _catalogoCol(empresaId);

    // Al ACTIVAR: desactivar todos los demás documentos con el mismo slug
    // para garantizar que Fluix sea la única fuente y el libro aparezca una sola vez.
    if (activo) {
      final thisDoc = await col.doc(docId).get();
      if (thisDoc.exists) {
        final slug = thisDoc.data()?['slug'] as String? ?? '';
        if (slug.isNotEmpty) {
          final porSlug = await col.where('slug', isEqualTo: slug).get();
          if (porSlug.docs.length > 1) {
            final batch = _firestore.batch();
            for (final d in porSlug.docs) {
              if (d.id != docId) {
                batch.update(d.reference, {'activo': false});
              }
            }
            await batch.commit();
          }
        }
      }
    }

    await col.doc(docId).update({
      'activo': activo,
      'fecha_actualizacion': FieldValue.serverTimestamp(),
    });
    unawaited(publicarCacheWeb(empresaId));
  }

  Future<void> eliminarItemCatalogo(String empresaId, String docId) async {
    await _catalogoCol(empresaId).doc(docId).delete();
    unawaited(_bumpWebVersion(empresaId, 'catalogo_web'));
    unawaited(publicarCacheWeb(empresaId));
  }

  Future<void> toggleLibroDelMesCatalogo(
      String empresaId, String docId, bool actual) async {
    final col = _catalogoCol(empresaId);
    final batch = _firestore.batch();
    // Quitar libro del mes de cualquier otro item
    final actuales = await col.where('es_libro_del_mes', isEqualTo: true).get();
    for (final d in actuales.docs) {
      batch.update(d.reference, {'es_libro_del_mes': false});
    }
    if (!actual) {
      batch.update(col.doc(docId), {'es_libro_del_mes': true});
    }
    await batch.commit();
  }

  Future<void> toggleMasVendidoCatalogo(
      String empresaId, String docId, bool actual) async {
    await _catalogoCol(empresaId).doc(docId)
        .update({'es_mas_vendido': !actual});
  }

  /// Migra libros existentes de la colección `libros` a `catalogo_web`.
  Future<int> migrarLibrosACatalogoWeb(String empresaId) async {
    final snap = await _firestore
        .collection('empresas').doc(empresaId)
        .collection('libros').get();
    if (snap.docs.isEmpty) return 0;
    int migrados = 0;
    for (var i = 0; i < snap.docs.length; i++) {
      final l = snap.docs[i].data();
      final payLink = (l['payment_link'] as String? ?? '').isNotEmpty
          ? l['payment_link'] as String
          : (l['payment_link_test'] as String? ?? '');
      final nombre = l['titulo'] ?? l['nombre'] ?? '';
      final autor  = l['autor'] ?? '';
      final genero = l['genero'] ?? '';
      final imagen = l['imagen_url'] ?? l['imagen'] ?? '';
      await _catalogoCol(empresaId).doc(snap.docs[i].id).set({
        'nombre':      nombre,
        'titulo':      nombre,           // alias canónico para web
        'descripcion': l['sinopsis'] ?? l['descripcion'] ?? '',
        'precio':      l['precio'] ?? '',
        'precio_digital': l['precioEbook'] ?? '',
        'imagen_url':  imagen,
        'imagen':      imagen,           // alias canónico para web
        'activo':      l['activo'] ?? true,
        'orden':       i,
        'slug':        l['slug'] ?? snap.docs[i].id,
        'tag':         l['tag'] ?? '',
        'categoria':   genero,
        'genero':      genero,           // alias canónico para web
        'campo_autor': autor,
        'autor':       autor,            // alias canónico para web
        'campo_coleccion': l['coleccion'] ?? '',
        'coleccion':   l['coleccion'] ?? '',  // alias canónico para web
        'campo_isbn':  l['isbn'] ?? '',
        'campo_paginas': l['paginas']?.toString() ?? '',
        'campo_formato': l['formato'] ?? '',
        'campo_dimensiones': l['dimensiones'] ?? '',
        'campo_anio':  l['anio']?.toString() ?? '',
        'campo_mes':   l['mes'] ?? '',
        if (payLink.isNotEmpty) ...{
          'stripe_link':  payLink,
          'payment_link': payLink,       // alias canónico para checkout
        },
        'origen':      'libros',
        'migrado_en':  FieldValue.serverTimestamp(),
        'guardado_en': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      migrados++;
    }
    return migrados;
  }

  /// Sincroniza los Payment Links de Stripe desde `libros` a `catalogo_web`.
  /// Lee todos los libros con `payment_link` y los escribe en `stripe_link`
  /// del item correspondiente en `catalogo_web` (por slug o por ID del doc).
  /// Devuelve el nº de items actualizados.
  Future<int> sincronizarLinksStripe(String empresaId) async {
    final librosSnap = await _firestore
        .collection('empresas').doc(empresaId)
        .collection('libros').get();
    if (librosSnap.docs.isEmpty) return 0;

    final batch = _firestore.batch();
    int actualizados = 0;

    for (final libroDoc in librosSnap.docs) {
      final l = libroDoc.data();
      final payLink = (l['payment_link'] as String? ?? '').isNotEmpty
          ? l['payment_link'] as String
          : (l['payment_link_test'] as String? ?? '');
      if (payLink.isEmpty) continue;

      final slug = l['slug'] as String? ?? '';

      // Buscar en catalogo_web por doc ID (mismo que libros) o por slug
      final candidatos = <DocumentReference<Map<String, dynamic>>>[];

      // 1. Mismo ID de documento
      candidatos.add(_catalogoCol(empresaId).doc(libroDoc.id));

      // 2. Buscar por slug si es diferente al id
      if (slug.isNotEmpty && slug != libroDoc.id) {
        final porSlug = await _catalogoCol(empresaId)
            .where('slug', isEqualTo: slug).limit(1).get();
        if (porSlug.docs.isNotEmpty) {
          candidatos.add(porSlug.docs.first.reference);
        }
      }

      for (final ref in candidatos) {
        batch.set(ref, {'stripe_link': payLink, 'payment_link': payLink}, SetOptions(merge: true));
      }
      actualizados++;
    }

    if (actualizados > 0) await batch.commit();
    return actualizados;
  }

  /// Elimina documentos duplicados de `catalogo_web` agrupando por título normalizado.
  /// Conserva el documento más completo de cada grupo (con stripe_link, imagen, etc.)
  /// y borra los demás. Devuelve el número de documentos eliminados.
  Future<int> deduplicarCatalogoWeb(String empresaId) async {
    final snap = await _catalogoCol(empresaId).get();
    if (snap.docs.length < 2) return 0;

    // Agrupar por título normalizado
    final grupos = <String, List<QueryDocumentSnapshot<Map<String, dynamic>>>>{};
    for (final doc in snap.docs) {
      final d = doc.data();
      final tit = (d['titulo'] as String? ?? d['nombre'] as String? ?? '').toLowerCase().trim();
      if (tit.isEmpty) continue;
      grupos.putIfAbsent(tit, () => []).add(doc);
    }

    // Función de puntuación: mayor puntuación = documento más completo
    int _score(Map<String, dynamic> d) {
      int s = 0;
      if ((d['stripe_link'] as String? ?? '').isNotEmpty) s += 4;
      if ((d['imagen'] as String? ?? '').isNotEmpty) s += 3;
      if ((d['imagen_url'] as String? ?? '').isNotEmpty) s += 2;
      if ((d['autor'] as String? ?? d['campo_autor'] as String? ?? '').isNotEmpty) s += 2;
      if ((d['slug'] as String? ?? '').isNotEmpty) s += 1;
      if ((d['descripcion'] as String? ?? '').isNotEmpty) s += 1;
      return s;
    }

    int eliminados = 0;
    const lote = 500;
    var batch = _firestore.batch();
    int enBatch = 0;

    for (final docs in grupos.values) {
      if (docs.length < 2) continue;
      // Ordenar por puntuación descendente; el primero es el que conservamos
      docs.sort((a, b) => _score(b.data()).compareTo(_score(a.data())));
      for (var i = 1; i < docs.length; i++) {
        batch.delete(docs[i].reference);
        enBatch++;
        eliminados++;
        if (enBatch >= lote) {
          await batch.commit();
          batch = _firestore.batch();
          enBatch = 0;
        }
      }
    }
    if (enBatch > 0) await batch.commit();
    return eliminados;
  }

  /// Importa un producto del catálogo de pedidos al catálogo web.
  Future<void> importarProductoComoItemCatalogo(
      String empresaId, Map<String, dynamic> producto) async {
    final nombre = producto['nombre'] as String? ?? '';
    final precio = (producto['precio'] as num?)?.toDouble() ?? 0.0;
    await guardarItemCatalogo(empresaId, null, {
      'nombre':      nombre,
      'descripcion': producto['descripcion'] as String? ?? '',
      'precio':      precio > 0 ? '${precio.toStringAsFixed(2)} €' : '',
      'imagen_url':  producto['imagenUrl'] as String? ?? producto['imagen_url'] as String? ?? '',
      'categoria':   producto['categoria'] as String? ?? '',
      'activo':      true,
      'origen':      'productos',
      'producto_id': producto['id'] as String? ?? '',
    });
  }

  Stream<List<Map<String, dynamic>>> obtenerProductosCatalogo(String empresaId) {
    return _firestore
        .collection('empresas').doc(empresaId)
        .collection('productos')
        .where('activo', isEqualTo: true)
        .orderBy('nombre')
        .snapshots()
        .map((snap) => snap.docs.map((d) => {'id': d.id, ...d.data()}).toList())
        .handleError((_) => <Map<String, dynamic>>[]);
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // DATOS DE EJEMPLO — Editorial Nazarí
  // ═══════════════════════════════════════════════════════════════════════════

  Future<void> crearLibroEjemploNazari(String empresaId) async {
    const slug = 'la-granada-invisible';
    final data = <String, dynamic>{
      'slug':        slug,
      'titulo':      'La Granada Invisible',
      'autor':       'Carmen Ruiz Lozano',
      'autorExtra':  'Prólogo de Miguel Ángel Fernández',
      'genero':      'Narrativa contemporánea',
      'coleccion':   'Voces del Sur',
      'tag':         'Novedad',
      'precio':      '16,50 €',
      'precioEbook': '6,99 €',
      'isbn':        '978-84-99999-00-1',
      'paginas':     '312',
      'mes':         'Septiembre',
      'anio':        2026,
      'formato':     'Rústica con solapas',
      'dimensiones': '14 × 21 cm',
      'imagen_url':  '',
      'sinopsis':
          'Una historia sobre la memoria, la identidad y los barrios que desaparecen sin '
          'que nadie los llore. Carmen Ruiz Lozano nos lleva de la mano por las callejuelas '
          'del Albaicín de los años ochenta, donde una niña descubre que su ciudad guarda '
          'secretos que los adultos prefieren olvidar.\n\n'
          'Con una prosa delicada y precisa, La Granada Invisible es un homenaje a quienes '
          'construyeron la ciudad con sus manos y desaparecieron de sus páginas de historia.',
      'bio':
          'Carmen Ruiz Lozano (Granada, 1979) es profesora de Literatura en la Universidad '
          'de Granada y autora de los poemarios Raíces de Agua y El color del viento. '
          'La Granada Invisible es su primera novela.',
      'activo': true,
      'fecha_creacion': FieldValue.serverTimestamp(),
    };
    await _firestore
        .collection('empresas').doc(empresaId)
        .collection('libros').doc(slug)
        .set(data, SetOptions(merge: true));
  }

  Future<void> crearAutorEjemploNazari(String empresaId) async {
    final data = <String, dynamic>{
      'nombre':      'Carmen Ruiz Lozano',
      'genero':      'Narrativa contemporánea',
      'lugar':       'Granada · 1979',
      'descripcion': 'Profesora de Literatura y narradora granadina, autora de La Granada Invisible.',
      'bio':
          'Carmen Ruiz Lozano nació en Granada en 1979. Doctora en Filología Hispánica por '
          'la Universidad de Granada, compagina la docencia universitaria con la escritura.\n\n'
          'Su obra poética —Raíces de Agua (2012) y El color del viento (2018)— ha sido '
          'reconocida con el Premio Jóvenes Creadores de Andalucía y traducida al italiano '
          'y al francés.\n\n'
          'La Granada Invisible (2026), su primera novela, surge de la investigación oral '
          'que llevó a cabo entre vecinos del Albaicín durante más de cinco años.',
      'foto_url': '',
      'activo':   true,
      'fecha_creacion': FieldValue.serverTimestamp(),
    };
    await _firestore
        .collection('empresas').doc(empresaId)
        .collection('autores').add(data);
  }

  Future<void> crearNoticiaEjemplo(String empresaId) async {
    final noticia = EntradaBlog(
      id: '',
      titulo: 'Editorial Nazarí en la Feria del Libro de Granada 2026',
      slug: 'editorial-nazari-feria-libro-granada-2026',
      resumen:
          'Estaremos presentes con caseta propia del 6 al 15 de junio. '
          'Presentaciones, firmas y descuentos exclusivos en todos nuestros títulos.',
      contenido:
          '# Editorial Nazarí en la Feria del Libro de Granada 2026\n\n'
          'Un año más, **Editorial Nazarí** estará presente en la **Feria del Libro de Granada**, '
          'que se celebra del **6 al 15 de junio de 2026** en el Paseo del Salón.\n\n'
          '## ¿Dónde encontrarnos?\n\n'
          'Puedes visitarnos en la **caseta nº 24**, situada junto al estanque central. '
          'El horario de atención será de 10:00 a 14:00 h y de 17:30 a 21:30 h todos los días.\n\n'
          '## Presentaciones y firmas\n\n'
          '| Fecha | Hora | Evento |\n'
          '|-------|------|--------|\n'
          '| 7 de junio | 19:00 h | Presentación de *La Granada Invisible* con Carmen Ruiz Lozano |\n'
          '| 10 de junio | 18:00 h | Firma de libros — colección Voces del Sur |\n'
          '| 14 de junio | 19:30 h | Mesa redonda: «El futuro de la narrativa andaluza» |\n\n'
          '## Descuentos exclusivos\n\n'
          'Durante toda la feria, los visitantes de nuestra caseta disfrutarán de un **15 % de '
          'descuento** en todos los títulos del catálogo y del **20 % en packs de colección**.\n\n'
          '---\n\n'
          '*¿Tienes alguna pregunta? Escríbenos a [info@editorialnazari.com](mailto:info@editorialnazari.com) '
          'o llámanos al 958 00 00 00.*',
      estado: EstadoBlog.publicado,
      fechaPublicacion: DateTime.now(),
      autor: 'Redacción Editorial Nazarí',
      etiquetas: ['feria del libro', 'granada', 'eventos', '2026'],
      destacado: true,
      tipo: 'noticia',
      seoMetaTitle: 'Editorial Nazarí en la Feria del Libro de Granada 2026',
      seoMetaDescription:
          'Visítanos en la caseta nº 24 de la Feria del Libro de Granada del 6 al 15 de junio. '
          'Presentaciones, firmas y un 15 % de descuento en todo el catálogo.',
      seoKeywords: ['editorial nazarí', 'feria del libro granada', 'presentación libros'],
    );
    await guardarEntradaBlog(empresaId, noticia);
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // CARTA WEB — empresas/{id}/carta_web
  // ═══════════════════════════════════════════════════════════════════════════

  CollectionReference<Map<String, dynamic>> _cartaCol(String empresaId) =>
      _firestore.collection('empresas').doc(empresaId).collection('carta_web');

  Stream<List<Map<String, dynamic>>> obtenerCartaWeb(String empresaId) =>
      _cartaCol(empresaId)
          .orderBy('categoria')
          .orderBy('orden')
          .snapshots()
          .map((s) => s.docs.map((d) => {...d.data(), 'id': d.id}).toList());

  Future<void> guardarItemCartaWeb(String empresaId, Map<String, dynamic> item) async {
    final col = _cartaCol(empresaId);
    final id  = item['id'] as String?;
    final data = Map<String, dynamic>.from(item)..remove('id');
    if (id == null || id.isEmpty) {
      data['orden'] = (await col.get()).docs.length;
      await col.add(data);
    } else {
      await col.doc(id).set(data, SetOptions(merge: true));
    }
  }

  Future<void> eliminarItemCartaWeb(String empresaId, String itemId) =>
      _cartaCol(empresaId).doc(itemId).delete();

  Future<void> toggleDisponibleCartaWeb(
          String empresaId, String itemId, bool disponible) =>
      _cartaCol(empresaId).doc(itemId).update({'disponible': disponible});

  /// Sincroniza todos los items de carta_web → contenido_web/{seccionId}.contenido.items_carta
  /// para que la web de Hostinger que usa [data-fluix-seccion] refleje los cambios.
  Future<void> sincronizarCartaASeccion(
      String empresaId, String seccionId) async {
    if (seccionId.isEmpty) return;
    try {
      final snap = await _cartaCol(empresaId)
          .orderBy('categoria')
          .orderBy('orden')
          .get();
      final items = snap.docs.map((d) {
        final data = Map<String, dynamic>.from(d.data())..remove('id');
        return data;
      }).toList();
      await _firestore
          .collection('empresas').doc(empresaId)
          .collection('contenido_web').doc(seccionId)
          .set({'contenido': {'items_carta': items}}, SetOptions(merge: true));
    } catch (_) {
      // No bloquear la UI si falla la sincronización
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // MENÚ SEMANAL — empresas/{id}/menu_semanal
  // ═══════════════════════════════════════════════════════════════════════════

  CollectionReference<Map<String, dynamic>> _menuCol(String empresaId) =>
      _firestore.collection('empresas').doc(empresaId).collection('menu_semanal');

  Stream<List<Map<String, dynamic>>> obtenerMenuSemanal(String empresaId) =>
      _menuCol(empresaId)
          .orderBy('orden')
          .snapshots()
          .map((s) => s.docs.map((d) => {...d.data(), 'id': d.id}).toList());

  Future<void> guardarDiaMenu(String empresaId, Map<String, dynamic> dia) async {
    final col = _menuCol(empresaId);
    final id  = dia['id'] as String?;
    final data = Map<String, dynamic>.from(dia)
      ..remove('id')
      ..['ultima_actualizacion'] = FieldValue.serverTimestamp();
    if (id == null || id.isEmpty) {
      data['orden'] = (await col.get()).docs.length;
      await col.add(data);
    } else {
      await col.doc(id).set(data, SetOptions(merge: true));
    }
  }

  Future<void> toggleDiaMenuActivo(String empresaId, String diaId, bool activo) =>
      _menuCol(empresaId).doc(diaId).update({'activo': activo});

  Future<void> eliminarDiaMenu(String empresaId, String diaId) =>
      _menuCol(empresaId).doc(diaId).delete();

  // ═══════════════════════════════════════════════════════════════════════════
  // RESERVAS WEB — acciones sobre empresas/{id}/reservas
  // ═══════════════════════════════════════════════════════════════════════════

  Future<void> confirmarReservaWeb(String empresaId, String reservaId) =>
      _firestore
          .collection('empresas').doc(empresaId)
          .collection('reservas').doc(reservaId)
          .update({
            'estado': 'confirmada', // formato único (minúsculas)
            'fecha_modificacion': FieldValue.serverTimestamp(),
          });

  Future<void> cancelarReservaWeb(String empresaId, String reservaId) =>
      _firestore
          .collection('empresas').doc(empresaId)
          .collection('reservas').doc(reservaId)
          .update({
            'estado': 'cancelada', // formato único (minúsculas)
            'fecha_modificacion': FieldValue.serverTimestamp(),
          });

  Future<void> eliminarReservaWeb(String empresaId, String reservaId) =>
      _firestore
          .collection('empresas').doc(empresaId)
          .collection('reservas').doc(reservaId)
          .delete();

  /// Elimina en lote reservas que cumplan fecha <= [hasta] y opcionalmente [estado].
  /// [estado] null = todas. Devuelve el número de documentos borrados.
  Future<int> eliminarReservasBulk({
    required String empresaId,
    required DateTime desde,
    required DateTime hasta,
    String? estado, // null = todas
  }) async {
    var query = _firestore
        .collection('empresas').doc(empresaId)
        .collection('reservas')
        .where('fecha_hora', isGreaterThanOrEqualTo: Timestamp.fromDate(desde))
        .where('fecha_hora', isLessThanOrEqualTo: Timestamp.fromDate(
            DateTime(hasta.year, hasta.month, hasta.day, 23, 59, 59)));

    final snap = await query.get();
    final batch = _firestore.batch();
    int count = 0;
    for (final doc in snap.docs) {
      final estadoDoc = (doc.data()['estado'] as String? ?? '').toUpperCase();
      if (estado == null || estadoDoc == estado.toUpperCase()) {
        batch.delete(doc.reference);
        count++;
      }
    }
    if (count > 0) await batch.commit();
    return count;
  }
}
