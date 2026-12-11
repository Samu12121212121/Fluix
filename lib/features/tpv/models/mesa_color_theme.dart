import 'package:flutter/material.dart';

class MesaColorTheme {
  final String id;
  final String nombre;
  final Color fondoApp;
  final Color mesaLibre;
  final Color mesaOcupada;
  final Color textoLibre;
  final Color textoOcupada;

  // ── Opcionales: si son null se usa el estilo clásico (relleno translúcido
  //    del color de estado + borde del mismo color) ──────────────────────────
  final Color? fondoMesaLibre;
  final Color? fondoMesaOcupada;
  final Color? fondoMesaReservada;
  final Color? bordeMesaLibre;
  final Color? bordeMesaOcupada;
  final Color? bordeMesaReservada;
  final Color mesaReservada;
  final Color colorSeleccion;
  final Color colorPuntos;
  final Color textoSecundario;
  final bool esClaro;

  const MesaColorTheme({
    required this.id,
    required this.nombre,
    required this.fondoApp,
    required this.mesaLibre,
    required this.mesaOcupada,
    required this.textoLibre,
    required this.textoOcupada,
    this.fondoMesaLibre,
    this.fondoMesaOcupada,
    this.fondoMesaReservada,
    this.bordeMesaLibre,
    this.bordeMesaOcupada,
    this.bordeMesaReservada,
    this.mesaReservada = const Color(0xFFEF9F27),
    this.colorSeleccion = const Color(0xFFFFFFFF),
    this.colorPuntos = const Color(0x12FFFFFF),
    this.textoSecundario = const Color(0xB3FFFFFF),
    this.esClaro = false,
  });

  // ── Paletas predefinidas ─────────────────────────────────────────────────

  /// Plano claro y sobrio: mesas blancas, estado indicado por un punto y un
  /// tinte suave; un único acento (verde petróleo) para la selección.
  static const salaClara = MesaColorTheme(
    id: 'sala_clara',
    nombre: 'Sala Clara',
    fondoApp:           Color(0xFFF7F8FA),
    mesaLibre:          Color(0xFF2F8F6B),
    mesaOcupada:        Color(0xFFB3412F),
    mesaReservada:      Color(0xFFC98A1B),
    textoLibre:         Color(0xFF111827),
    textoOcupada:       Color(0xFF111827),
    textoSecundario:    Color(0xFF6B7280),
    fondoMesaLibre:     Color(0xFFFFFFFF),
    fondoMesaOcupada:   Color(0xFFFBEFEC),
    fondoMesaReservada: Color(0xFFFDF6E8),
    bordeMesaLibre:     Color(0xFFDDE3E0),
    bordeMesaOcupada:   Color(0xFFEFC9C1),
    bordeMesaReservada: Color(0xFFEED9AE),
    colorSeleccion:     Color(0xFF0F5E57),
    colorPuntos:        Color(0x14000000),
    esClaro: true,
  );

  // Fondo unificado para que coincida con la columna izquierda del TPV
  static const _fondo = Color(0xFF1A1A1A);

  static const slateSage = MesaColorTheme(
    id: 'slate_sage',
    nombre: 'Slate Sage',
    fondoApp:    _fondo,
    mesaLibre:   Color(0xFF6B8F71),
    mesaOcupada: Color(0xFFC17C74),
    textoLibre:  Color(0xFFFFFFFF),
    textoOcupada: Color(0xFFFFFFFF),
  );

  static const navyAmber = MesaColorTheme(
    id: 'navy_amber',
    nombre: 'Navy Amber',
    fondoApp:    _fondo,
    mesaLibre:   Color(0xFF5B8DB8),
    mesaOcupada: Color(0xFFD4956A),
    textoLibre:  Color(0xFFFFFFFF),
    textoOcupada: Color(0xFFFFFFFF),
  );

  static const charcoalMint = MesaColorTheme(
    id: 'charcoal_mint',
    nombre: 'Charcoal Mint',
    fondoApp:    _fondo,
    mesaLibre:   Color(0xFF4ECDC4),
    mesaOcupada: Color(0xFFE8897A),
    textoLibre:  Color(0xFF1A2A29),
    textoOcupada: Color(0xFFFFFFFF),
  );

  static const warmDark = MesaColorTheme(
    id: 'warm_dark',
    nombre: 'Warm Dark',
    fondoApp:    _fondo,
    mesaLibre:   Color(0xFF7BAE7F),
    mesaOcupada: Color(0xFFBC6C6C),
    textoLibre:  Color(0xFFFFFFFF),
    textoOcupada: Color(0xFFFFFFFF),
  );

  static const monoPro = MesaColorTheme(
    id: 'mono_pro',
    nombre: 'Mono Pro',
    fondoApp:    _fondo,
    mesaLibre:   Color(0xFF5C85D6),
    mesaOcupada: Color(0xFF7A7A7A),
    textoLibre:  Color(0xFFFFFFFF),
    textoOcupada: Color(0xFFFFFFFF),
  );

  static const List<MesaColorTheme> todos = [
    salaClara,
    slateSage,
    navyAmber,
    charcoalMint,
    warmDark,
    monoPro,
  ];

  static MesaColorTheme porId(String id) {
    return todos.firstWhere((t) => t.id == id, orElse: () => salaClara);
  }
}
