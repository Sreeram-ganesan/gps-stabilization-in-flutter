import 'dart:math';

/// Earth radius in meters
const double earthRadius = 6371000;

/// Reference point for local coordinate system
class LocalOrigin {
  final double lat;
  final double lon;

  const LocalOrigin(this.lat, this.lon);

  /// Convert lat/lon to local meters (x=east, y=north) relative to origin
  /// Uses Equirectangular projection - accurate for small areas
  (double x, double y) toLocalMeters(double lat, double lon) {
    final latRad = lat * pi / 180;
    final lonRad = lon * pi / 180;
    final originLatRad = this.lat * pi / 180;
    final originLonRad = this.lon * pi / 180;

    final x = earthRadius * (lonRad - originLonRad) * cos(originLatRad);
    final y = earthRadius * (latRad - originLatRad);

    return (x, y);
  }

  /// Convert local meters back to lat/lon
  (double lat, double lon) toLatLon(double x, double y) {
    final originLatRad = this.lat * pi / 180;

    final lat = this.lat + (y / earthRadius) * 180 / pi;
    final lon = this.lon + (x / (earthRadius * cos(originLatRad))) * 180 / pi;

    return (lat, lon);
  }
}

/// Calculate haversine distance between two points in meters
double haversineDistance(double lat1, double lon1, double lat2, double lon2) {
  final lat1Rad = lat1 * pi / 180;
  final lat2Rad = lat2 * pi / 180;
  final deltaLat = (lat2 - lat1) * pi / 180;
  final deltaLon = (lon2 - lon1) * pi / 180;

  final a = sin(deltaLat / 2) * sin(deltaLat / 2) +
      cos(lat1Rad) * cos(lat2Rad) * sin(deltaLon / 2) * sin(deltaLon / 2);
  final c = 2 * atan2(sqrt(a), sqrt(1 - a));

  return earthRadius * c;
}

/// Calculate bearing from point 1 to point 2 in degrees (0-360)
double calculateBearing(double lat1, double lon1, double lat2, double lon2) {
  final lat1Rad = lat1 * pi / 180;
  final lat2Rad = lat2 * pi / 180;
  final deltaLon = (lon2 - lon1) * pi / 180;

  final x = sin(deltaLon) * cos(lat2Rad);
  final y = cos(lat1Rad) * sin(lat2Rad) -
      sin(lat1Rad) * cos(lat2Rad) * cos(deltaLon);

  var bearing = atan2(x, y) * 180 / pi;
  return (bearing + 360) % 360;
}

/// Normalize angle to [-180, 180]
double normalizeAngle(double angle) {
  while (angle > 180) angle -= 360;
  while (angle < -180) angle += 360;
  return angle;
}
