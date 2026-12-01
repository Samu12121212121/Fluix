import 'package:cloud_firestore/cloud_firestore.dart';
import '../domain/modelos/factura.dart';
import '../domain/modelos/factura_recibida.dart';
import '../domain/modelos/empresa.dart';
import 'exportadores_aeat/mod_303_exporter.dart';
import 'exportadores_aeat/dr303e26v101_exporter.dart';
import 'exportadores_aeat/libro_registro_iva_exporter.dart';

/// Servicio para generar automáticamente MOD 303 y Libro IVA
class Mod303Service {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  Future<CriterioIVA> _obtenerCriterioIVA(String empresaId) async {
    final doc = await _db
        .collection('empresas')
        .doc(empresaId)
        .collection('configuracion')
        .doc('fiscal')
        .get();
    final valor = (doc.data()?['criterio_iva'] as String?) ?? 'devengo';
    return CriterioIVA.values.firstWhere(
      (e) => e.name == valor,
      orElse: () => CriterioIVA.devengo,
    );
  }

  bool _incluyeEmitida(
    Factura f,
    CriterioIVA criterio,
    DateTime inicio,
    DateTime fin,
  ) {
    if (f.estado == EstadoFactura.anulada) return false;
    final fecha = criterio == CriterioIVA.caja ? f.fechaPago : f.fechaEmision;
    if (fecha == null) return false;
    return !fecha.isBefore(inicio) && fecha.isBefore(fin);
  }

  bool _incluyeRecibida(
    FacturaRecibida f,
    CriterioIVA criterio,
    DateTime inicio,
    DateTime fin,
  ) {
    if (f.estado == EstadoFacturaRecibida.rechazada) return false;
    final fecha = criterio == CriterioIVA.caja ? f.fechaPago : f.fechaRecepcion;
    if (fecha == null) return false;
    return !fecha.isBefore(inicio) && fecha.isBefore(fin);
  }

  bool _esFacturaIntracomunitaria(Factura f) {
    final datos = f.datosFiscales;
    if (datos == null) return false;
    if (datos.esIntracomunitario) return true;
    if ((datos.nifIvaComunitario ?? '').trim().isNotEmpty) return true;
    final pais = (datos.pais ?? '').trim().toUpperCase();
    if (pais.isNotEmpty && pais != 'ESPANA' && pais != 'ES') return true;
    return _tienePrefijoVatEu(datos.nif ?? '');
  }

  bool _esFacturaRecibidaIntracomunitaria(FacturaRecibida f) {
    if (f.esIntracomunitario) return true;
    if ((f.nifIvaComunitario ?? '').trim().isNotEmpty) return true;
    return _tienePrefijoVatEu(f.nifProveedor);
  }

  bool _tienePrefijoVatEu(String value) {
    final limpio = value.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    if (limpio.length < 2) return false;
    final prefijo = limpio.substring(0, 2);
    const codigos = {
      // T43: sin 'GB' (Reino Unido no es UE desde 2021; Irlanda del Norte = 'XI').
      'AT','BE','BG','CY','HR','CZ','DE','DK','EE','EL','FI','FR','HU',
      'IE','IT','LT','LU','LV','MT','NL','PL','PT','RO','SE','SI','SK','XI'
    };
    return codigos.contains(prefijo);
  }

  /// Calcula datos MOD 303 a partir de facturas emitidas y recibidas
  Future<Map<String, dynamic>> calcularMod303({
    required String empresaId,
    required int anio,
    required int trimestre,
  }) async {
    final mesInicio = (trimestre - 1) * 3 + 1;
    final mesFin = trimestre * 3;
    final fechaInicio = DateTime(anio, mesInicio, 1);
    final fechaFin = DateTime(anio, mesFin + 1, 1);
    final criterio = await _obtenerCriterioIVA(empresaId);

    // Obtener facturas emitidas y recibidas con ventana amplia y filtrar por criterio
    // T43: con criterio de caja se buscan por fecha de cobro/pago. Antes se
    // buscaba por emisión en una ventana de 120 días y se perdían las facturas
    // emitidas antes y cobradas dentro del trimestre.
    final campoEmitidas =
        criterio == CriterioIVA.caja ? 'fecha_pago' : 'fecha_emision';
    final campoRecibidas =
        criterio == CriterioIVA.caja ? 'fecha_pago' : 'fecha_recepcion';
    final facturasEmitidas = (await _obtenerFacturasEmitidas(
      empresaId,
      fechaInicio,
      fechaFin,
      campo: campoEmitidas,
    ))
        .where((f) => _incluyeEmitida(f, criterio, fechaInicio, fechaFin))
        .where((f) => !_esFacturaIntracomunitaria(f))
        .toList();

    final facturasRecibidas = (await _obtenerFacturasRecibidas(
      empresaId,
      fechaInicio,
      fechaFin,
      campo: campoRecibidas,
    ))
        .where((f) => _incluyeRecibida(f, criterio, fechaInicio, fechaFin))
        .where((f) => !_esFacturaRecibidaIntracomunitaria(f))
        .toList();

    // Calcular totales
    final totales = _calcularTotales(facturasEmitidas, facturasRecibidas);
    totales['criterio_iva'] = criterio.name;
    return totales;
  }

