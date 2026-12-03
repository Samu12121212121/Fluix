import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:app_links/app_links.dart';
import 'features/registro/pantallas/pantalla_registro_invitacion.dart';
import 'features/reservas_publicas/pantalla_reserva_publica.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'core/layout/fluix_module_actions.dart';
import 'core/navigation/app_navigator.dart';
import 'core/providers/app_config_provider.dart';
import 'core/utils/app_settings.dart';
import 'features/tpv/providers/mesa_theme_provider.dart';
import 'core/utils/admin_initializer.dart';
import 'features/autenticacion/pantallas/pantalla_login.dart';
import 'features/dashboard/pantallas/pantalla_dashboard.dart';
import 'features/explorar_negocios/pantallas/pantalla_explorar.dart';
import 'features/onboarding/pantallas/pantalla_onboarding.dart';
import 'features/suscripcion/pantallas/pantalla_suscripcion_vencida.dart';
import 'firebase_options.dart';
import 'services/auth/sesion_service.dart';
import 'services/auth/token_refresh_service.dart';
import 'services/facturacion_service.dart';

Future<void> main() async {
  if (!kDebugMode) debugPrint = (String? message, {int? wrapWidth}) {};

  WidgetsFlutterBinding.ensureInitialized();

  // En Windows los errores async no capturados matan el proceso.
  // Firebase/Firestore los lanza desde threads nativos → los capturamos aquí.
  if (defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.linux ||
      defaultTargetPlatform == TargetPlatform.macOS) {
    PlatformDispatcher.instance.onError = (error, stack) {
      debugPrint('⚠️ Error no manejado (desktop): $error');
      return true; // nunca cerrar la app en desktop
    };
  }

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (e) {
    // Firebase falló (ej. DLL faltante, red no disponible).
    // Mostrar pantalla de error en lugar de cerrar silenciosamente.
    runApp(_AppError('Error al inicializar Firebase:\n$e'));
    return;
  }

  // ── Crashlytics — solo en móvil release (no en Web ni Desktop) ────────────
  if (!kIsWeb &&
      !kDebugMode &&
      defaultTargetPlatform != TargetPlatform.windows &&
      defaultTargetPlatform != TargetPlatform.linux &&
      defaultTargetPlatform != TargetPlatform.macOS) {
    await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(true);

    // Captura errores de Flutter (widgets, renders, etc.)
    FlutterError.onError = FirebaseCrashlytics.instance.recordFlutterFatalError;

    // Captura errores async no capturados (Dart isolate principal)
    PlatformDispatcher.instance.onError = (error, stack) {
      FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
      return true;
    };
  } else if (!kIsWeb &&
      defaultTargetPlatform != TargetPlatform.windows &&
      defaultTargetPlatform != TargetPlatform.linux &&
      defaultTargetPlatform != TargetPlatform.macOS) {
    // En debug móvil: deshabilitar envío a Crashlytics (desktop no tiene el plugin)
    await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(false);
  }

  await _configurarFirestore();
  await AppSettings.init();

  if (!kIsWeb && !kDebugMode) {
    await FirebaseAppCheck.instance.activate(
      providerAndroid: const AndroidPlayIntegrityProvider(),
      providerApple: const AppleDeviceCheckProvider(),
      providerWindows: const WindowsDebugProvider(),
    );
  }

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AppConfigProvider()..inicializar()),
        ChangeNotifierProvider(create: (_) => MesaThemeProvider()..cargarTema()),
        ChangeNotifierProvider(create: (_) => FluixModuleActionsNotifier()),
      ],
      child: const FluixCrmApp(),
    ),
  );
}

