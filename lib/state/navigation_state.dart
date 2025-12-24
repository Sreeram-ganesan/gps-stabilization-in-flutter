import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_polyline_points/flutter_polyline_points.dart';

import '../filters/kalman_filter.dart';
import '../filters/heading_stabilizer.dart';
import '../filters/coordinate_utils.dart';
import '../services/map_matching_service.dart';
import '../services/routing_service.dart';

/// Represents a GPS position with both raw and processed versions
class TrackedPosition {
  final Position raw;
  final double? kalmanLat;
  final double? kalmanLon;
  final double? stabilizedHeading;
  final double? mapMatchedLat;
  final double? mapMatchedLon;
  final String? roadName;
  final DateTime timestamp;

  TrackedPosition({
    required this.raw,
    this.kalmanLat,
    this.kalmanLon,
    this.stabilizedHeading,
    this.mapMatchedLat,
    this.mapMatchedLon,
    this.roadName,
    required this.timestamp,
  });

  /// Get effective latitude based on enabled filters
  double getEffectiveLat({
    required bool kalmanEnabled,
    required bool mapMatchingEnabled,
  }) {
    if (mapMatchingEnabled && mapMatchedLat != null) {
      return mapMatchedLat!;
    }
    if (kalmanEnabled && kalmanLat != null) {
      return kalmanLat!;
    }
    return raw.latitude;
  }

  /// Get effective longitude based on enabled filters
  double getEffectiveLon({
    required bool kalmanEnabled,
    required bool mapMatchingEnabled,
  }) {
    if (mapMatchingEnabled && mapMatchedLon != null) {
      return mapMatchedLon!;
    }
    if (kalmanEnabled && kalmanLon != null) {
      return kalmanLon!;
    }
    return raw.longitude;
  }

  /// Get effective heading based on enabled filters
  double getEffectiveHeading({required bool headingEnabled}) {
    if (headingEnabled && stabilizedHeading != null) {
      return stabilizedHeading!;
    }
    return raw.heading;
  }
}

/// Main state manager for navigation with filter toggles
class NavigationState extends ChangeNotifier {
  // Filter toggles
  bool _kalmanFilterEnabled = true;
  bool _headingStabilizerEnabled = true;
  bool _mapMatchingEnabled = false; // Off by default (requires API calls)
  bool _showRawGpsMarker = true;
  bool _showStabilizedMarker = true;
  
  // Services
  final KalmanFilter _kalmanFilter = KalmanFilter();
  final HeadingStabilizer _headingStabilizer = HeadingStabilizer();
  final MapMatchingService _mapMatchingService = MapMatchingService();
  final RoutingService _routingService = RoutingService();
  
  // Position tracking
  TrackedPosition? _currentPosition;
  final List<TrackedPosition> _positionHistory = [];
  static const int _maxHistorySize = 500;
  
  // Route and navigation
  RouteResult? _currentRoute;
  PointLatLng? _destination;
  int _currentManeuverIndex = 0;
  bool _isNavigating = false;
  
  // Statistics
  double _totalRawDistance = 0;
  double _totalStabilizedDistance = 0;
  Position? _lastRawPosition;
  
  // Map matching batch counter
  int _gpsSinceLastMatch = 0;
  static const int _matchEveryNPoints = 5;
  
  // Location stream
  StreamSubscription<Position>? _locationSubscription;
  bool _isTracking = false;
  
  // Getters
  bool get kalmanFilterEnabled => _kalmanFilterEnabled;
  bool get headingStabilizerEnabled => _headingStabilizerEnabled;
  bool get mapMatchingEnabled => _mapMatchingEnabled;
  bool get showRawGpsMarker => _showRawGpsMarker;
  bool get showStabilizedMarker => _showStabilizedMarker;
  
  TrackedPosition? get currentPosition => _currentPosition;
  List<TrackedPosition> get positionHistory => List.unmodifiable(_positionHistory);
  
  RouteResult? get currentRoute => _currentRoute;
  PointLatLng? get destination => _destination;
  bool get isNavigating => _isNavigating;
  bool get isTracking => _isTracking;
  int get currentManeuverIndex => _currentManeuverIndex;
  
  RouteManeuver? get currentManeuver {
    if (_currentRoute == null || 
        _currentManeuverIndex >= _currentRoute!.maneuvers.length) {
      return null;
    }
    return _currentRoute!.maneuvers[_currentManeuverIndex];
  }
  