  /// Obtiene facturas emitidas del período
  Future<List<Factura>> _obtenerFacturasEmitidas(
    String empresaId,
    DateTime inicio,
    DateTime fin, {
    String campo = 'fecha_emision',
  }) async {
    final snap = await _db
        .collection('empresas')
        .doc(empresaId)
        .collection('facturas')
        .where(campo, isGreaterThanOrEqualTo: Timestamp.fromDate(inicio))
        .where(campo, isLessThan: Timestamp.fromDate(fin))
        .get();

    return snap.docs
        .map((d) => Factura.fromFirestore(d))
        .where((f) => f.estado != EstadoFactura.anulada)
        .toList();
  }

  /// Obtiene facturas recibidas del período
  Future<List<FacturaRecibida>> _obtenerFacturasRecibidas(
    String empresaId,
    DateTime inicio,
    DateTime fin, {
    String campo = 'fecha_recepcion',
  }) async {
    final snap = await _db
        .collection('empresas')
        .doc(empresaId)
        .collection('facturas_recibidas')
        .where(campo, isGreaterThanOrEqualTo: Timestamp.fromDate(inicio))
        .where(campo, isLessThan: Timestamp.fromDate(fin))
        .get();

    return snap.docs
        .map((d) => FacturaRecibida.fromFirestore(d))
        .where((f) => f.estado != EstadoFacturaRecibida.rechazada)
        .toList();
  }


  /// Calcula base imponible de una factura para un tipo de IVA específico
  double _calcularBaseIVA(Factura f, double tipoIva) {
    if (f.lineas.isEmpty) {
      // Sin líneas: asumimos tipo general 21%
      return tipoIva == 21 ? f.subtotal : 0.0;
    }
    return f.lineas
        .where((l) => l.porcentajeIva == tipoIva)
        .fold(0.0, (s, l) => s + l.subtotalSinIva);
  }

  /// Calcula cuota IVA de una factura para un tipo de IVA específico
  double _calcularCuotaIVA(Factura f, double tipoIva) {
    if (f.lineas.isEmpty) {
      return tipoIva == 21 ? f.totalIva : 0.0;
    }
    return f.lineas
        .where((l) => l.porcentajeIva == tipoIva)
        .fold(0.0, (s, l) => s + l.importeIva);
  }

  Map<String, dynamic> _calcularTotales(
      List<Factura> emitidas, List<FacturaRecibida> recibidas) {
    // Calcular bases y cuotas (emitidas) — con fallback a cabecera si no hay líneas
    final baseGeneral = emitidas.fold(0.0, (sum, f) => sum + _calcularBaseIVA(f, 21));
    final cuotaGeneral = emitidas.fold(0.0, (sum, f) => sum + _calcularCuotaIVA(f, 21));
    final baseReducida = emitidas.fold(0.0, (sum, f) => sum + _calcularBaseIVA(f, 10));
    final cuotaReducida = emitidas.fold(0.0, (sum, f) => sum + _calcularCuotaIVA(f, 10));
    final baseSuperReducida = emitidas.fold(0.0, (sum, f) => sum + _calcularBaseIVA(f, 4));
    final cuotaSuperReducida = emitidas.fold(0.0, (sum, f) => sum + _calcularCuotaIVA(f, 4));

    // Calcular IVA soportado (recibidas deducibles)
    final ivaSoportado =
        recibidas.where((f) => f.ivaDeducible)
            .fold(0.0, (sum, f) => sum + f.ivaDeducibleReal);

    final totalRepercutido = cuotaGeneral + cuotaReducida + cuotaSuperReducida;
    final iva303 = totalRepercutido - ivaSoportado;

    return {
      'base_general': baseGeneral,
      'cuota_general': cuotaGeneral,
      'base_reducida': baseReducida,
      'cuota_reducida': cuotaReducida,
      'base_super_reducida': baseSuperReducida,
      'cuota_super_reducida': cuotaSuperReducida,
      'total_repercutido': totalRepercutido,
      'iva_soportado': ivaSoportado,
      'iva_303': iva303,
      'num_facturas_emitidas': emitidas.length,
      'num_facturas_recibidas': recibidas.length,
      'facturas_emitidas': emitidas,
      'facturas_recibidas': recibidas,
    };
  }

  /// Genera MOD 303 en formato AEAT descargable usando DR303e26v101
  Future<String> generarMod303Dr303e26v101({
    required String empresaId,
    required String nifEmpresa,
    required int anio,
    required int trimestre,
  }) async {
    final datos = await calcularMod303(
      empresaId: empresaId,
      anio: anio,
      trimestre: trimestre,
    );

    final empDoc = await _db.collection('empresas').doc(empresaId).get();
    final nombreEmpresa = ((empDoc.data()?['nombre'] as String?) ?? nifEmpresa).trim();

    final periodo = _periodoTrimestral(trimestre);
    final casillas = _construirCasillas(datos);
    final porcentajes = _construirPorcentajes(datos);

    return Dr303e26v101Exporter().exportar(
      DatosDr303e26v101(
        nifDeclarante: nifEmpresa,
        nombreRazonSocial: nombreEmpresa,
        ejercicio: anio,
        periodo: periodo,
        tipoDeclaracion: 1,
        casillas: casillas,
        porcentajes5: porcentajes,
      ),
    );
  }