/// Configura Firestore con ajustes específicos por plataforma.
/// 
/// - **Windows/Desktop**: Caché limitada (100MB) + limpieza al inicio
///   → Previene crashes de platform channels y crecimiento ilimitado de disco
/// 
/// - **Mobile (Android/iOS)**: Caché ilimitada
///   → Aprovecha persistencia nativa optimizada del SDK
/// 
/// - **Web**: Sin persistencia
///   → No soportado en navegadores
Future<void> _configurarFirestore() async {
  if (kIsWeb) {
    // ── WEB: Sin persistencia (no soportado) ──────────────────────────
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: false,
    );
    debugPrint('🌐 Firestore configurado para Web (sin persistencia)');
    
  } else if (defaultTargetPlatform == TargetPlatform.windows ||
             defaultTargetPlatform == TargetPlatform.linux ||
             defaultTargetPlatform == TargetPlatform.macOS) {
    // ── DESKTOP: Caché limitada + limpieza preventiva ─────────────────
    
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
      cacheSizeBytes: 100 * 1024 * 1024, // 100MB máximo
    );
    
    // Limpiar caché al iniciar app (previene acumulación)
    // Timeout de 3s: en máquinas nuevas clearPersistence puede colgar
    try {
      await FirebaseFirestore.instance.clearPersistence()
          .timeout(const Duration(seconds: 3), onTimeout: () {});
      debugPrint('✅ Caché Firestore limpiada (Windows)');
    } catch (e) {
      debugPrint('ℹ️ No se pudo limpiar caché (app activa): $e');
    }
    
    debugPrint('💻 Firestore configurado para Desktop (caché 100MB)');
    
  } else {
    // ── MOBILE: Caché ilimitada (óptimo para iOS/Android) ─────────────
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
      cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
    );
    debugPrint('📱 Firestore configurado para Mobile (caché ilimitada)');
  }
}

class FluixCrmApp extends StatefulWidget {
  const FluixCrmApp({super.key});

  @override
  State<FluixCrmApp> createState() => _FluixCrmAppState();
}

class _FluixCrmAppState extends State<FluixCrmApp>
    with WidgetsBindingObserver {
  late final AppLinks _appLinks;
  StreamSubscription<Uri>? _linkSubscription;

  // En desktop, esperamos hasta 4 s a que authStateChanges() confirme la sesión
  // antes de mostrar la pantalla de login. Pasado ese tiempo, _authSettled = true
  // y si el stream sigue en null se muestra login igualmente.
  bool _authSettled = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initDeepLinks();
    // No bloquea el arranque: se lanza tras el primer frame
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _intentarInicializarAdmin();
    });
    // En desktop: dar 4 s para que Firebase Auth valide el token almacenado
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.windows ||
         defaultTargetPlatform == TargetPlatform.macOS ||
         defaultTargetPlatform == TargetPlatform.linux)) {
      _authSettled = false;
      Future.delayed(const Duration(seconds: 8), () {
        if (mounted) setState(() => _authSettled = true);
      });
    }
  }

  // ── Deep Links ──────────────────────────────────────────────────────────────

  Future<void> _initDeepLinks() async {
    _appLinks = AppLinks();

    // Manejar deep link cuando la app estaba cerrada
    try {
      final initialUri = await _appLinks.getInitialLink();
      if (initialUri != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _handleDeepLink(initialUri);
        });
      }
    } catch (e) {
      debugPrint('⚠️ Error leyendo initial deep link: $e');
    }

    // Escuchar deep links en background/foreground
    _linkSubscription = _appLinks.uriLinkStream.listen(
      _handleDeepLink,
      onError: (e) => debugPrint('⚠️ Error en deep link stream: $e'),
    );
  }

  void _handleDeepLink(Uri uri) {
    debugPrint('🔗 Deep link recibido: $uri');
    if (uri.scheme != 'fluixcrm') return;

    final nav = AppNavigator.key.currentState;
    if (nav == null) return;

    if (uri.host == 'invite') {
      final token = uri.queryParameters['token'];
      if (token != null && token.isNotEmpty) {
        nav.push(
          MaterialPageRoute(
            builder: (_) => PantallaRegistroInvitacion(token: token),
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _linkSubscription?.cancel();
    SesionService().detener();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
        SesionService().registrarPausa();
        break;
      case AppLifecycleState.inactive:
        // No registrar pausa en inactive: en iOS se dispara con gestos del sistema
        // (centro de control, bandeja de notificaciones, llamadas…) y provocaría
        // falsos positivos al volver de background.
        break;
      case AppLifecycleState.resumed:
        SesionService().manejarResumen();
        break;
      default:
        break;
    }
  }

  void _onSesionExpirada() {
    AppNavigator.irALogin();
  }

  @override
  Widget build(BuildContext context) {
    // Ruta pública /reservar/{empresaId} — sin autenticación (solo web)
    if (kIsWeb) {
      final segments = Uri.base.pathSegments;
      if (segments.length >= 2 && segments[0] == 'reservar') {
        return MaterialApp(
          title: 'Reservar',
          debugShowCheckedModeBanner: false,
          locale: const Locale('es', 'ES'),
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('es', 'ES'), Locale('en', 'US')],
          theme: ThemeData(colorSchemeSeed: Colors.blue, useMaterial3: true),
          home: PantallaReservaPublica(empresaId: segments[1]),
        );
      }
    }

    return Consumer<AppConfigProvider>(
      builder: (context, config, _) => GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () {
          // Cerrar teclado al tocar fuera de cualquier campo — aplica en toda la app
          FocusManager.instance.primaryFocus?.unfocus();
          SesionService().registrarActividad();
        },
        onPanDown: (_) => SesionService().registrarActividad(),
        child: MaterialApp(
          // En las vistas previas, la versión aparece en el título de la pestaña.
          title: const String.fromEnvironment('FLUIX_BUILD').isEmpty
              ? 'Fluix CRM'
              : 'Fluix CRM · ${const String.fromEnvironment('FLUIX_BUILD')}',
          debugShowCheckedModeBanner: false,
          navigatorKey: AppNavigator.key,
          theme: config.temaClaro,
          darkTheme: config.temaOscuro,
          themeMode: config.themeMode,
          scrollBehavior: const _FluixScrollBehavior(),
          locale: const Locale('es', 'ES'),
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [
            Locale('es', 'ES'),
            Locale('en', 'US'),
          ],
          // Dismiss teclado al tocar fuera de campos (cubre dialogs y bottom sheets)
          // y al hacer scroll en cualquier parte de la app.
          builder: (context, child) => GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
            child: NotificationListener<ScrollUpdateNotification>(
              onNotification: (n) {
                if (n.dragDetails != null) {
                  FocusManager.instance.primaryFocus?.unfocus();
                }
                return false;
              },
              child: child!,
            ),
          ),
          routes: {
            '/login': (_) => const PantallaLogin(),
          },
          home: StreamBuilder<User?>(
            stream: FirebaseAuth.instance.authStateChanges()
                .distinct((a, b) => a?.uid == b?.uid),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const PantallaCarga();
              }
              if (snapshot.hasData) {
                SesionService().iniciar(
                  onSesionExpirada: _onSesionExpirada,
                );
                return const _PantallaRuta();
              }
              // En desktop, authStateChanges() puede emitir null brevemente
              // mientras el SDK valida el token almacenado contra el servidor.
              // Esperamos hasta que _authSettled sea true (máx. 4 s) antes de
              // mostrar la pantalla de login, para evitar el doble inicio de sesión.
              if (!_authSettled && FirebaseAuth.instance.currentUser != null) {
                return const PantallaCarga();
              }
              // Sin sesión → detener el servicio
              TokenRefreshService().detener();
              SesionService().detener();
              return const PantallaLogin();
            },
          ),
        ),
      ),
    );
  }
}

