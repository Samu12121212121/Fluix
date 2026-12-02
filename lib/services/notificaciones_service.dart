import 'dart:convert';
import 'dart:io';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../core/navigation/app_navigator.dart';
import '../features/fichajes/pantallas/pantalla_alerta_despacho.dart';
import 'sonido_notificacion_service.dart';
import 'notificaciones_windows_service.dart';

/// Handler global para mensajes en background (debe ser función top-level).
/// Solo se invoca para mensajes data-only; los mensajes con campo notification
/// los muestra Android directamente sin pasar por aquí.
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // No inicializar Firebase aquí — ya está inicializado por el isolate principal.
  print('🔔 FCM background: ${message.notification?.title ?? message.data['tipo']}');
}

/// Devuelve true si la plataforma actual NO soporta Firebase Messaging.
/// Windows, Linux y macOS (desktop) no tienen implementación nativa de FCM.
bool get _plataformaNoSoportaFCM =>
    !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.windows ||
            defaultTargetPlatform == TargetPlatform.linux ||
            defaultTargetPlatform == TargetPlatform.macOS);

/// Servicio de notificaciones push con Firebase Cloud Messaging
class NotificacionesService {
  static final NotificacionesService _instance = NotificacionesService._internal();
  factory NotificacionesService() => _instance;
  NotificacionesService._internal();

  final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _localNotifications =
  FlutterLocalNotificationsPlugin();
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Stream para eventos de navegación
  final StreamController<Map<String, dynamic>> _tapStreamCtrl =
  StreamController.broadcast();
  Stream<Map<String, dynamic>> get onTap => _tapStreamCtrl.stream;

  bool _inicializado = false;

  // Canal Android para notificaciones
  static const AndroidNotificationChannel _canal = AndroidNotificationChannel(
    'fluixcrm_canal_principal',
    'Fluix CRM',
    description: 'Notificaciones de reservas, pedidos y alertas del negocio',
    importance: Importance.max,
    playSound: true,
    enableVibration: true,
    showBadge: true,
  );

  static const AndroidNotificationChannel _canalResenasNegativas =
  AndroidNotificationChannel(
    'fluixcrm_resenas_negativas',
    'Alertas de reseñas negativas',
    description: 'Alertas urgentes cuando recibes reseñas de 1, 2 o 3 estrellas',
    importance: Importance.max,
    playSound: true,
    enableVibration: true,
  );

  static const AndroidNotificationChannel _canalFiscal =
  AndroidNotificationChannel(
    'fluixcrm_fiscal',
    'Alertas Fiscales',
    description: 'Alertas de certificados digitales, vencimientos y avisos de la AEAT',
    importance: Importance.max,
    playSound: true,
    enableVibration: true,
  );

  // Canal dedicado para alertas de despacho — máxima prioridad, full-screen intent
  static const AndroidNotificationChannel _canalDespacho =
  AndroidNotificationChannel(
    'sysday_despacho',
    'Alertas de Despacho',
    description: 'Avisos de despacho urgente para operarios de ambulancias',
    importance: Importance.max,
    playSound: true,
    enableVibration: true,
    showBadge: true,
  );

