import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:planeag_flutter/services/suscripcion_service.dart';
import 'package:planeag_flutter/features/multisede/servicios/multisede_service.dart';

// ═══════════════════════════════════════════════════════════════════════════════
// SISTEMA DE ROLES Y PERMISOS — Fluix CRM
// ═══════════════════════════════════════════════════════════════════════════════

/// Roles disponibles en la app
///
/// * propietario: el dueño de Fluix (cuenta de plataforma). Solo hay uno: lo
///   ve y lo puede todo, elige cualquier TPV y cambia de vista para probar.
///   Un documento con `rol: propietario` sin `es_plataforma_admin` se trata
///   como admin (cuentas de clientes creadas antes del cambio de roles).
/// * admin: el titular de una empresa cliente. Todos sus módulos, TPV incluido,
///   suscripción, facturación, fiscalidad y nóminas.
/// * encargado: lleva el día a día: TPV y caja, reservas, clientes, equipo
///   (fichajes, vacaciones, horarios) y tareas. Sin suscripción, facturación,
///   fiscalidad ni nóminas ajenas.
/// * staff: empleados. Módulos de trabajo diario (reservas, web, fichaje…);
///   nunca abre el TPV ni ve datos de clientes: cobra con su PIN en una
///   pantalla del TPV que abrió el encargado.
enum RolApp { propietario, admin, encargado, staff, clienteFinal, desconocido }

/// Rol que se aplica en la app: `propietario` solo para la cuenta de
/// plataforma (el dueño de Fluix); cualquier otra cuenta con ese rol es admin.
String rolEfectivo(String rol, {required bool esPlataforma}) =>
    rol == 'propietario' && !esPlataforma ? 'admin' : rol;

/// Módulos ocultos para todos salvo el propietario (aún no disponibles).
const modulosOcultosApp = {'whatsapp'};

/// Módulos que el staff no puede ver aunque se le asignen.
const modulosVetadosStaff = {'clientes', 'tpv', 'whatsapp'};

/// Datos del usuario actual en sesión
class SesionUsuario {
  final String uid;
  final String nombre;
  final String correo;
  final String empresaId;
  final RolApp rol;
  final bool activo;
  final List<String>? modulosPersonalizados;
  final bool esPropietarioPlatforma;
  /// IDs de empresas a las que este usuario (admin) puede cambiar.
  /// null o vacío = solo su empresa principal. Ignorado para propietarios (ven todas).
  final List<String> empresasIds;

  const SesionUsuario({
    required this.uid,
    required this.nombre,
    required this.correo,
    required this.empresaId,
    required this.rol,
    required this.activo,
    this.modulosPersonalizados,
    this.esPropietarioPlatforma = false,
    this.empresasIds = const [],
  });

  bool get esPropietario => rol == RolApp.propietario;
  bool get esAdmin => rol == RolApp.admin || rol == RolApp.propietario;
  bool get esEncargado => rol == RolApp.encargado;
  /// Titular, admin o encargado: quien puede abrir el TPV y llevar el equipo.
  bool get esEncargadoOSuperior => esAdmin || esEncargado;
  bool get esStaff => rol == RolApp.staff;
  bool get esClienteFinal => rol == RolApp.clienteFinal;

  bool get puedeVerFinanzas => esAdmin;
  bool get puedeGestionarEmpleados => esAdmin;
  bool get puedeConfigurarDashboard => esAdmin;
  bool get puedeGestionarServicios => esAdmin;
  bool get puedeGestionarClientes => esEncargadoOSuperior;
  bool get puedeGestionarReservas => esEncargadoOSuperior;
  bool get puedeGestionarCitas => puedeGestionarReservas;
  bool get puedeVerReservas => true;
  bool get puedeCambiarEstadoReserva => true;
  bool get puedeGestionarPedidos => esEncargadoOSuperior;
  bool get puedeCrearFacturas => esAdmin;
  bool get puedeGestionarNominas => esAdmin;
  bool get puedeVerResumenFiscal => esAdmin;
  bool get puedeEditarWeb => esAdmin;
  bool get puedeVerTareas => esEncargadoOSuperior;
  bool get puedeAsignarTareas => esEncargadoOSuperior;
  bool get puedeGestionarSuscripcion => esAdmin;
  bool get puedeUsarTpv => esEncargadoOSuperior;
  bool get puedeGestionarEquipo => esEncargadoOSuperior;
  bool get puedeVerValoraciones => true;
  bool get puedeGestionarValoraciones => esEncargadoOSuperior;