  double get totalRawDistance => _totalRawDistance;
  double get totalStabilizedDistance => _totalStabilizedDistance;
  
  /// Calculate distance saved by stabilization
  double get distanceSaved {
    if (_totalRawDistance == 0) return 0;
    return _totalRawDistance - _totalStabilizedDistance;
  }
  
  /// Calculate percentage improvement
  double get improvementPercent {
    if (_totalRawDistance == 0) return 0;
    return (distanceSaved / _totalRawDistance) * 100;
  }

  // Toggle methods
  void toggleKalmanFilter() {
    _kalmanFilterEnabled = !_kalmanFilterEnabled;
    notifyListeners();
  }
  
  void toggleHeadingStabilizer() {
    _headingStabilizerEnabled = !_headingStabilizerEnabled;
    notifyListeners();
  }
  
  void toggleMapMatching() {
    _mapMatchingEnabled = !_mapMatchingEnabled;
    if (!_mapMatchingEnabled) {
      _mapMatchingService.clearBuffer();
    }
    notifyListeners();
  }
  
  void toggleShowRawGps() {
    _showRawGpsMarker = !_showRawGpsMarker;
    notifyListeners();
  }
  
  void toggleShowStabilized() {
    _showStabilizedMarker = !_showStabilizedMarker;
    notifyListeners();
  }

  /// Start tracking GPS location
  Future<bool> startTracking() async {
    // Check if location services are enabled
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      print('GPS Stabilizer: Location services are disabled');
      return false;
    }

    // Check and request permissions
    LocationPermission permission = await Geolocator.checkPermission();
    print('GPS Stabilizer: Current permission status: $permission');
    
    if (permission == LocationPermission.denied) {
      print('GPS Stabilizer: Requesting location permission...');
      permission = await Geolocator.requestPermission();
      print('GPS Stabilizer: Permission after request: $permission');
      if (permission == LocationPermission.denied) {
        print('GPS Stabilizer: Permission denied by user');
        return false;
      }
    }
    
    if (permission == LocationPermission.deniedForever) {
      print('GPS Stabilizer: Permission permanently denied. User needs to enable in settings.');
      return false;
    }

    print('GPS Stabilizer: Permission granted, starting location stream...');

    // Reset state
    _kalmanFilter.reset();
    _headingStabilizer.reset();
    _mapMatchingService.clearBuffer();
    _positionHistory.clear();
    _totalRawDistance = 0;
    _totalStabilizedDistance = 0;
    _lastRawPosition = null;
    _gpsSinceLastMatch = 0;

