import 'package:flutter/material.dart';
import '../core/services/storage_service.dart';

class ThemeProvider extends ChangeNotifier {
  ThemeMode get themeMode => ThemeMode.light;
  bool get isDarkMode => false;

  ThemeProvider() {
    _loadTheme();
  }

  void _loadTheme() {
    StorageService.saveThemeMode('light');
  }

  void toggleTheme() {
    // El modo oscuro se encuentra desactivado; se mantiene modo claro
  }
}