  /// Inicializar el servicio completo de notificaciones
  Future<void> inicializar() async {
    if (_inicializado) return;

    // FCM no disponible en Windows/Linux/macOS — salir sin error
    if (_plataformaNoSoportaFCM) {
      _inicializado = true;
      print('ℹ️ NotificacionesService: FCM no disponible en esta plataforma, se omite.');
      return;
    }

    // Registrar handler de background
    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

    // Solicitar permisos
    await _solicitarPermisos();

    // Configurar notificaciones locales
    await _configurarNotificacionesLocales();

    final androidPlugin = _localNotifications
        .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();

    await androidPlugin?.createNotificationChannel(_canal);
    await androidPlugin?.createNotificationChannel(_canalResenasNegativas);
    await androidPlugin?.createNotificationChannel(_canalFiscal);
    await androidPlugin?.createNotificationChannel(_canalDespacho);

    // Android 14+: solicitar permiso para mostrar pantalla completa sobre lock screen
    // Necesario para alertas de despacho que aparezcan aunque la pantalla esté bloqueada
    await androidPlugin?.requestFullScreenIntentPermission();

    // Escuchar mensajes en primer plano
    FirebaseMessaging.onMessage.listen(_manejarMensajePrimerPlano);

    // Escuchar tap en notificación con app en background
    FirebaseMessaging.onMessageOpenedApp.listen(_manejarTapNotificacion);

    // App abierta desde notificación con app CERRADA (terminated state)
    final initialMessage = await _messaging.getInitialMessage();
    if (initialMessage != null) {
      // Pequeño delay para que el árbol de widgets esté listo
      Future.delayed(const Duration(milliseconds: 500), () {
        _procesarPayload(jsonEncode(initialMessage.data));
      });
    }

    // Guardar token del dispositivo en Firestore
    await _guardarTokenDispositivo();

    // Escuchar renovación del token
    _messaging.onTokenRefresh.listen((token) async {
      print('🔄 Token FCM renovado, actualizando Firestore...');
      await _actualizarTokenEnFirestore(token);
    });

    _inicializado = true;
    print('✅ Servicio de notificaciones inicializado');
  }

  Future<void> _solicitarPermisos() async {
    if (_plataformaNoSoportaFCM) return;
    final settings = await _messaging.requestPermission(
      alert: true,
      announcement: false,
      badge: true,
      carPlay: false,
      criticalAlert: false,
      provisional: false,
      sound: true,
    );
    print('📱 Permisos notificaciones: ${settings.authorizationStatus}');
  }