class PantallaCarga extends StatelessWidget {
  const PantallaCarga({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0D47A1),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.2),
                borderRadius: BorderRadius.circular(60),
              ),
              child: const Icon(
                Icons.business_center_rounded,
                size: 60,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 32),
            const Text(
              'Fluix CRM',
              style: TextStyle(
                fontSize: 32,
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Cargando...',
              style: TextStyle(
                fontSize: 18,
                color: Colors.white.withOpacity(0.8),
              ),
            ),
            const SizedBox(height: 32),
            const CircularProgressIndicator(
              color: Colors.white,
              strokeWidth: 3,
            ),
          ],
        ),
      ),
    );
  }
}

/// Decide si mostrar onboarding, pantalla de suscripción vencida o dashboard
/// según el estado de Firestore.
class _PantallaRuta extends StatefulWidget {
  const _PantallaRuta();

  @override
  State<_PantallaRuta> createState() => _PantallaRutaState();
}

class _PantallaRutaState extends State<_PantallaRuta> {
  Future<DocumentSnapshot>? _futureUsuario;
  Future<DocumentSnapshot>? _futureEmpresa;
  Future<DocumentSnapshot>? _futureSuscripcion;

  String? _uid;
  String? _empresaId;

  @override
  void initState() {
    super.initState();
    _uid = FirebaseAuth.instance.currentUser?.uid;
    if (_uid != null) {
      _futureUsuario = FirebaseFirestore.instance
          .collection('usuarios')
          .doc(_uid)
          .get();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_uid == null) return const PantallaLogin();
    if (_futureUsuario == null) return const PantallaCarga();

    return FutureBuilder<DocumentSnapshot>(
      future: _futureUsuario,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const PantallaCarga();
        }

        final userData = snap.data?.data() as Map<String, dynamic>?;

        // Sin documento de usuario aún (race condition post-registro) o clienteFinal → Explorar
        if (userData == null) return const PantallaExplorar();

        final rolString = userData['rol'] as String?;
        if (rolString == 'clienteFinal') return const PantallaExplorar();

        final empresaId = userData['empresa_id'] as String?;

        // Sin empresa → Explorar (testers y cuentas nuevas sin empresa asignada)
        if (empresaId == null || empresaId.isEmpty) return const PantallaExplorar();

        if (_empresaId != empresaId || _futureEmpresa == null) {
          _empresaId = empresaId;
          // Detectar expirados en background al arrancar (no bloquea la UI)
          FacturacionService().detectarYMarcarPresupuestosExpirados(empresaId).ignore();
          FacturacionService().detectarYMarcarVencidas(empresaId).ignore();
          _futureEmpresa = FirebaseFirestore.instance
              .collection('empresas')
              .doc(empresaId)
              .get();
          _futureSuscripcion = FirebaseFirestore.instance
              .collection('empresas')
              .doc(empresaId)
              .collection('suscripcion')
              .doc('actual')
              .get();
        }

        return FutureBuilder<DocumentSnapshot>(
          future: _futureEmpresa,
          builder: (context, snapEmpresa) {
            if (snapEmpresa.connectionState == ConnectionState.waiting) {
              return const PantallaCarga();
            }

            final empresaData =
            snapEmpresa.data?.data() as Map<String, dynamic>?;
            final onboardingCompletado =
                empresaData?['onboarding_completado'] as bool? ?? false;

            if (!onboardingCompletado) {
              return PantallaOnboarding(empresaId: empresaId);
            }

            return FutureBuilder<DocumentSnapshot>(
              future: _futureSuscripcion,
              builder: (context, snapSuscripcion) {
                if (snapSuscripcion.connectionState ==
                    ConnectionState.waiting) {
                  return const PantallaCarga();
                }

                if (!snapSuscripcion.hasData ||
                    !snapSuscripcion.data!.exists) {
                  return const PantallaDashboard();
                }

                final suscData =
                snapSuscripcion.data!.data() as Map<String, dynamic>;
                final estado = suscData['estado'] as String? ?? 'ACTIVA';
                final fechaFinTs = suscData['fecha_fin'] as Timestamp?;
                final fechaFin = fechaFinTs?.toDate();

                bool estaVencida =
                    estado == 'VENCIDA' || estado == 'SUSPENDIDA';

                if (!estaVencida &&
                    fechaFin != null &&
                    estado == 'ACTIVA') {
                  final diasDespues =
                      DateTime.now().difference(fechaFin).inDays;
                  if (diasDespues > 7) estaVencida = true;
                }

                if (estaVencida) {
                  return PantallaSuscripcionVencida(
                    empresaId: empresaId,
                    estado: estado,
                    fechaFin: fechaFin,
                    // Quien paga es quien dirige la empresa (admin), o el propietario de Fluix
                    esPropietario: const ['admin', 'propietario'].contains(userData?['rol'] as String?),
                  );
                }

                return const PantallaDashboard();
              },
            );
          },
        );
      },
    );
  }
}