  /// Genera MOD 303 en formato AEAT descargable (legacy, compatibilidad)
  Future<String> generarMod303Descargable({
    required String empresaId,
    required String nifEmpresa,
    required int anio,
    required int trimestre,
  }) async {
    final datos = await calcularMod303(
      empresaId: empresaId,
      anio: anio,
      trimestre: trimestre,
    );

    return Mod303Exporter.generar(
      nifEmpresa: nifEmpresa,
      trimestre: trimestre,
      anio: anio,
      baseGeneral: datos['base_general'] ?? 0.0,
      cuotaGeneral: datos['cuota_general'] ?? 0.0,
      baseReducida: datos['base_reducida'] ?? 0.0,
      cuotaReducida: datos['cuota_reducida'] ?? 0.0,
      baseSuperReducida: datos['base_super_reducida'] ?? 0.0,
      cuotaSuperReducida: datos['cuota_super_reducida'] ?? 0.0,
      ivaRepercutido: datos['total_repercutido'] ?? 0.0,
      ivaSoportado: datos['iva_soportado'] ?? 0.0,
      compensaciones: 0.0,
    );
  }

  /// Genera Libro Registro IVA
  Future<String> generarLibroIva({
    required String empresaId,
    required String nifEmpresa,
    required int mes,
    required int anio,
  }) async {
    final fechaInicio = DateTime(anio, mes, 1);
    final fechaFin = DateTime(anio, mes + 1, 1);

    final facturasEmitidas = await _obtenerFacturasEmitidas(
      empresaId,
      fechaInicio,
      fechaFin,
    );

    final facturasRecibidas = await _obtenerFacturasRecibidas(
      empresaId,
      fechaInicio,
      fechaFin,
    );

    final libroEmitidas = LibroRegistroIvaExporter.generarLibroEmitidas(
      nifEmpresa,
      mes,
      anio,
      facturasEmitidas,
    );

    final libroRecibidas = LibroRegistroIvaExporter.generarLibroRecibidas(
      nifEmpresa,
      mes,
      anio,
      facturasRecibidas,
    );

    return '$libroEmitidas\n$libroRecibidas';
  }

  /// Resumen visual para pantalla
  String _periodoTrimestral(int trimestre) {
    switch (trimestre) {
      case 1: return '1T';
      case 2: return '2T';
      case 3: return '3T';
      case 4: return '4T';
      default: return '1T';
    }
  }

  Map<String, double> _construirCasillas(Map<String, dynamic> datos) {
    // Casillas según DR303e26v101 oficial AEAT: 01=4%, 04=10%, 07=21%
    final diferencia = ((datos['total_repercutido'] ?? 0.0) - (datos['iva_soportado'] ?? 0.0)) as double;
    return <String, double>{
      '01': (datos['base_super_reducida'] ?? 0.0) as double,  // 4%
      '02': (datos['cuota_super_reducida'] ?? 0.0) as double,
      '04': (datos['base_reducida'] ?? 0.0) as double,        // 10%
      '05': (datos['cuota_reducida'] ?? 0.0) as double,
      '07': (datos['base_general'] ?? 0.0) as double,         // 21%
      '08': (datos['cuota_general'] ?? 0.0) as double,
      '46': (datos['total_repercutido'] ?? 0.0) as double,
      '20': (datos['iva_soportado'] ?? 0.0) as double,
      '47': (datos['iva_soportado'] ?? 0.0) as double,
      '48': diferencia,
      '69': diferencia,
      '71': diferencia,
    };
  }

  Map<String, double> _construirPorcentajes(Map<String, dynamic> datos) {
    return <String, double>{'65': 100.0};
  }
  Future<Map<String, dynamic>> resumenMod303Pantalla({
    required String empresaId,
    required int anio,
    required int trimestre,
  }) async {
    final datos = await calcularMod303(
      empresaId: empresaId,
      anio: anio,
      trimestre: trimestre,
    );

    return {
      'trimestre': trimestre,
      'anio': anio,
      'base_general': datos['base_general'],
      'cuota_general': datos['cuota_general'],
      'base_reducida': datos['base_reducida'],
      'cuota_reducida': datos['cuota_reducida'],
      'base_super_reducida': datos['base_super_reducida'],
      'cuota_super_reducida': datos['cuota_super_reducida'],
      'total_repercutido': datos['total_repercutido'],
      'iva_soportado': datos['iva_soportado'],
      'iva_303': datos['iva_303'],
      'num_facturas_emitidas': datos['num_facturas_emitidas'],
      'num_facturas_recibidas': datos['num_facturas_recibidas'],
    };
  }
}





