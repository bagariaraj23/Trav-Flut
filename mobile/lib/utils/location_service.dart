import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:tripthread/utils/app_permissions.dart';

class LocationService {
  static Position? _cached;

  Future<Position?> getCurrentLocation({
    Duration? timeout,
    bool requestPermission = true,
  }) async {
    final wait = timeout ??
        (kIsWeb ? const Duration(seconds: 25) : const Duration(seconds: 12));
    try {
      if (requestPermission) {
        final access = await AppPermissions.ensure(AppPermissionKind.location);
        if (access != AppPermissionOutcome.granted) return _cached;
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
        final position = await Geolocator.getCurrentPosition(
          locationSettings: _settings(wait),
        ).timeout(wait + const Duration(seconds: 3));
        _cached = position;
        return position;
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

  /// True when the OS/browser has already granted location, so a silent fetch
  /// will not show a permission prompt.
  Future<bool> hasGrantedPermission() async {
    try {
      final permission = await Geolocator.checkPermission();
      return permission == LocationPermission.always ||
          permission == LocationPermission.whileInUse;
    } catch (e) {
      debugPrint('[LocationService] Permission check failed: $e');
      return false;
    }
  }

  LocationSettings _settings(Duration timeout) {
    if (kIsWeb) {
      return WebSettings(
        accuracy: LocationAccuracy.medium,
        timeLimit: timeout,
        maximumAge: const Duration(minutes: 2),
      );
    }
    return LocationSettings(
      accuracy: LocationAccuracy.medium,
      timeLimit: timeout,
    );
  }

  Future<bool> _ensureGeolocatorPermission({
    required bool requestPermission,
  }) async {
    var permission = await Geolocator.checkPermission();
    final canPrompt = permission == LocationPermission.denied ||
        permission == LocationPermission.unableToDetermine;
    if (canPrompt && requestPermission) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.always ||
        permission == LocationPermission.whileInUse) {
      return true;
    }
    // Some browsers cannot report geolocation permission ahead of the prompt.
    // getCurrentPosition is what actually asks.
    return kIsWeb && permission == LocationPermission.unableToDetermine;
  }

  Future<Position?> _lastKnown() async {
    if (_cached != null) return _cached;
    if (kIsWeb) {
      // geolocator_web throws on getLastKnownPosition.
      return null;
    }
    try {
      final position = await Geolocator.getLastKnownPosition();
      if (position != null) _cached = position;
      return position;
    } catch (e) {
      debugPrint('[LocationService] Last known position failed: $e');
      return null;
    }
  }
}
