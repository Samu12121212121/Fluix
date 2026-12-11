import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/mesa_color_theme.dart';

class MesaThemeProvider extends ChangeNotifier {
  static const _prefKey = 'mesa_color_theme_id';

  MesaColorTheme _temaActual = MesaColorTheme.salaClara;

  MesaColorTheme get temaActual => _temaActual;

  /// El tema del plano ya no se puede elegir: siempre «Sala clara» (blanco),
  /// aunque alguien hubiera guardado otro antes.
  Future<void> cargarTema() async {
    _temaActual = MesaColorTheme.salaClara;
    notifyListeners();
  }

  Future<void> cambiarTema(String id) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey, id);
    _temaActual = MesaColorTheme.porId(id);
    notifyListeners();
  }
}
