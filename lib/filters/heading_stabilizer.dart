import 'dart:math';

/// Heading stabilizer to smooth compass/direction jitter
/// Uses low-pass filter with velocity-based heading when moving
class HeadingStabilizer {
  final double smoothingFactor; // 0-1, lower = more smoothing
  final double minSpeedForVelocityHeading; // m/s
  
  double? _lastHeading;
  
  HeadingStabilizer({
    this.smoothingFactor = 0.3,
    this.minSpeedForVelocityHeading = 0.5,
  });
  
  /// Reset the stabilizer
  void reset() {
    _lastHeading = null;
  }
  
  /// Stabilize heading
  /// 
  /// [compassHeading] - raw compass reading in degrees (0-360)
  /// [velocityX] - velocity east in m/s
  /// [velocityY] - velocity north in m/s
  /// 
  /// Returns stabilized heading in degrees (0-360)
  double stabilize({
    required double? compassHeading,
    required double velocityX,
    required double velocityY,
  }) {
    final speed = sqrt(velocityX * velocityX + velocityY * velocityY);
    
    double targetHeading;
    
    if (speed > minSpeedForVelocityHeading) {
      // Use velocity-based heading when moving (more stable)
      targetHeading = atan2(velocityX, velocityY) * 180 / pi;
      targetHeading = (targetHeading + 360) % 360;
    } else if (compassHeading != null) {
      // Use compass when stationary
      targetHeading = compassHeading;
    } else if (_lastHeading != null) {
      // Keep last heading
      return _lastHeading!;
    } else {
      return 0;
    }
    
    if (_lastHeading == null) {
      _lastHeading = targetHeading;
      return targetHeading;
    }
    
    // Apply low-pass filter with circular interpolation
    final diff = _circularDiff(targetHeading, _lastHeading!);
    _lastHeading = (_lastHeading! + smoothingFactor * diff + 360) % 360;
    
    return _lastHeading!;
  }
  
  /// Calculate circular difference (handles 0/360 wrap)
  double _circularDiff(double target, double current) {
    var diff = target - current;
    while (diff > 180) diff -= 360;
    while (diff < -180) diff += 360;
    return diff;
  }
}
