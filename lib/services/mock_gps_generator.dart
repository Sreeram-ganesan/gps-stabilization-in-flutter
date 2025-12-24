import 'dart:async';
import 'dart:math';

/// Generates mock GPS data for testing in simulator
/// Simulates walking along a path with realistic GPS noise
class MockGpsGenerator {
  final Random _random = Random();
  Timer? _timer;
  
  // NYC Times Square default
  final double startLat;
  final double startLon;
  final double noiseLevel; // meters
  
  int _step = 0;
  final List<(double lat, double lon)> _truePath = [];
  
  MockGpsGenerator({
    this.startLat = 40.7580,
    this.startLon = -73.9855,
    this.noiseLevel = 10.0,
  }) {
    _generatePath();
  }
  
  /// Generate a walking path (simple grid pattern)
  void _generatePath() {
    _truePath.clear();
    
    // Walk in a square pattern (~200m per side)
    const metersPerDegLat = 111000.0;
    final metersPerDegLon = 111000.0 * cos(startLat * pi / 180);
    
    double lat = startLat;
    double lon = startLon;
    
    // 50 points per side, ~4m per step (walking pace)
    const pointsPerSide = 50;
    const stepMeters = 4.0;
    
    // Walk east
    for (int i = 0; i < pointsPerSide; i++) {
      lon += stepMeters / metersPerDegLon;
      _truePath.add((lat, lon));
    }
    
    // Walk north
    for (int i = 0; i < pointsPerSide; i++) {
      lat += stepMeters / metersPerDegLat;
      _truePath.add((lat, lon));
    }
    
    // Walk west
    for (int i = 0; i < pointsPerSide; i++) {
      lon -= stepMeters / metersPerDegLon;
      _truePath.add((lat, lon));
    }
    
    // Walk south (back to start)
    for (int i = 0; i < pointsPerSide; i++) {
      lat -= stepMeters / metersPerDegLat;
      _truePath.add((lat, lon));
    }
  }
  
  /// Get the next mock GPS reading with noise
  ({double lat, double lon, double accuracy, double trueLat, double trueLon}) nextReading() {
    final truePos = _truePath[_step % _truePath.length];
    _step++;
    
    // Add Gaussian noise
    double noiseLat = _gaussianNoise() * noiseLevel / 111000.0;
    double noiseLon = _gaussianNoise() * noiseLevel / (111000.0 * cos(truePos.$1 * pi / 180));
    
    // Occasional large error (multipath simulation)
    if (_random.nextDouble() < 0.1) {
      final jumpMeters = 15.0 + _random.nextDouble() * 25.0;
      final angle = _random.nextDouble() * 2 * pi;
      noiseLat += jumpMeters * cos(angle) / 111000.0;
      noiseLon += jumpMeters * sin(angle) / (111000.0 * cos(truePos.$1 * pi / 180));
    }
    
    // Report accuracy (varies)
    final accuracy = noiseLevel * (0.5 + _random.nextDouble());
    
    return (
      lat: truePos.$1 + noiseLat,
      lon: truePos.$2 + noiseLon,
      accuracy: accuracy,
      trueLat: truePos.$1,
      trueLon: truePos.$2,
    );
  }
  
  /// Start generating readings at regular intervals
  Stream<({double lat, double lon, double accuracy, double trueLat, double trueLon})> startStream({
    Duration interval = const Duration(seconds: 1),
  }) {
    final controller = StreamController<({double lat, double lon, double accuracy, double trueLat, double trueLon})>();
    
    _timer = Timer.periodic(interval, (_) {
      if (!controller.isClosed) {
        controller.add(nextReading());
      }
    });
    
    controller.onCancel = () {
      _timer?.cancel();
    };
    
    return controller.stream;
  }
  
  /// Stop generating
  void stop() {
    _timer?.cancel();
  }
  
  /// Gaussian random number (Box-Muller transform)
  double _gaussianNoise() {
    final u1 = _random.nextDouble();
    final u2 = _random.nextDouble();
    return sqrt(-2 * log(u1)) * cos(2 * pi * u2);
  }
  
  /// Get all true path points
  List<(double lat, double lon)> get truePath => List.unmodifiable(_truePath);
  
  /// Reset to start
  void reset() {
    _step = 0;
  }
}
