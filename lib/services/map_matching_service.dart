import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Represents a GPS coordinate for map matching
class GpsPoint {
  final double latitude;
  final double longitude;
  final DateTime? timestamp;
  final double? accuracy;

  GpsPoint({
    required this.latitude,
    required this.longitude,
    this.timestamp,
    this.accuracy,
  });
}

/// Result of map matching - snapped to road network
class MatchedPoint {
  final double latitude;
  final double longitude;
  final String? roadName;
  final double confidence;

  MatchedPoint({
    required this.latitude,
    required this.longitude,
    this.roadName,
    required this.confidence,
  });
}

/// Result of a map matching request
class MapMatchingResult {
  final List<MatchedPoint> matchedPoints;
  final List<List<double>> routeGeometry;
  final double confidence;
  final String? errorMessage;

  MapMatchingResult({
    required this.matchedPoints,
    required this.routeGeometry,
    required this.confidence,
    this.errorMessage,
  });

  bool get isSuccess => errorMessage == null && matchedPoints.isNotEmpty;
}

/// Service for snapping GPS traces to road network using Mapbox Map Matching API
/// 
/// Free tier: 100,000 requests/month
/// API docs: https://docs.mapbox.com/api/navigation/map-matching/
class MapMatchingService {
  static const String _baseUrl = 'https://api.mapbox.com/matching/v5';
  static const String _profile = 'mapbox/walking';
  
  // Buffer for batching GPS points
  final List<GpsPoint> _pointBuffer = [];
  static const int _minPointsForMatch = 3;
  static const int _maxPointsPerRequest = 100;
  
  String get _accessToken => dotenv.env['MAPBOX_ACCESS_TOKEN'] ?? '';

  /// Add a GPS point to the buffer
  void addPoint(GpsPoint point) {
    _pointBuffer.add(point);
    
    // Keep buffer size manageable
    if (_pointBuffer.length > _maxPointsPerRequest) {
      _pointBuffer.removeAt(0);
    }
  }

  /// Clear the point buffer
  void clearBuffer() {
    _pointBuffer.clear();
  }

  /// Get current buffer size
  int get bufferSize => _pointBuffer.length;

  /// Check if we have enough points for matching
  bool get canMatch => _pointBuffer.length >= _minPointsForMatch;

  /// Snap a single point to the nearest road
  /// Uses the last few points for context
  Future<MatchedPoint?> snapSinglePoint(GpsPoint point) async {
    addPoint(point);
    
    if (!canMatch) {
      return null;
    }

    // Use last 5 points for context
    final pointsToMatch = _pointBuffer.length <= 5 
        ? _pointBuffer 
        : _pointBuffer.sublist(_pointBuffer.length - 5);

    final result = await matchPoints(pointsToMatch);
    
    if (result.isSuccess && result.matchedPoints.isNotEmpty) {
      // Return the last matched point (corresponds to current position)
      return result.matchedPoints.last;
    }
    
    return null;
  }

  /// Match a list of GPS points to the road network
  Future<MapMatchingResult> matchPoints(List<GpsPoint> points) async {
    print('MapMatchingService: Matching ${points.length} points');
    
    if (points.length < 2) {
      return MapMatchingResult(
        matchedPoints: [],
        routeGeometry: [],
        confidence: 0,
        errorMessage: 'Need at least 2 points for map matching',
      );
    }

    if (_accessToken.isEmpty || _accessToken == 'your_mapbox_token_here') {
      print('MapMatchingService: No Mapbox token configured');
      return MapMatchingResult(
        matchedPoints: [],
        routeGeometry: [],
        confidence: 0,
        errorMessage: 'Mapbox access token not configured',
      );
    }
    
    print('MapMatchingService: Token present, making API call...');

    try {
      // Build coordinates string: lon,lat;lon,lat;...
      final coordinates = points
          .map((p) => '${p.longitude.toStringAsFixed(6)},${p.latitude.toStringAsFixed(6)}')
          .join(';');

      // Build radiuses (search radius for each point based on accuracy)
      final radiuses = points
          .map((p) => (p.accuracy ?? 25).clamp(5, 50).round().toString())
          .join(';');

      // Build timestamps if available
      String? timestamps;
      if (points.every((p) => p.timestamp != null)) {
        timestamps = points
            .map((p) => (p.timestamp!.millisecondsSinceEpoch ~/ 1000).toString())
            .join(';');
      }

      // Build URL
      final queryParams = {
        'access_token': _accessToken,
        'geometries': 'geojson',
        'radiuses': radiuses,
        'steps': 'false',
        'overview': 'full',
        'tidy': 'true', // Remove redundant points
      };

      if (timestamps != null) {
        queryParams['timestamps'] = timestamps;
      }

      final uri = Uri.parse('$_baseUrl/$_profile/$coordinates')
          .replace(queryParameters: queryParams);

      final response = await http.get(uri);

      if (response.statusCode != 200) {
        return MapMatchingResult(
          matchedPoints: [],
          routeGeometry: [],
          confidence: 0,
          errorMessage: 'API error: ${response.statusCode} - ${response.body}',
        );
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      
      if (data['code'] != 'Ok') {
        return MapMatchingResult(
          matchedPoints: [],
          routeGeometry: [],
          confidence: 0,
          errorMessage: 'Mapbox error: ${data['code']} - ${data['message'] ?? 'Unknown'}',
        );
      }

      final matchings = data['matchings'] as List<dynamic>?;
      final tracepoints = data['tracepoints'] as List<dynamic>?;

      if (matchings == null || matchings.isEmpty) {
        return MapMatchingResult(
          matchedPoints: [],
          routeGeometry: [],
          confidence: 0,
          errorMessage: 'No matching found for these points',
        );
      }

      // Parse matched points from tracepoints
      final matchedPoints = <MatchedPoint>[];
      if (tracepoints != null) {
        for (final tp in tracepoints) {
          if (tp == null) continue; // Point couldn't be matched
          
          final location = tp['location'] as List<dynamic>;
          matchedPoints.add(MatchedPoint(
            longitude: (location[0] as num).toDouble(),
            latitude: (location[1] as num).toDouble(),
            roadName: tp['name'] as String?,
            confidence: 1.0,
          ));
        }
      }

      // Parse route geometry
      final routeGeometry = <List<double>>[];
      final firstMatching = matchings[0];
      final geometry = firstMatching['geometry'] as Map<String, dynamic>?;
      if (geometry != null && geometry['type'] == 'LineString') {
        final coords = geometry['coordinates'] as List<dynamic>;
        for (final coord in coords) {
          final c = coord as List<dynamic>;
          routeGeometry.add([
            (c[1] as num).toDouble(), // lat
            (c[0] as num).toDouble(), // lon
          ]);
        }
      }

      // Calculate confidence from matching confidence
      final confidence = (firstMatching['confidence'] as num?)?.toDouble() ?? 0.0;

      return MapMatchingResult(
        matchedPoints: matchedPoints,
        routeGeometry: routeGeometry,
        confidence: confidence,
      );
    } catch (e) {
      return MapMatchingResult(
        matchedPoints: [],
        routeGeometry: [],
        confidence: 0,
        errorMessage: 'Exception: $e',
      );
    }
  }

  /// Batch match points for efficiency (call less frequently)
  Future<MapMatchingResult> matchBufferedPoints() async {
    if (!canMatch) {
      return MapMatchingResult(
        matchedPoints: [],
        routeGeometry: [],
        confidence: 0,
        errorMessage: 'Not enough points in buffer',
      );
    }

    return matchPoints(List.from(_pointBuffer));
  }
}