/// Se ejecuta en background para no bloquear el arranque de la app.
void _intentarInicializarAdmin() {
  Future(() async {
    try {
      await AdminInitializer.crearUsuarioAdmin();
      await AdminInitializer.actualizarModulos();
    } catch (e) {
      // ignore: avoid_print
      print('ℹ️ AdminInitializer no ejecutado: $e');
    }
  });
}

/// Pantalla de error de arranque — muestra el mensaje en lugar de cerrar
class _AppError extends StatelessWidget {
  final String mensaje;
  const _AppError(this.mensaje);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: const Color(0xFF0D1117),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline, color: Color(0xFFEF4444), size: 56),
                const SizedBox(height: 20),
                const Text('No se pudo iniciar Fluix CRM',
                    style: TextStyle(color: Colors.white, fontSize: 20,
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                SelectableText(mensaje,
                    style: const TextStyle(color: Color(0xFF94A3B8),
                        fontSize: 13, fontFamily: 'monospace'),
                    textAlign: TextAlign.center),
                const SizedBox(height: 24),
                const Text(
                  'Posible causa: falta el instalador\n'
                  'Visual C++ Redistributable (vc_redist.x64.exe)',
                  style: TextStyle(color: Color(0xFFFBBF24), fontSize: 13),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// Scroll behavior que elimina el glow de overscroll en Android (iOS ya usa bouncing)
class _FluixScrollBehavior extends ScrollBehavior {
  const _FluixScrollBehavior();

  @override
  Widget buildOverscrollIndicator(
          BuildContext context, Widget child, ScrollableDetails details) =>
      child;
}