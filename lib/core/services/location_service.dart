import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

class LocationService {
  /// Solicita y valida permisos de ubicación del dispositivo (iOS y Android)
  static Future<bool> requestLocationPermission() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        debugPrint('Servicios de localización desactivados en el dispositivo.');
        return false;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          debugPrint('Permiso de localización denegado por el usuario.');
          return false;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        debugPrint('Permiso de localización denegado permanentemente.');
        return false;
      }

      return true;
    } catch (e) {
      debugPrint('Error al verificar permisos de ubicación: $e');
      return false;
    }
  }

  /// Obtiene la posición GPS real actual del dispositivo
  static Future<Position?> getCurrentLocation() async {
    try {
      final hasPermission = await requestLocationPermission();
      if (!hasPermission) return null;

      // Obtener posición con alta precisión
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );
    } catch (e) {
      debugPrint('Error al obtener posición GPS en vivo: $e');
      try {
        return await Geolocator.getLastKnownPosition();
      } catch (_) {
        return null;
      }
    }
  }

  /// Stream para seguimiento continuo de ubicación mientras el repartidor está en línea
  static Stream<Position> getPositionStream() {
    return Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10, // Actualizar cada 10 metros
      ),
    );
  }

  /// Calcula la distancia entre dos puntos (lat1, lon1) y (lat2, lon2) usando la fórmula Haversine en Km.
  static double calculateDistanceKm(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const double p = 0.017453292519943295; // Math.PI / 180
    final double a = 0.5 -
        math.cos((lat2 - lat1) * p) / 2 +
        math.cos(lat1 * p) *
            math.cos(lat2 * p) *
            (1 - math.cos((lon2 - lon1) * p)) /
            2;
    return 12742 * math.asin(math.sqrt(a)); // 2 * R; R = 6371 km
  }

  /// Calcula el tiempo estimado en minutos asumiendo velocidad promedio de moto en ciudad (25 km/h)
  static int estimateTravelMinutes(double distanceKm) {
    final double hours = distanceKm / 25.0;
    final int minutes = (hours * 60).round();
    return minutes < 3 ? 3 : minutes;
  }

  /// Formateo amigable de distancia
  static String formatDistance(double km) {
    if (km < 1.0) {
      return '${(km * 1000).round()} m';
    }
    return '${km.toStringAsFixed(1)} km';
  }
}