  List<String> get _modulosPorRol {
    switch (rol) {
      case RolApp.propietario:
        return [
          'propietario', 'dashboard', 'reservas', 'clientes', 'valoraciones',
          'estadisticas', 'servicios', 'pedidos', 'tpv', 'whatsapp', 'tareas',
          'empleados', 'facturacion', 'nominas', 'vacaciones', 'fichaje', 'web',
          'operaciones',
        ];
      case RolApp.admin:
        return [
          'dashboard', 'reservas', 'clientes', 'valoraciones', 'estadisticas',
          'servicios', 'pedidos', 'tpv', 'tareas', 'empleados',
          'facturacion', 'nominas', 'vacaciones', 'fichaje', 'web',
          'operaciones',
        ];
      case RolApp.encargado:
        // Igual que MODULOS_ENCARGADO() en firestore.rules.
        return [
          'dashboard', 'reservas', 'clientes', 'valoraciones', 'estadisticas',
          'servicios', 'pedidos', 'tpv', 'tareas', 'empleados', 'vacaciones',
          'fichaje', 'nominas', // nominas = «Mis nóminas» (solo las suyas)
        ];
      case RolApp.staff:
        // Sin «clientes»: los datos de clientes son solo para admin/propietario.
        return ['reservas', 'valoraciones', 'fichaje', 'empleados', 'web', 'tareas'];
      case RolApp.clienteFinal:
        return ['explorar'];
      default:
        return ['reservas'];
    }
  }

  List<String> get modulosVisibles {
    // El encargado tiene módulos fijos: no se recortan por modulos_permitidos.
    if (rol == RolApp.propietario || rol == RolApp.admin || rol == RolApp.encargado) {
      return _modulosPorRol;
    }
    if (modulosPersonalizados != null && modulosPersonalizados!.isNotEmpty) {
      // Aunque se le hubieran dado, el staff no ve Clientes ni TPV (lo
      // bloquean también las reglas) ni los módulos ocultos.
      return modulosPersonalizados!
          .where((m) => !modulosVetadosStaff.contains(m) && !modulosOcultosApp.contains(m))
          .toList();
    }
    return _modulosPorRol;
  }

  static const todosLosModulos = [
    'dashboard', 'reservas', 'clientes', 'valoraciones',
    'estadisticas', 'servicios', 'pedidos', 'tpv', 'whatsapp', 'tareas',
    'empleados', 'facturacion', 'nominas', 'vacaciones', 'fichaje', 'web',
  ];

  String get rolNombre {
    switch (rol) {
      case RolApp.propietario:  return 'Propietario';
      case RolApp.admin:        return 'Titular';
      case RolApp.encargado:    return 'Encargado';
      case RolApp.staff:        return 'Staff';
      case RolApp.clienteFinal: return 'Cliente';
      default:                  return 'Usuario';
    }
  }

  String get rolEmoji {
    switch (rol) {
      case RolApp.propietario:  return '👑';
      case RolApp.admin:        return '🛡️';
      case RolApp.encargado:    return '🧑‍💼';
      case RolApp.staff:        return '👤';
      case RolApp.clienteFinal: return '🙋';
      default:                  return '❓';
    }
  }
}

/// Servicio singleton que carga y cachea los datos del usuario actual
class PermisosService {
  static final PermisosService _instancia = PermisosService._();
  factory PermisosService() => _instancia;
  PermisosService._();

  SesionUsuario? _sesionActual;
  SesionUsuario? get sesion => _sesionActual;

