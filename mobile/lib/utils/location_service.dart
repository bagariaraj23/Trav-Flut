import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:tripthread/utils/app_permissions.dart';

class LocationService {
  Future<Position?> getCurrentLocation({
    Duration timeout = const Duration(seconds: 12),
    bool requestPermission = true,
  }) async {
    try {
      if (requestPermission) {
        final access = await AppPermissions.ensure(AppPermissionKind.location);
        if (access != AppPermissionOutcome.granted) return null;
      }

      final geoPermission = await _ensureGeolocatorPermission(
        requestPermission: requestPermission,
      );
      if (!geoPermission) {
        debugPrint('[LocationService] Geolocator permission not granted');
        return await _lastKnown();
      }

      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        debugPrint('[LocationService] Location services are disabled');
        return await _lastKnown();
      }

      try {
        return await Geolocator.getCurrentPosition(
          locationSettings: LocationSettings(
            accuracy: LocationAccuracy.medium,
            timeLimit: timeout,
          ),
        ).timeout(timeout + const Duration(seconds: 2));
      } catch (e) {
        debugPrint('[LocationService] Current position failed: $e');
        return await _lastKnown();
      }
    } catch (e) {
      debugPrint('[LocationService] Error: $e');
      return await _lastKnown();
    }
  }

  /// Last known fix only. Used to bias place search without waiting on GPS.
  Future<Position?> getLastKnownLocation() => _lastKnown();

  Future<bool> _ensureGeolocatorPermission({
    required bool requestPermission,
  }) async {
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied && requestPermission) {
      permission = await Geolocator.requestPermission();
    }
    return permission == LocationPermission.always ||
        permission == LocationPermission.whileInUse;
  }

  Future<Position?> _lastKnown() async {
    try {
      return await Geolocator.getLastKnownPosition();
    } catch (e) {
      debugPrint('[LocationService] Last known position failed: $e');
      return null;
    }
  }
}