  Future<void> _configurarNotificacionesLocales() async {
    if (_plataformaNoSoportaFCM) return;
    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );
    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );
    await _localNotifications.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (details) {
        print('🔔 Tap en notificación local: ${details.payload}');
        _procesarPayload(details.payload);
      },
    );
  }

  void _manejarMensajePrimerPlano(RemoteMessage message) {
    if (_plataformaNoSoportaFCM) return;
    print('🔔 Notificación en primer plano: ${message.notification?.title}');
    final notif = message.notification;
    if (notif == null) return;

    final esDespacho = (message.data['tipo'] as String?) == 'alerta_despacho';
    final canal = esDespacho ? _canalDespacho : _canal;

    _localNotifications.show(
      message.hashCode,
      notif.title,
      notif.body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          canal.id,
          canal.name,
          channelDescription: canal.description,
          importance: Importance.max,
          priority: Priority.max,
          icon: '@mipmap/ic_launcher',
          color: esDespacho ? const Color(0xFFDC2626) : const Color(0xFF0D47A1),
          playSound: true,
          enableVibration: true,
          enableLights: true,
          fullScreenIntent: true,
          visibility: NotificationVisibility.public,
          styleInformation: BigTextStyleInformation(
            notif.body ?? '',
            htmlFormatBigText: false,
            contentTitle: notif.title,
          ),
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
          interruptionLevel: InterruptionLevel.active,
        ),
      ),
      payload: jsonEncode(message.data),
    );

    final tipoStr = message.data['tipo'] as String? ?? 'general';
    final tipo = TipoNotificacionExt.fromId(tipoStr);
    SonidoNotificacionService().reproducirParaTipo(tipo);
  }

  void _manejarTapNotificacion(RemoteMessage message) {
    if (_plataformaNoSoportaFCM) return;
    print('🔔 Usuario tocó notificación: ${message.data}');
    _procesarPayload(jsonEncode(message.data));
    _tapStreamCtrl.add(message.data);
  }

  void _procesarPayload(String? payload) {
    if (payload == null) return;
    try {
      final data = jsonDecode(payload) as Map<String, dynamic>;
      final tipo = data['tipo'] as String?;
      print('🔔 Procesando notificación tipo: $tipo, data: $data');

      // ── Alerta de despacho — abre pantalla full-screen ───────────────────
      if (tipo == 'alerta_despacho') {
        final empresaId = data['empresa_id'] as String?;
        final alertaId  = data['alerta_id']  as String?;
        if (empresaId != null && alertaId != null) {
          AppNavigator.key.currentState?.push(MaterialPageRoute(
            fullscreenDialog: true,
            builder: (_) => PantallaAlertaDespacho(
              empresaId: empresaId,
              alertaId:  alertaId,
            ),
          ));
          return;
        }
      }

      _tapStreamCtrl.add(data);
    } catch (e) {
      print('❌ Error procesando payload: $e');
    }
  }

  Future<void> _guardarTokenDispositivo() async {
    if (_plataformaNoSoportaFCM) return;
    try {
      final token = await _messaging.getToken()
          .timeout(const Duration(seconds: 5), onTimeout: () => null);
      if (token == null) return;
      print('📱 Token FCM: $token');
      await _actualizarTokenEnFirestore(token);
    } catch (e) {
      print('❌ Error obteniendo token FCM: $e');
    }
  }

  Future<void> _actualizarTokenEnFirestore(String token) async {
    if (_plataformaNoSoportaFCM) return;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      print('⚠️ No hay usuario autenticado para guardar token FCM');
      return;
    }

    try {
      await _firestore.collection('usuarios').doc(uid).set({
        'token_dispositivo': token,
        'token_actualizado': FieldValue.serverTimestamp(),
        'plataforma': _obtenerPlataforma(),
      }, SetOptions(merge: true))
          .timeout(const Duration(seconds: 5), onTimeout: () {});
      print('✅ Token FCM guardado en usuarios/$uid');
    } catch (e) {
      print('❌ Error guardando token en usuarios/$uid: $e');
    }

    try {
      final userDoc = await _firestore.collection('usuarios').doc(uid).get()
          .timeout(const Duration(seconds: 5), onTimeout: () => throw TimeoutException('getUser'));
      final empresaId = userDoc.data()?['empresa_id'] as String?;
      if (empresaId != null && empresaId.isNotEmpty) {
        await _firestore
            .collection('empresas')
            .doc(empresaId)
            .collection('dispositivos')
            .doc(uid)
            .set({
          'token': token,
          'uid_usuario': uid,
          'plataforma': _obtenerPlataforma(),
          'ultima_actualizacion': FieldValue.serverTimestamp(),
          'activo': true,
        }, SetOptions(merge: true))
            .timeout(const Duration(seconds: 5), onTimeout: () {});
        print('✅ Token FCM guardado en empresas/$empresaId/dispositivos/$uid');
      } else {
        print('⚠️ Usuario $uid no tiene empresa_id asignado');
      }
    } catch (e) {
      print('❌ Error guardando token en dispositivos: $e');
    }
  }

  String _obtenerPlataforma() {
    try {
      if (Platform.isAndroid) return 'android';
      if (Platform.isIOS) return 'ios';
      return 'unknown';
    } catch (e) {
      return 'unknown';
    }
  }

  /// Suscribirse a un topic (para notificaciones por empresa)
  Future<void> suscribirseATopic(String empresaId) async {
    if (_plataformaNoSoportaFCM) return;
    try {
      await _messaging.subscribeToTopic('empresa_$empresaId');
      print('✅ Suscrito al topic: empresa_$empresaId');
    } catch (e) {
      print('❌ Error suscribiéndose al topic: $e');
    }
  }

  Future<void> guardarTokenTrasLogin() async {
    if (_plataformaNoSoportaFCM) return;
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return;
      final token = await _messaging.getToken()
          .timeout(const Duration(seconds: 5), onTimeout: () => null);
      if (token == null) return;
      print('📱 Guardando token FCM tras login para UID: $uid');
      await _actualizarTokenEnFirestore(token);
    } catch (e) {
      print('❌ Error guardando token tras login: $e');
    }
  }

  Future<void> desuscribirseDeTop(String empresaId) async {
    if (_plataformaNoSoportaFCM) return;
    await _messaging.unsubscribeFromTopic('empresa_$empresaId');
  }

  Future<void> eliminarTokenDeEmpresa(String empresaId) async {
    try {
      if (!kIsWeb && Platform.isWindows) {
        NotificacionesWindowsService().detener();
        NotificacionesWindowsService().limpiarCache();
      }

      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return;

      // Timeout de 3s: en Android, firestore.set espera confirmación del
      // servidor; sin red devuelve inmediatamente gracias al timeout.
      await _firestore
          .collection('empresas')
          .doc(empresaId)
          .collection('dispositivos')
          .doc(uid)
          .set({'activo': false}, SetOptions(merge: true))
          .timeout(const Duration(seconds: 3), onTimeout: () {});

      await _firestore.collection('usuarios').doc(uid).set(
        {'token_dispositivo': FieldValue.delete()},
        SetOptions(merge: true),
      ).timeout(const Duration(seconds: 3), onTimeout: () {});

      print('✅ Token FCM eliminado de empresas/$empresaId/dispositivos/$uid');
    } catch (e) {
      print('❌ Error eliminando token de empresa: $e');
    }
  }

  Future<void> guardarTokenConEmpresa(String empresaId) async {
    if (_plataformaNoSoportaFCM) return;
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return;

      final token = await _messaging.getToken();
      if (token == null) return;

      await _firestore.collection('usuarios').doc(uid).set({
        'token_dispositivo': token,
        'token_actualizado': FieldValue.serverTimestamp(),
        'plataforma': _obtenerPlataforma(),
      }, SetOptions(merge: true));

      await _firestore
          .collection('empresas')
          .doc(empresaId)
          .collection('dispositivos')
          .doc(uid)
          .set({
        'token': token,
        'uid_usuario': uid,
        'plataforma': _obtenerPlataforma(),
        'ultima_actualizacion': FieldValue.serverTimestamp(),
        'activo': true,
      }, SetOptions(merge: true));
      print('✅ Token FCM guardado en empresas/$empresaId/dispositivos/$uid (explícito)');
    } catch (e) {
      print('❌ Error en guardarTokenConEmpresa: $e');
    }
  }

  Future<String?> obtenerToken() async {
    if (_plataformaNoSoportaFCM) return null;
    return await _messaging.getToken();
  }

  Future<void> refrescarToken() async {
    if (_plataformaNoSoportaFCM) return;
    try {
      await _messaging.deleteToken();
      final nuevoToken = await _messaging.getToken();
      if (nuevoToken != null) {
        print('🔄 Token FCM refrescado manualmente');
        await _actualizarTokenEnFirestore(nuevoToken);
      }
    } catch (e) {
      print('❌ Error refrescando token FCM: $e');
    }
  }

  // ── NOTIFICACIONES LOCALES MANUALES ──────────────────────────────────────

  Future<void> notificarNuevaReserva({
    required String clienteNombre,
    required String servicio,
    required String fecha,
    required String empresaId,
  }) async {
    if (_plataformaNoSoportaFCM) return;
    await _localNotifications.show(
      DateTime.now().millisecondsSinceEpoch ~/ 1000,
      '📅 Nueva Reserva',
      '$clienteNombre — $servicio el $fecha',
      _detallesNotificacion(),
      payload: jsonEncode({'tipo': 'nueva_reserva', 'empresa_id': empresaId}),
    );
  }

  Future<void> notificarNuevaValoracion({
    required String clienteNombre,
    required int estrellas,
    required String empresaId,
  }) async {
    if (_plataformaNoSoportaFCM) return;
    await _localNotifications.show(
      DateTime.now().millisecondsSinceEpoch ~/ 1000,
      '⭐ Nueva Valoración',
      '$clienteNombre te ha dejado $estrellas estrellas',
      _detallesNotificacion(),
      payload: jsonEncode({'tipo': 'nueva_valoracion', 'empresa_id': empresaId}),
    );
  }

  Future<void> notificarNuevoPedido({
    required String clienteNombre,
    required double total,
    required String empresaId,
  }) async {
    if (_plataformaNoSoportaFCM) return;
    await _localNotifications.show(
      DateTime.now().millisecondsSinceEpoch ~/ 1000,
      '🛒 Nuevo Pedido',
      '$clienteNombre — €${total.toStringAsFixed(2)}',
      _detallesNotificacion(),
      payload: jsonEncode({'tipo': 'nuevo_pedido', 'empresa_id': empresaId}),
    );
  }

  Future<void> notificarSuscripcionPorVencer({
    required int diasRestantes,
    required String empresaId,
  }) async {
    if (_plataformaNoSoportaFCM) return;
    await _localNotifications.show(
      DateTime.now().millisecondsSinceEpoch ~/ 1000,
      '⚠️ Suscripción por Vencer',
      'Tu suscripción vence en $diasRestantes días. Renueva para continuar.',
      _detallesNotificacion(importante: true),
      payload: jsonEncode({
        'tipo': 'suscripcion_por_vencer',
        'empresa_id': empresaId,
        'dias_restantes': diasRestantes,
      }),
    );
  }

  // ── RECORDATORIOS DE TAREAS ──────────────────────────────────────────────

  // Mapa de timers activos por tareaId — permite cancelar si se edita la tarea
  final Map<String, Timer> _recordatorioTimers = {};

  /// Programa (o reprograma) un recordatorio local para una tarea.
  /// Funciona mientras la app está en memoria.
  /// Para recordatorios offline se requiere timezone + zonedSchedule (v2).
  void programarRecordatorioTarea({
    required String tareaId,
    required String titulo,
    required DateTime? fechaLimite,
    required String tipoRecordatorio, // 'ninguno'|'alDia'|'unDiaAntes'|'unaHoraAntes'|'personalizado'
    DateTime? fechaPersonalizada,
  }) {
    // Cancelar timer previo si existía
    _recordatorioTimers[tareaId]?.cancel();
    _recordatorioTimers.remove(tareaId);

    if (tipoRecordatorio == 'ninguno' || fechaLimite == null) return;

    DateTime? cuando;
    switch (tipoRecordatorio) {
      case 'alDia':
        cuando = DateTime(fechaLimite.year, fechaLimite.month, fechaLimite.day, 9, 0);
        break;
      case 'unDiaAntes':
        final dia = fechaLimite.subtract(const Duration(days: 1));
        cuando = DateTime(dia.year, dia.month, dia.day, 9, 0);
        break;
      case 'unaHoraAntes':
        cuando = fechaLimite.subtract(const Duration(hours: 1));
        break;
      case 'personalizado':
        cuando = fechaPersonalizada;
        break;
    }

    if (cuando == null) return;
    final delay = cuando.difference(DateTime.now());
    if (delay.isNegative) return; // ya pasó

    _recordatorioTimers[tareaId] = Timer(delay, () {
      _recordatorioTimers.remove(tareaId);
      if (!_inicializado) return;
      _localNotifications.show(
        tareaId.hashCode.abs() % 100000,
        '⏰ Recordatorio de tarea',
        titulo,
        _detallesNotificacion(importante: true),
        payload: jsonEncode({'tipo': 'recordatorio_tarea', 'tarea_id': tareaId}),
      );
    });
  }

  /// Cancela el recordatorio de una tarea (al completarla o eliminarla).
  void cancelarRecordatorioTarea(String tareaId) {
    _recordatorioTimers[tareaId]?.cancel();
    _recordatorioTimers.remove(tareaId);
  }

  NotificationDetails _detallesNotificacion({bool importante = false}) {
    return NotificationDetails(
      android: AndroidNotificationDetails(
        _canal.id,
        _canal.name,
        channelDescription: _canal.description,
        importance: importante ? Importance.max : Importance.high,
        priority: importante ? Priority.max : Priority.high,
        icon: '@mipmap/ic_launcher',
        color: const Color(0xFF0D47A1),
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
        interruptionLevel: importante
            ? InterruptionLevel.timeSensitive
            : InterruptionLevel.active,
      ),
    );
  }
}