  Future<SesionUsuario?> cargarSesion() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      _sesionActual = null;
      return null;
    }

    try {
      final doc = await FirebaseFirestore.instance
          .collection('usuarios')
          .doc(uid)
          .get();

      if (!doc.exists) return null;

      final data = doc.data()!;
      // Usa la sede activa si el usuario es multi-sede; si no, la empresa_id
      final empresaActiva = await MultisedeService().obtenerEmpresaActiva();
      final empresaId = empresaActiva ?? data['empresa_id'] as String? ?? '';
      var rolStr = data['rol'] as String? ?? 'staff';

      // ── GUARD DEMO ──
      final correoUsuario = (data['correo'] as String? ?? '').toLowerCase();
      if (correoUsuario.contains('demo') && rolStr == 'propietario') {
        rolStr = 'admin';
        debugPrint('🔒 PermisosService: cuenta demo forzada a admin');
      }

      // Solo el dueño de Fluix (cuenta de plataforma) es propietario. Las
      // cuentas de clientes que aún tengan `rol: propietario` son admin.
      // (Aquí ya no se «autopromociona» a nadie: las reglas no dejan que un
      // usuario cambie su propio rol, y la app no debe mostrar lo contrario.)
      final esPlataforma = data['es_plataforma_admin'] as bool? ?? false;
      rolStr = rolEfectivo(rolStr, esPlataforma: esPlataforma);

      var modulosPersonalizados = (data['modulos_permitidos'] as List<dynamic>?)
          ?.map((e) => e.toString())
          .toList();

      final rolParsed = _parsearRol(rolStr);

      // Para staff sin configuración individual, usar los defaults globales del rol
      if (rolParsed == RolApp.staff &&
          (modulosPersonalizados == null || modulosPersonalizados.isEmpty) &&
          empresaId.isNotEmpty) {
        try {
          final cfgDoc = await FirebaseFirestore.instance
              .collection('empresas').doc(empresaId)
              .collection('configuracion').doc('staff_config')
              .get();
          if (cfgDoc.exists) {
            final modulos = (cfgDoc.data()?['modulos_sidebar'] as List<dynamic>?)
                ?.map((e) => e.toString()).toList();
            if (modulos != null && modulos.isNotEmpty) {
              modulosPersonalizados = modulos;
            }
          }
        } catch (_) {}
      }

      final empresasIds = (data['empresa_ids'] as List<dynamic>?)
          ?.map((e) => e.toString())
          .toList() ?? [];

      _sesionActual = SesionUsuario(
        uid: uid,
        nombre: data['nombre'] ?? '',
        correo: data['correo'] ?? FirebaseAuth.instance.currentUser?.email ?? '',
        empresaId: empresaId,
        rol: rolParsed,
        activo: data['activo'] ?? true,
        modulosPersonalizados: modulosPersonalizados,
        esPropietarioPlatforma: esPlataforma,
        empresasIds: empresasIds,
      );

      if (empresaId.isNotEmpty) {
        await SuscripcionService().cargarSuscripcion(empresaId);
      }

      return _sesionActual;
    } catch (e) {
      return null;
    }
  }

  void limpiarSesion() {
    _sesionActual = null;
    SuscripcionService().limpiar();
  }

  ResultadoAccesoModulo puedeAccederModulo(String moduloId) {
    final sesion = _sesionActual;
    if (sesion == null) return ResultadoAccesoModulo.sinAcceso;

    if (sesion.esPropietarioPlatforma) return ResultadoAccesoModulo.permitido;
    if (modulosOcultosApp.contains(moduloId)) return ResultadoAccesoModulo.sinAcceso;

    if (!sesion.modulosVisibles.contains(moduloId)) {
      return ResultadoAccesoModulo.sinAcceso;
    }

    final svc = SuscripcionService();
    if (!svc.estaActiva) {
      return ResultadoAccesoModulo.suscripcionInactiva;
    }

    if (!svc.tieneModulo(moduloId)) {
      return ResultadoAccesoModulo.upgradeRequerido;
    }

    return ResultadoAccesoModulo.permitido;
  }

  bool puedeAcceder(String moduloId) {
    return puedeAccederModulo(moduloId) == ResultadoAccesoModulo.permitido;
  }

  RolApp _parsearRol(String rol) {
    switch (rol.toLowerCase()) {
      case 'propietario':   return RolApp.propietario;
      case 'admin':         return RolApp.admin;
      case 'encargado':     return RolApp.encargado;
      case 'staff':         return RolApp.staff;
      case 'clientefinal':  return RolApp.clienteFinal;
      default:              return RolApp.desconocido;
    }
  }
}

enum ResultadoAccesoModulo {
  permitido,
  upgradeRequerido,
  sinAcceso,
  suscripcionInactiva,
}