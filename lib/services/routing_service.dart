import 'dart:convert';
import 'dart:math' show sin, cos, sqrt, atan2, pi;
import 'package:http/http.dart' as http;
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_polyline_points/flutter_polyline_points.dart';

/// A maneuver/instruction in the route
class RouteManeuver {
  final String instruction;
  final String maneuverType; // turn-left, turn-right, straight, arrive, depart
  final double distanceMeters;
  final double durationSeconds;
  final double startLat;
  final double startLon;
  final double endLat;
  final double endLon;

  RouteManeuver({
    required this.instruction,
    required this.maneuverType,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.startLat,
    required this.startLon,
    required this.endLat,
    required this.endLon,
  });

  /// Human-readable distance
  String get distanceText {
    if (distanceMeters < 1000) {
      return '${distanceMeters.round()} m';
    }
    return '${(distanceMeters / 1000).toStringAsFixed(1)} km';
  }

  /// Human-readable duration
  String get durationText {
    final mins = (durationSeconds / 60).round();
    if (mins < 60) {
      return '$mins min';
    }
    final hours = mins ~/ 60;
    final remainingMins = mins % 60;
    return '$hours hr $remainingMins min';
  }
}

/// A complete route from origin to destination
class RouteResult {
  final List<PointLatLng> polylinePoints;
  final List<RouteManeuver> maneuvers;
  final double totalDistanceMeters;
  final double totalDurationSeconds;
  final String? errorMessage;

  RouteResult({
    required this.polylinePoints,
    required this.maneuvers,
    required this.totalDistanceMeters,
    required this.totalDurationSeconds,
    this.errorMessage,
  });

  bool get isSuccess => errorMessage == null && polylinePoints.isNotEmpty;

  String get totalDistanceText {
    if (totalDistanceMeters < 1000) {
      return '${totalDistanceMeters.round()} m';
    }
    return '${(totalDistanceMeters / 1000).toStringAsFixed(1)} km';
  }

  String get totalDurationText {
    final mins = (totalDurationSeconds / 60).round();
    if (mins < 60) {
      return '$mins min';
    }
    final hours = mins ~/ 60;
    final remainingMins = mins % 60;
    return '$hours hr $remainingMins min';
  }
}

/// Service for fetching walking routes and turn-by-turn directions
/// Supports both legacy Directions API and new Routes API
class RoutingService {
  // Legacy Directions API
  static const String _directionsBaseUrl = 
      'https://maps.googleapis.com/maps/api/directions/json';
  
  // New Routes API
  static const String _routesBaseUrl = 
      'https://routes.googleapis.com/directions/v2:computeRoutes';

  String get _apiKey => dotenv.env['GOOGLE_MAPS_API_KEY'] ?? '';

  /// Get walking route from origin to destination with turn-by-turn directions
  Future<RouteResult> getWalkingRoute({
    required double originLat,
    required double originLon,
    required double destLat,
    required double destLon,
  }) async {
    print('RoutingService: Getting route from ($originLat, $originLon) to ($destLat, $destLon)');
    print('RoutingService: API Key present: ${_apiKey.isNotEmpty && _apiKey != 'your_google_maps_api_key_here'}');
    
    if (_apiKey.isEmpty || _apiKey == 'your_google_maps_api_key_here') {
      print('RoutingService: No API key, using fallback route');
      return _getFallbackRoute(originLat, originLon, destLat, destLon);
    }

    // Try the new Routes API first
    var result = await _getRouteFromRoutesAPI(originLat, originLon, destLat, destLon);
    if (result.isSuccess) {
      return result;
    }
    
    print('RoutingService: Routes API failed, trying legacy Directions API...');
    
    // Fall back to legacy Directions API
    result = await _getRouteFromDirectionsAPI(originLat, originLon, destLat, destLon);
    if (result.isSuccess) {
      return result;
    }
    
    print('RoutingService: Both APIs failed, using fallback route');
    return _getFallbackRoute(originLat, originLon, destLat, destLon);
  }

