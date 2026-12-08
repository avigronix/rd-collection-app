import 'package:geolocator/geolocator.dart';

/// GPS (net ke bina bhi chalta hai). Nahi mila / permission nahi => null; kaam kabhi nahi rukta.
class LocationService {
  LocationService._();

  /// (lat, lng) text me, 6 decimal (server yahi leta hai).
  static Future<({String lat, String lng})?> getFix({Duration timeout = const Duration(seconds: 5)}) async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return null;
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) return null;
      final pos = await Geolocator.getCurrentPosition(
          locationSettings: LocationSettings(accuracy: LocationAccuracy.high, timeLimit: timeout));
      return (lat: pos.latitude.toStringAsFixed(6), lng: pos.longitude.toStringAsFixed(6));
    } catch (_) {
      return null;
    }
  }
}
