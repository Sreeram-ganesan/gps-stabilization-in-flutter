import 'dart:async';
import 'dart:math';

import 'package:geolocator/geolocator.dart';

import '../filters/coordinate_utils.dart';
import '../filters/kalman_filter.dart';
import '../filters/heading_stabilizer.dart';

/// Stabilized GPS position
class StabilizedPosition {
  final double latitude;
  final double longitude;
  final double heading; // degrees, 0-360
  final double speed; // m/s
  final double accuracy; // meters (estimated after filtering)
  final DateTime timestamp;
  
  // Raw values for comparison
  final double rawLatitude;
  final double rawLongitude;
  final double rawAccuracy;
  
  const StabilizedPosition({
    required this.latitude,
    required this.longitude,
    required this.heading,
    required this.speed,
    required this.accuracy,
    required this.timestamp,
    required this.rawLatitude,
    required this.rawLongitude,
    required this.rawAccuracy,
  });
  
  /// Distance from raw position in meters
  double get rawError => haversineDistance(
    rawLatitude, rawLongitude, latitude, longitude
  );
}

/// Location service with GPS stabilization
class StabilizedLocationService {
  final KalmanFilter _kalmanFilter;
  final HeadingStabilizer _headingStabilizer;
  
  LocalOrigin? _origin;
  StreamSubscription<Position>? _positionSubscription;
  final _positionController = StreamController<StabilizedPosition>.broadcast();
  
  StabilizedPosition? _lastPosition;
  
  StabilizedLocationService({
    double processNoise = 1.0,
    double measurementNoise = 10.0,
    double headingSmoothing = 0.3,
  }) : _kalmanFilter = KalmanFilter(
         processNoisePos: processNoise,
         processNoiseVel: processNoise * 2,
         measurementNoiseBase: measurementNoise,
       ),
       _headingStabilizer = HeadingStabilizer(
         smoothingFactor: headingSmoothing,
       );
  
  /// Stream of stabilized positions
  Stream<StabilizedPosition> get positionStream => _positionController.stream;
  
  /// Last known stabilized position
  StabilizedPosition? get lastPosition => _lastPosition;
  
  /// Start listening to GPS updates
  Future<void> startTracking() async {
    // Check permissions
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw Exception('Location services are disabled');
    }
    
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        throw Exception('Location permission denied');
      }
    }
    
    if (permission == LocationPermission.deniedForever) {
      throw Exception('Location permissions are permanently denied');
    }
    
    // Configure location settings for walking
    const locationSettings = LocationSettings(
      accuracy: LocationAccuracy.bestForNavigation,
      distanceFilter: 0, // Get all updates, we filter ourselves
    );
    
    // Reset filters
    _kalmanFilter.reset();
    _headingStabilizer.reset();
    _origin = null;
    
    // Start listening
    _positionSubscription = Geolocator.getPositionStream(
      locationSettings: locationSettings,
    ).listen(_processPosition);
  }
  
  /// Stop tracking
  void stopTracking() {
    _positionSubscription?.cancel();
    _positionSubscription = null;
  }
  
  /// Process a raw GPS position
  void _processPosition(Position position) {
    final timestamp = position.timestamp.millisecondsSinceEpoch / 1000.0;
    
    // Set origin from first position
    _origin ??= LocalOrigin(position.latitude, position.longitude);
    
    // Convert to local meters
    final (x, y) = _origin!.toLocalMeters(position.latitude, position.longitude);
    
    // Apply Kalman filter
    final kalmanState = _kalmanFilter.process(
      x: x,
      y: y,
      timestamp: timestamp,
      accuracyM: position.accuracy,
      headingDeg: position.heading,
    );
    
    // Stabilize heading
    final stableHeading = _headingStabilizer.stabilize(
      compassHeading: position.heading >= 0 ? position.heading : null,
      velocityX: kalmanState.vx,
      velocityY: kalmanState.vy,
    );
    
    // Convert back to lat/lon
    final (filteredLat, filteredLon) = _origin!.toLatLon(
      kalmanState.x, 
      kalmanState.y,
    );
    
    // Calculate speed
    final speed = sqrt(
      kalmanState.vx * kalmanState.vx + 
      kalmanState.vy * kalmanState.vy
    );
    
    // Create stabilized position
    final stabilized = StabilizedPosition(
      latitude: filteredLat,
      longitude: filteredLon,
      heading: stableHeading,
      speed: speed,
      accuracy: kalmanState.posVariance,
      timestamp: position.timestamp,
      rawLatitude: position.latitude,
      rawLongitude: position.longitude,
      rawAccuracy: position.accuracy,
    );
    
    _lastPosition = stabilized;
    _positionController.add(stabilized);
  }
  
  /// Inject a mock position (for testing)
  void injectMockPosition({
    required double latitude,
    required double longitude,
    double accuracy = 10.0,
    double heading = 0,
    double speed = 0,
  }) {
    final position = Position(
      latitude: latitude,
      longitude: longitude,
      accuracy: accuracy,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: heading,
      headingAccuracy: 0,
      speed: speed,
      speedAccuracy: 0,
      timestamp: DateTime.now(),
    );
    _processPosition(position);
  }
  
  /// Dispose resources
  void dispose() {
    stopTracking();
    _positionController.close();
  }
}
