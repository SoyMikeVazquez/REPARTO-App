import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../constants/app_constants.dart';

class StorageService {
  static SharedPreferences? _prefs;

  static Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
  }

  static Future<void> saveAuthToken(String token) async {
    await _prefs?.setString(AppConstants.keyAuthToken, token);
  }

  static String? getAuthToken() {
    return _prefs?.getString(AppConstants.keyAuthToken);
  }

  static Future<void> saveUserRole(String role) async {
    await _prefs?.setString(AppConstants.keyUserRole, role);
  }

  static String getUserRole() {
    return _prefs?.getString(AppConstants.keyUserRole) ?? 'courier';
  }

  static Future<void> saveBusinessSlug(String slug) async {
    await _prefs?.setString(AppConstants.keyBusinessSlug, slug);
  }

  static String getBusinessSlug() {
    return _prefs?.getString(AppConstants.keyBusinessSlug) ?? 'reparto-cdmx';
  }

  static Future<void> saveThemeMode(String mode) async {
    await _prefs?.setString(AppConstants.keyThemeMode, mode);
  }

  static String getThemeMode() {
    return _prefs?.getString(AppConstants.keyThemeMode) ?? 'light';
  }

  static const String _keyLastExitTime = 'reparto_last_exit_time';
  static const String _keyLastActiveTime = 'reparto_last_active_time';

  static Future<void> saveCourierOnline(bool isOnline) async {
    await _prefs?.setBool(AppConstants.keyIsOnline, isOnline);
  }

  static bool getCourierOnline() {
    return _prefs?.getBool(AppConstants.keyIsOnline) ?? true;
  }

  static Future<void> saveLastExitTime(DateTime time) async {
    await _prefs?.setString(_keyLastExitTime, time.toIso8601String());
  }

  static DateTime? getLastExitTime() {
    final val = _prefs?.getString(_keyLastExitTime);
    if (val == null) return null;
    return DateTime.tryParse(val);
  }

  static Future<void> clearLastExitTime() async {
    await _prefs?.remove(_keyLastExitTime);
  }

  static Future<void> saveLastActiveTime(DateTime time) async {
    await _prefs?.setString(_keyLastActiveTime, time.toIso8601String());
  }

  static DateTime? getLastActiveTime() {
    final val = _prefs?.getString(_keyLastActiveTime);
    if (val == null) return null;
    return DateTime.tryParse(val);
  }

  static Future<void> saveCourierId(String id) async {
    await _prefs?.setString(AppConstants.keyCourierId, id);
  }

  static String? getCourierId() {
    return _prefs?.getString(AppConstants.keyCourierId);
  }

  static Future<void> saveClientIdentifier(String identifier) async {
    await _prefs?.setString('client_identifier', identifier);
  }

  static String? getClientIdentifier() {
    return _prefs?.getString('client_identifier');
  }

  static Future<void> clearClientIdentifier() async {
    await _prefs?.remove('client_identifier');
  }

  static Future<void> saveLocationPermissionExplained(bool value) async {
    await _prefs?.setBool('location_permission_explained', value);
  }

  static bool getLocationPermissionExplained() {
    return _prefs?.getBool('location_permission_explained') ?? false;
  }

  static Future<void> saveCourierExtraProfile(
    String courierId,
    Map<String, dynamic> data,
  ) async {
    final key = 'courier_extra_profile_${courierId.isEmpty ? 'default' : courierId}';
    await _prefs?.setString(key, jsonEncode(data));
  }

  static Map<String, dynamic> getCourierExtraProfile(String courierId) {
    final key = 'courier_extra_profile_${courierId.isEmpty ? 'default' : courierId}';
    final raw = _prefs?.getString(key);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {}
    return {};
  }

  static Future<void> clearAll() async {
    await _prefs?.clear();
  }
}
