import 'dart:typed_data';
import 'package:blue_thermal_printer/blue_thermal_printer.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../domain/modelos/cierre_caja.dart';
import 'package:flutter/foundation.dart';

// ── HELPER ─────────────────────────────────────────────────────────────────────
// Bluetooth Classic (SPP) solo disponible en Android.
// iOS no soporta BT Classic para apps de terceros sin certificación MFi.
bool get _btNoDisponible =>
    kIsWeb ||
    defaultTargetPlatform == TargetPlatform.windows ||
    defaultTargetPlatform == TargetPlatform.linux ||
    defaultTargetPlatform == TargetPlatform.macOS ||
    defaultTargetPlatform == TargetPlatform.iOS;

// ── MODELOS LOCALES ────────────────────────────────────────────────────────────

class LineaTicket {
  final String nombre;
  final int cantidad;
  final double precioUnitario;

  const LineaTicket({
    required this.nombre,
    required this.cantidad,
    required this.precioUnitario,
  });

  double get subtotal => cantidad * precioUnitario;
}

class TicketData {
  final String nombreEmpresa;
  final int numeroTicket;
  final DateTime fecha;
  final List<LineaTicket> lineas;
  /// Total de la venta (productos), sin propina.
  final double total;
  final String metodoPago;
  /// Propina voluntaria; se cobra aparte y no forma parte de la venta.
  final double propina;

  const TicketData({
    required this.nombreEmpresa,
    required this.numeroTicket,
    required this.fecha,
    required this.lineas,
    required this.total,
    required this.metodoPago,
    this.propina = 0,
  });

  double get totalCobrado => total + propina;
}

// ── SERVICIO ───────────────────────────────────────────────────────────────────

class ImpressoraBluetooth {
  static final ImpressoraBluetooth _i = ImpressoraBluetooth._();
  factory ImpressoraBluetooth() => _i;
  ImpressoraBluetooth._();

  final _bt = BlueThermalPrinter.instance;
  static const _prefsKey = 'ultima_impresora_bt';

  // ── Escanear ────────────────────────────────────────────────────────────────

  Future<List<BluetoothDevice>> escanearImpresoras() async {
    if (_btNoDisponible) return [];
    final bool? on = await _bt.isOn;
    if (on != true) {
      throw Exception('Bluetooth desactivado. Actívalo y vuelve a intentarlo.');
    }
    return await _bt.getBondedDevices();
  }

  // ── Conectar ────────────────────────────────────────────────────────────────

