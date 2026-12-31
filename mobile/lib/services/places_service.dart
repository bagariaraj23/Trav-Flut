import 'package:flutter/foundation.dart';
import 'package:tripthread/models/place.dart';
import 'package:tripthread/services/api_service.dart';
import 'package:tripthread/utils/location_service.dart';

class PlacesService {
  final ApiService _api;
  final _locationService = LocationService();

  PlacesService({ApiService? api}) : _api = api ?? ApiService();

  Future<List<Place>> searchPlaces(String query, {int limit = 10}) async {
    try {
      // Bias search toward a cached fix when one exists. A fresh GPS lookup
      // should not delay or fail place search.
      final location = await _locationService.getLastKnownLocation();

      final response = await _api.searchPlaces(
        query: query,
        lat: location?.latitude,
        lng: location?.longitude,
        limit: limit,
      );

      if (response.success && response.data != null) {
        return response.data ?? [];
      }

      throw Exception(
        response.error ??
            'Could not search places. Check your connection and try again.',
      );
    } catch (e) {
      debugPrint('[PlacesService] Search error: $e');
      rethrow;
    }
  }

  Future<Place?> resolvePlace({
    required String name,
    required double lat,
    required double lng,
    String? address,
    String? externalId,
    PlaceType? placeType,
    PlaceSource? source,
  }) async {
    try {
      final placeCandidate = Place(
        id: '',
        name: name,
        lat: lat,
        lng: lng,
        address: address,
        externalId: externalId,
        placeType: placeType ?? PlaceType.poi,
        source: source ?? PlaceSource.user,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      final response = await _api.resolvePlace(placeCandidate);

      if (response.success && response.data?.place != null) {
        return response.data!.place;
      }

      return null;
    } catch (e) {
      debugPrint('[PlacesService] Resolve error: $e');
      return null;
    }
  }
}