  /// Use the new Routes API (recommended by Google)
  Future<RouteResult> _getRouteFromRoutesAPI(
    double originLat,
    double originLon,
    double destLat,
    double destLon,
  ) async {
    try {
      final requestBody = {
        'origin': {
          'location': {
            'latLng': {
              'latitude': originLat,
              'longitude': originLon,
            }
          }
        },
        'destination': {
          'location': {
            'latLng': {
              'latitude': destLat,
              'longitude': destLon,
            }
          }
        },
        'travelMode': 'WALK',
        'computeAlternativeRoutes': false,
        'routeModifiers': {
          'avoidTolls': false,
          'avoidHighways': true,
          'avoidFerries': false,
        },
        'languageCode': 'en-US',
        'units': 'METRIC',
      };

      print('RoutingService: Calling Routes API...');

      final response = await http.post(
        Uri.parse(_routesBaseUrl),
        headers: {
          'Content-Type': 'application/json',
          'X-Goog-Api-Key': _apiKey,
          'X-Goog-FieldMask': 'routes.duration,routes.distanceMeters,routes.polyline.encodedPolyline,routes.legs.steps.navigationInstruction,routes.legs.steps.startLocation,routes.legs.steps.endLocation,routes.legs.steps.distanceMeters',
        },
        body: jsonEncode(requestBody),
      );

      if (response.statusCode != 200) {
        print('RoutingService: Routes API error ${response.statusCode}: ${response.body}');
        return RouteResult(
          polylinePoints: [],
          maneuvers: [],
          totalDistanceMeters: 0,
          totalDurationSeconds: 0,
          errorMessage: 'Routes API error: ${response.statusCode}',
        );
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      
      if (data.containsKey('error')) {
        print('RoutingService: Routes API returned error: ${data['error']}');
        return RouteResult(
          polylinePoints: [],
          maneuvers: [],
          totalDistanceMeters: 0,
          totalDurationSeconds: 0,
          errorMessage: 'Routes API error: ${data['error']}',
        );
      }

      final routes = data['routes'] as List<dynamic>?;
      if (routes == null || routes.isEmpty) {
        print('RoutingService: No routes returned from Routes API');
        return RouteResult(
          polylinePoints: [],
          maneuvers: [],
          totalDistanceMeters: 0,
          totalDurationSeconds: 0,
          errorMessage: 'No routes found',
        );
      }

      final route = routes[0] as Map<String, dynamic>;
      
      // Decode polyline
      final polyline = route['polyline'] as Map<String, dynamic>?;
      final encodedPolyline = polyline?['encodedPolyline'] as String? ?? '';
      
      List<PointLatLng> decodedPoints = [];
      if (encodedPolyline.isNotEmpty) {
        final polylinePoints = PolylinePoints();
        decodedPoints = polylinePoints.decodePolyline(encodedPolyline);
      }

      // Parse distance and duration
      final distanceMeters = (route['distanceMeters'] as num?)?.toDouble() ?? 0;
      final durationStr = route['duration'] as String? ?? '0s';
      // Duration comes as "123s" - parse seconds
      final durationSeconds = double.tryParse(durationStr.replaceAll('s', '')) ?? 0;

      // Parse steps/maneuvers
      final maneuvers = <RouteManeuver>[];
      final legs = route['legs'] as List<dynamic>?;
      
      if (legs != null && legs.isNotEmpty) {
        final leg = legs[0] as Map<String, dynamic>;
        final steps = leg['steps'] as List<dynamic>? ?? [];
        
        for (int i = 0; i < steps.length; i++) {
          final step = steps[i] as Map<String, dynamic>;
          
          final navInstruction = step['navigationInstruction'] as Map<String, dynamic>?;
          final instruction = navInstruction?['instructions'] as String? ?? 'Continue';
          final maneuverType = navInstruction?['maneuver'] as String? ?? 'STRAIGHT';
          
          final startLoc = step['startLocation'] as Map<String, dynamic>?;
          final endLoc = step['endLocation'] as Map<String, dynamic>?;
          final stepDistance = (step['distanceMeters'] as num?)?.toDouble() ?? 0;
          
          // Estimate step duration based on walking speed
          final stepDuration = stepDistance / 1.4; // 1.4 m/s walking speed
          
          maneuvers.add(RouteManeuver(
            instruction: instruction,
            maneuverType: _normalizeManeuverType(maneuverType),
            distanceMeters: stepDistance,
            durationSeconds: stepDuration,
            startLat: (startLoc?['latLng']?['latitude'] as num?)?.toDouble() ?? originLat,
            startLon: (startLoc?['latLng']?['longitude'] as num?)?.toDouble() ?? originLon,
            endLat: (endLoc?['latLng']?['latitude'] as num?)?.toDouble() ?? destLat,
            endLon: (endLoc?['latLng']?['longitude'] as num?)?.toDouble() ?? destLon,
          ));
        }
      }

      print('RoutingService: Routes API success! ${decodedPoints.length} points, ${maneuvers.length} steps');

      return RouteResult(
        polylinePoints: decodedPoints,
        maneuvers: maneuvers,
        totalDistanceMeters: distanceMeters,
        totalDurationSeconds: durationSeconds,
      );
    } catch (e) {
      print('RoutingService: Routes API exception: $e');
      return RouteResult(
        polylinePoints: [],
        maneuvers: [],
        totalDistanceMeters: 0,
        totalDurationSeconds: 0,
        errorMessage: 'Routes API exception: $e',
      );
    }
  }

  /// Use the legacy Directions API
  Future<RouteResult> _getRouteFromDirectionsAPI(
    double originLat,
    double originLon,
    double destLat,
    double destLon,
  ) async {
    try {
      final uri = Uri.parse(_directionsBaseUrl).replace(queryParameters: {
        'origin': '$originLat,$originLon',
        'destination': '$destLat,$destLon',
        'mode': 'walking',
        'key': _apiKey,
      });
      
      print('RoutingService: Calling Directions API...');

      final response = await http.get(uri);

      if (response.statusCode != 200) {
        print('RoutingService: Directions API error ${response.statusCode}');
        return RouteResult(
          polylinePoints: [],
          maneuvers: [],
          totalDistanceMeters: 0,
          totalDurationSeconds: 0,
          errorMessage: 'Directions API error: ${response.statusCode}',
        );
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      print('RoutingService: Directions API status: ${data['status']}');
      
      if (data['status'] != 'OK') {
        print('RoutingService: Directions API returned ${data['status']}: ${data['error_message'] ?? 'no message'}');
        return RouteResult(
          polylinePoints: [],
          maneuvers: [],
          totalDistanceMeters: 0,
          totalDurationSeconds: 0,
          errorMessage: 'Directions API: ${data['status']}',
        );
      }

      final routes = data['routes'] as List<dynamic>;
      if (routes.isEmpty) {
        return RouteResult(
          polylinePoints: [],
          maneuvers: [],
          totalDistanceMeters: 0,
          totalDurationSeconds: 0,
          errorMessage: 'No routes found',
        );
      }

      final route = routes[0] as Map<String, dynamic>;
      final legs = route['legs'] as List<dynamic>;
      
      if (legs.isEmpty) {
        return RouteResult(
          polylinePoints: [],
          maneuvers: [],
          totalDistanceMeters: 0,
          totalDurationSeconds: 0,
          errorMessage: 'No route legs found',
        );
      }

      final leg = legs[0] as Map<String, dynamic>;

      // Decode polyline
      final overviewPolyline = route['overview_polyline'] as Map<String, dynamic>;
      final encodedPolyline = overviewPolyline['points'] as String;
      
      final polylinePoints = PolylinePoints();
      final decodedPoints = polylinePoints.decodePolyline(encodedPolyline);

      // Parse steps/maneuvers
      final steps = leg['steps'] as List<dynamic>;
      final maneuvers = <RouteManeuver>[];

      for (final step in steps) {
        final stepData = step as Map<String, dynamic>;
        
        final startLocation = stepData['start_location'] as Map<String, dynamic>;
        final endLocation = stepData['end_location'] as Map<String, dynamic>;
        final distance = stepData['distance'] as Map<String, dynamic>;
        final duration = stepData['duration'] as Map<String, dynamic>;
        
        // Get maneuver type
        String maneuverType = 'straight';
        if (stepData.containsKey('maneuver')) {
          maneuverType = stepData['maneuver'] as String;
        }

        // Get HTML instructions and strip HTML tags
        String instruction = stepData['html_instructions'] as String? ?? '';
        instruction = instruction.replaceAll(RegExp(r'<[^>]*>'), ' ').trim();
        instruction = instruction.replaceAll(RegExp(r'\s+'), ' ');

        maneuvers.add(RouteManeuver(
          instruction: instruction,
          maneuverType: maneuverType,
          distanceMeters: (distance['value'] as num).toDouble(),
          durationSeconds: (duration['value'] as num).toDouble(),
          startLat: (startLocation['lat'] as num).toDouble(),
          startLon: (startLocation['lng'] as num).toDouble(),
          endLat: (endLocation['lat'] as num).toDouble(),
          endLon: (endLocation['lng'] as num).toDouble(),
        ));
      }

      // Get totals
      final totalDistance = leg['distance'] as Map<String, dynamic>;
      final totalDuration = leg['duration'] as Map<String, dynamic>;

      print('RoutingService: Directions API success! ${decodedPoints.length} points');

      return RouteResult(
        polylinePoints: decodedPoints,
        maneuvers: maneuvers,
        totalDistanceMeters: (totalDistance['value'] as num).toDouble(),
        totalDurationSeconds: (totalDuration['value'] as num).toDouble(),
      );
    } catch (e) {
      print('RoutingService: Directions API exception: $e');
      return RouteResult(
        polylinePoints: [],
        maneuvers: [],
        totalDistanceMeters: 0,
        totalDurationSeconds: 0,
        errorMessage: 'Directions API exception: $e',
      );
    }
  }

  /// Normalize maneuver type from Routes API format to common format
  String _normalizeManeuverType(String maneuver) {
    switch (maneuver.toUpperCase()) {
      case 'TURN_LEFT':
        return 'turn-left';
      case 'TURN_RIGHT':
        return 'turn-right';
      case 'TURN_SLIGHT_LEFT':
        return 'turn-slight-left';
      case 'TURN_SLIGHT_RIGHT':
        return 'turn-slight-right';
      case 'TURN_SHARP_LEFT':
        return 'turn-sharp-left';
      case 'TURN_SHARP_RIGHT':
        return 'turn-sharp-right';
      case 'UTURN_LEFT':
      case 'UTURN_RIGHT':
        return 'uturn';
      case 'STRAIGHT':
        return 'straight';
      case 'DEPART':
        return 'depart';
      case 'ARRIVE':
        return 'arrive';
      default:
        return 'straight';
    }
  }

  /// Simple fallback route (straight line) when API is unavailable
  RouteResult _getFallbackRoute(
    double originLat,
    double originLon,
    double destLat,
    double destLon,
  ) {
    print('RoutingService: Using fallback straight-line route');
    // Create simple straight-line route with interpolated points
    final points = <PointLatLng>[];
    const numPoints = 20;
    
    for (int i = 0; i <= numPoints; i++) {
      final t = i / numPoints;
      points.add(PointLatLng(
        originLat + (destLat - originLat) * t,
        originLon + (destLon - originLon) * t,
      ));
    }

    // Estimate distance using haversine
    final distance = _haversineDistance(originLat, originLon, destLat, destLon);
    
    // Assume walking speed of 1.4 m/s (5 km/h)
    final duration = distance / 1.4;

    return RouteResult(
      polylinePoints: points,
      maneuvers: [
        RouteManeuver(
          instruction: 'Head towards destination',
          maneuverType: 'depart',
          distanceMeters: distance,
          durationSeconds: duration,
          startLat: originLat,
          startLon: originLon,
          endLat: destLat,
          endLon: destLon,
        ),
        RouteManeuver(
          instruction: 'Arrive at destination',
          maneuverType: 'arrive',
          distanceMeters: 0,
          durationSeconds: 0,
          startLat: destLat,
          startLon: destLon,
          endLat: destLat,
          endLon: destLon,
        ),
      ],
      totalDistanceMeters: distance,
      totalDurationSeconds: duration,
    );
  }

  double _haversineDistance(double lat1, double lon1, double lat2, double lon2) {
    const R = 6371000.0; // Earth radius in meters
    final dLat = (lat2 - lat1) * pi / 180;
    final dLon = (lon2 - lon1) * pi / 180;
    final lat1Rad = lat1 * pi / 180;
    final lat2Rad = lat2 * pi / 180;
    
    final a = sin(dLat / 2) * sin(dLat / 2) +
        cos(lat1Rad) * cos(lat2Rad) *
            sin(dLon / 2) * sin(dLon / 2);
    final c = 2 * atan2(sqrt(a), sqrt(1 - a));
    return R * c;
  }
}
