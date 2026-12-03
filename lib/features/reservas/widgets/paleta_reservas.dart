import 'package:flutter/material.dart';

import '../../../core/utils/app_settings.dart';

/// Colores del módulo Reservas en claro/oscuro (sigue a AppSettings.darkMode,
/// igual que el resto del dashboard).
class PaletaReservas {
  final bool oscuro;
  const PaletaReservas._(this.oscuro);

  static PaletaReservas get actual => PaletaReservas._(AppSettings.darkMode.value);

  Color get fondo      => oscuro ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9);
  Color get superficie => oscuro ? const Color(0xFF1E2139) : Colors.white;
  Color get franja     => oscuro ? const Color(0xFF161A2E) : const Color(0xFFF5F7FA);
  Color get borde      => oscuro ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0);
  Color get texto      => oscuro ? const Color(0xFFE2E8F0) : const Color(0xFF0F172A);
  Color get secundario => oscuro ? const Color(0xFF9CA3AF) : const Color(0xFF64748B);
  Color get tenue      => oscuro ? const Color(0xFF6B7280) : const Color(0xFF94A3B8);

  static const primario = Color(0xFF6366F1);
}