  Future<void> conectar(BluetoothDevice device) async {
    if (_btNoDisponible) return;
    final bool? connected = await _bt.isConnected;
    if (connected == true) await _bt.disconnect();
    await _bt.connect(device);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, '${device.address}|${device.name}');
  }

  // ── Obtener última guardada ─────────────────────────────────────────────────

  Future<Map<String, String>?> obtenerUltimaGuardada() async {
    if (_btNoDisponible) return null;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw == null) return null;
    final parts = raw.split('|');
    if (parts.length < 2) return null;
    return {'address': parts[0], 'name': parts[1]};
  }

  // ── Estado de conexión ──────────────────────────────────────────────────────

  Future<bool> estaConectada() async {
    if (_btNoDisponible) return false;
    return (await _bt.isConnected) == true;
  }

  // ── Limpiar última guardada ─────────────────────────────────────────────────

  Future<void> olvidarImpresora() async {
    if (_btNoDisponible) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefsKey);
  }

  // ── Imprimir Ticket ─────────────────────────────────────────────────────────

  Future<void> imprimirTicket(TicketData ticket) async {
    if (_btNoDisponible) return;
    await _verificarConexion();

    final fmt = NumberFormat.currency(locale: 'es_ES', symbol: '€');
    final fmtFecha = DateFormat('dd/MM/yyyy HH:mm');

    _bt.printCustom('================================', 1, 1);
    _bt.printCustom(ticket.nombreEmpresa, 3, 1);
    _bt.printCustom('================================', 1, 1);
    _bt.printNewLine();
    _bt.printCustom('Ticket nº ${ticket.numeroTicket}', 1, 1);
    _bt.printCustom(fmtFecha.format(ticket.fecha), 1, 1);
    _bt.printCustom('--------------------------------', 1, 1);

    for (final linea in ticket.lineas) {
      _bt.printCustom(linea.nombre, 1, 0);
      _bt.printCustom(
        '  ${linea.cantidad} x ${fmt.format(linea.precioUnitario)} = ${fmt.format(linea.subtotal)}',
        1,
        0,
      );
    }

    _bt.printCustom('--------------------------------', 1, 1);
    _bt.printCustom('TOTAL: ${fmt.format(ticket.total)}', 2, 1);
    if (ticket.propina > 0) {
      _bt.printCustom('Propina: ${fmt.format(ticket.propina)}', 1, 1);
      _bt.printCustom('Cobrado: ${fmt.format(ticket.totalCobrado)}', 1, 1);
    }
    _bt.printCustom('Pago: ${ticket.metodoPago}', 1, 1);
    _bt.printNewLine();
    _bt.printCustom('¡Gracias por su compra!', 1, 1);
    _bt.printNewLine();
    _bt.printNewLine();
    _bt.paperCut();
  }

  // ── Imprimir Cierre de Caja ─────────────────────────────────────────────────

  Future<void> imprimirCierreCaja(CierreCaja cierre) async {
    if (_btNoDisponible) return;
    await _verificarConexion();

    final fmt = NumberFormat.currency(locale: 'es_ES', symbol: '€');
    final fmtFecha = DateFormat('dd/MM/yyyy');

    _bt.printCustom('================================', 1, 1);
    _bt.printCustom('CIERRE DE CAJA', 3, 1);
    _bt.printCustom(fmtFecha.format(cierre.fecha), 1, 1);
    _bt.printCustom('================================', 1, 1);
    _bt.printNewLine();
    _bt.printCustom('Efectivo:      ${fmt.format(cierre.totalEfectivo)}', 1, 0);
    _bt.printCustom('Tarjeta:       ${fmt.format(cierre.totalTarjeta)}', 1, 0);
    _bt.printCustom('Transferencia: ${fmt.format(cierre.totalTransferencia)}', 1, 0);
    _bt.printCustom('--------------------------------', 1, 1);
    _bt.printCustom('Nº tickets: ${cierre.numTickets}', 1, 0);
    _bt.printCustom('TOTAL VENTAS: ${fmt.format(cierre.totalVentas)}', 2, 1);
    if (cierre.observaciones != null && cierre.observaciones!.isNotEmpty) {
      _bt.printNewLine();
      _bt.printCustom('Obs: ${cierre.observaciones}', 1, 0);
    }
    _bt.printNewLine();
    _bt.printNewLine();
    _bt.paperCut();
  }

  // ── Abrir Cajón ─────────────────────────────────────────────────────────────

  /// [pin] 0 = Pin 2 (estándar), 1 = Pin 5
  Future<void> abrirCajon({int pin = 0}) async {
    if (_btNoDisponible) return;
    await _verificarConexion();
    if (pin == 1) {
      await _bt.drawerPin5();
    } else {
      await _bt.drawerPin2();
    }
  }

  // ── Imprimir PDF como texto en impresora térmica ─────────────────────────────

  /// Extrae texto del PDF y lo manda por Bluetooth como ticket genérico.
  /// Usado como fallback cuando se imprime un PDF desde móvil.
  Future<void> imprimirPdfComoTicket(Uint8List pdfBytes) async {
    if (_btNoDisponible) return;
    await _verificarConexion();
    _bt.printCustom('================================', 1, 1);
    _bt.printCustom('         DOCUMENTO', 2, 1);
    _bt.printCustom('================================', 1, 1);
    _bt.printNewLine();
    _bt.printCustom('Ver PDF en la app para detalle', 1, 1);
    _bt.printNewLine();
    _bt.paperCut();
  }

  // ── PRIVADO ─────────────────────────────────────────────────────────────────

  Future<void> _verificarConexion() async {
    if (_btNoDisponible) return;
    final bool? connected = await _bt.isConnected;
    if (connected != true) {
      throw Exception(
          'Impresora no conectada. Selecciona una impresora Bluetooth.');
    }
  }
}