    // Start listening to location updates
    _locationSubscription = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 2, // Update every 2 meters
      ),
    ).listen(_processPosition);

    _isTracking = true;
    notifyListeners();
    return true;
  }

  /// Stop tracking GPS location
  void stopTracking() {
    _locationSubscription?.cancel();
    _locationSubscription = null;
    _isTracking = false;
    notifyListeners();
  }

  /// Process incoming GPS position
  Future<void> _processPosition(Position position) async {
    final now = DateTime.now();
    
    // Debug logging
    print('GPS Update: ${position.latitude.toStringAsFixed(6)}, ${position.longitude.toStringAsFixed(6)} '
          'accuracy: ${position.accuracy.toStringAsFixed(1)}m speed: ${position.speed.toStringAsFixed(1)}m/s '
          'heading: ${position.heading.toStringAsFixed(0)}°');
    
    // Calculate dt since last update
    double dt = 1.0;
    if (_lastRawPosition != null) {
      dt = (position.timestamp.millisecondsSinceEpoch - 
            _lastRawPosition!.timestamp.millisecondsSinceEpoch) / 1000.0;
      if (dt <= 0) dt = 1.0;
      if (dt > 10) dt = 10.0; // Cap at 10 seconds
    }

    // Apply Kalman filter
    double? kalmanLat, kalmanLon;
    if (_kalmanFilterEnabled) {
      // Simple exponential moving average for position smoothing
      // This is more stable than full Kalman for GPS which already has filtering
      const double alpha = 0.3; // Smoothing factor (0-1, lower = smoother)
      
      if (_lastRawPosition != null) {
        // Exponential smoothing
        kalmanLat = position.latitude * alpha + _lastRawPosition!.latitude * (1 - alpha);
        kalmanLon = position.longitude * alpha + _lastRawPosition!.longitude * (1 - alpha);
        
        // Adjust smoothing based on movement
        final moved = Geolocator.distanceBetween(
          _lastRawPosition!.latitude, _lastRawPosition!.longitude,
          position.latitude, position.longitude,
        );
        
        // If we moved significantly, trust new position more
        if (moved > 5) {
          kalmanLat = position.latitude * 0.6 + kalmanLat * 0.4;
          kalmanLon = position.longitude * 0.6 + kalmanLon * 0.4;
        }
      } else {
        kalmanLat = position.latitude;
        kalmanLon = position.longitude;
      }
      
      print('Kalman: raw(${position.latitude.toStringAsFixed(6)}, ${position.longitude.toStringAsFixed(6)}) '
            '-> smoothed(${kalmanLat.toStringAsFixed(6)}, ${kalmanLon.toStringAsFixed(6)})');
    }

    // Apply heading stabilizer
    double? stabilizedHeading;
    if (_headingStabilizerEnabled) {
      // Calculate velocity components
      double velocityX = 0;
      double velocityY = 0;
      if (_lastRawPosition != null && dt > 0) {
        // Approximate velocity in m/s (east, north)
        final dLat = position.latitude - _lastRawPosition!.latitude;
        final dLon = position.longitude - _lastRawPosition!.longitude;
        velocityY = dLat * 111320 / dt;  // north velocity
        velocityX = dLon * 111320 * _cos(position.latitude * 3.141592653589793 / 180) / dt;  // east velocity
      }
      
      stabilizedHeading = _headingStabilizer.stabilize(
        compassHeading: position.heading,
        velocityX: velocityX,
        velocityY: velocityY,
      );
    }

    // Apply map matching (batched)
    double? mapMatchedLat, mapMatchedLon;
    String? roadName;
    if (_mapMatchingEnabled) {
      _gpsSinceLastMatch++;
      
      _mapMatchingService.addPoint(GpsPoint(
        latitude: kalmanLat ?? position.latitude,
        longitude: kalmanLon ?? position.longitude,
        timestamp: position.timestamp,
        accuracy: position.accuracy,
      ));
      
      if (_gpsSinceLastMatch >= _matchEveryNPoints && 
          _mapMatchingService.canMatch) {
        _gpsSinceLastMatch = 0;
        
        final matchResult = await _mapMatchingService.matchBufferedPoints();
        if (matchResult.isSuccess && matchResult.matchedPoints.isNotEmpty) {
          final lastMatched = matchResult.matchedPoints.last;
          mapMatchedLat = lastMatched.latitude;
          mapMatchedLon = lastMatched.longitude;
          roadName = lastMatched.roadName;
        }
      }
    }

    // Create tracked position
    final trackedPosition = TrackedPosition(
      raw: position,
      kalmanLat: kalmanLat,
      kalmanLon: kalmanLon,
      stabilizedHeading: stabilizedHeading,
      mapMatchedLat: mapMatchedLat,
      mapMatchedLon: mapMatchedLon,
      roadName: roadName,
      timestamp: now,
    );

    // Update statistics
    if (_lastRawPosition != null) {
      final rawDist = haversineDistance(
        _lastRawPosition!.latitude,
        _lastRawPosition!.longitude,
        position.latitude,
        position.longitude,
      );
      _totalRawDistance += rawDist;
      
      final stabLat = trackedPosition.getEffectiveLat(
        kalmanEnabled: _kalmanFilterEnabled,
        mapMatchingEnabled: _mapMatchingEnabled,
      );
      final stabLon = trackedPosition.getEffectiveLon(
        kalmanEnabled: _kalmanFilterEnabled,
        mapMatchingEnabled: _mapMatchingEnabled,
      );
      
      if (_positionHistory.isNotEmpty) {
        final lastStab = _positionHistory.last;
        final stabDist = haversineDistance(
          lastStab.getEffectiveLat(
            kalmanEnabled: _kalmanFilterEnabled,
            mapMatchingEnabled: _mapMatchingEnabled,
          ),
          lastStab.getEffectiveLon(
            kalmanEnabled: _kalmanFilterEnabled,
            mapMatchingEnabled: _mapMatchingEnabled,
          ),
          stabLat,
          stabLon,
        );
        _totalStabilizedDistance += stabDist;
      }
    }

    // Update navigation progress
    if (_isNavigating && _currentRoute != null && _currentPosition != null) {
      _updateNavigationProgress();
    }

    // Store position
    _currentPosition = trackedPosition;
    _positionHistory.add(trackedPosition);
    _lastRawPosition = position;
    
    // Trim history
    if (_positionHistory.length > _maxHistorySize) {
      _positionHistory.removeAt(0);
    }

    notifyListeners();
  }

  double _cos(double x) {
    // Simple cosine approximation
    x = x % 6.283185307179586;
    if (x < 0) x += 6.283185307179586;
    if (x > 3.141592653589793) x -= 6.283185307179586;
    
    double x2 = x * x;
    return 1 - x2/2 + x2*x2/24 - x2*x2*x2/720;
  }

  /// Set destination and fetch route
  Future<bool> setDestination(double lat, double lon) async {
    if (_currentPosition == null) {
      return false;
    }

    _destination = PointLatLng(lat, lon);
    
    print('NavigationState: Fetching route to destination ($lat, $lon)');
    
    final route = await _routingService.getWalkingRoute(
      originLat: _currentPosition!.raw.latitude,
      originLon: _currentPosition!.raw.longitude,
      destLat: lat,
      destLon: lon,
    );

    print('NavigationState: Route result - success: ${route.isSuccess}, error: ${route.errorMessage}, points: ${route.polylinePoints.length}');

    if (route.isSuccess) {
      _currentRoute = route;
      _currentManeuverIndex = 0;
      _isNavigating = true;
      notifyListeners();
      print('NavigationState: Navigation started successfully');
      return true;
    }

    print('NavigationState: Route fetch failed - ${route.errorMessage}');
    return false;
  }

  /// Clear destination and stop navigation
  void clearNavigation() {
    _destination = null;
    _currentRoute = null;
    _isNavigating = false;
    _currentManeuverIndex = 0;
    notifyListeners();
  }

  /// Update navigation progress based on current position
  void _updateNavigationProgress() {
    if (_currentRoute == null || !_isNavigating) return;
    
    final maneuvers = _currentRoute!.maneuvers;
    if (_currentManeuverIndex >= maneuvers.length) {
      // Arrived
      return;
    }

    final currentManeuver = maneuvers[_currentManeuverIndex];
    final pos = _currentPosition!;
    
    final distToManeuver = haversineDistance(
      pos.raw.latitude,
      pos.raw.longitude,
      currentManeuver.endLat,
      currentManeuver.endLon,
    );

    // If within 15m of maneuver end, advance to next
    if (distToManeuver < 15 && _currentManeuverIndex < maneuvers.length - 1) {
      _currentManeuverIndex++;
      notifyListeners();
    }

    // Check if arrived at destination
    if (_destination != null) {
      final distToDest = haversineDistance(
        pos.raw.latitude,
        pos.raw.longitude,
        _destination!.latitude,
        _destination!.longitude,
      );
      
      if (distToDest < 20) {
        // Arrived!
        _isNavigating = false;
        notifyListeners();
      }
    }
  }

  /// Get distance to current maneuver
  double? getDistanceToManeuver() {
    if (_currentPosition == null || currentManeuver == null) return null;
    
    return haversineDistance(
      _currentPosition!.raw.latitude,
      _currentPosition!.raw.longitude,
      currentManeuver!.startLat,
      currentManeuver!.startLon,
    );
  }

  /// Get distance to destination
  double? getDistanceToDestination() {
    if (_currentPosition == null || _destination == null) return null;
    
    return haversineDistance(
      _currentPosition!.raw.latitude,
      _currentPosition!.raw.longitude,
      _destination!.latitude,
      _destination!.longitude,
    );
  }

  /// Reset all state
  void reset() {
    stopTracking();
    clearNavigation();
    _positionHistory.clear();
    _currentPosition = null;
    _totalRawDistance = 0;
    _totalStabilizedDistance = 0;
    _kalmanFilter.reset();
    _headingStabilizer.reset();
    _mapMatchingService.clearBuffer();
    notifyListeners();
  }

  @override
  void dispose() {
    stopTracking();
    super.dispose();
  }
}
