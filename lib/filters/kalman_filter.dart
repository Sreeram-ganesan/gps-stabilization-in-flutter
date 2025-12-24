import 'dart:math';

/// Simple 4x4 matrix for Kalman filter operations
class Matrix4x4 {
  final List<List<double>> data;

  Matrix4x4(this.data);

  factory Matrix4x4.identity() {
    return Matrix4x4([
      [1, 0, 0, 0],
      [0, 1, 0, 0],
      [0, 0, 1, 0],
      [0, 0, 0, 1],
    ]);
  }

  factory Matrix4x4.zeros() {
    return Matrix4x4([
      [0, 0, 0, 0],
      [0, 0, 0, 0],
      [0, 0, 0, 0],
      [0, 0, 0, 0],
    ]);
  }

  Matrix4x4 operator *(Matrix4x4 other) {
    final result = Matrix4x4.zeros();
    for (int i = 0; i < 4; i++) {
      for (int j = 0; j < 4; j++) {
        double sum = 0;
        for (int k = 0; k < 4; k++) {
          sum += data[i][k] * other.data[k][j];
        }
        result.data[i][j] = sum;
      }
    }
    return result;
  }

  Matrix4x4 operator +(Matrix4x4 other) {
    final result = Matrix4x4.zeros();
    for (int i = 0; i < 4; i++) {
      for (int j = 0; j < 4; j++) {
        result.data[i][j] = data[i][j] + other.data[i][j];
      }
    }
    return result;
  }

  Matrix4x4 transpose() {
    final result = Matrix4x4.zeros();
    for (int i = 0; i < 4; i++) {
      for (int j = 0; j < 4; j++) {
        result.data[i][j] = data[j][i];
      }
    }
    return result;
  }

  List<double> multiplyVector(List<double> v) {
    return [
      data[0][0] * v[0] + data[0][1] * v[1] + data[0][2] * v[2] + data[0][3] * v[3],
      data[1][0] * v[0] + data[1][1] * v[1] + data[1][2] * v[2] + data[1][3] * v[3],
      data[2][0] * v[0] + data[2][1] * v[1] + data[2][2] * v[2] + data[2][3] * v[3],
      data[3][0] * v[0] + data[3][1] * v[1] + data[3][2] * v[2] + data[3][3] * v[3],
    ];
  }

  Matrix4x4 scale(double s) {
    final result = Matrix4x4.zeros();
    for (int i = 0; i < 4; i++) {
      for (int j = 0; j < 4; j++) {
        result.data[i][j] = data[i][j] * s;
      }
    }
    return result;
  }
}

/// 2x2 matrix for measurement update
class Matrix2x2 {
  final List<List<double>> data;

  Matrix2x2(this.data);

  Matrix2x2 inverse() {
    final a = data[0][0], b = data[0][1];
    final c = data[1][0], d = data[1][1];
    final det = a * d - b * c;
    if (det.abs() < 1e-10) {
      return Matrix2x2([[1, 0], [0, 1]]); // Return identity if singular
    }
    return Matrix2x2([
      [d / det, -b / det],
      [-c / det, a / det],
    ]);
  }
}

/// Kalman filter state
class KalmanState {
  final double x;      // Position x (meters east)
  final double y;      // Position y (meters north)
  final double vx;     // Velocity x (m/s)
  final double vy;     // Velocity y (m/s)
  final double headingDeg;
  final double timestamp;
  final double posVariance;
  final double velVariance;

  const KalmanState({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.headingDeg,
    required this.timestamp,
    this.posVariance = 100.0,
    this.velVariance = 10.0,
  });

  KalmanState copyWith({
    double? x, double? y, double? vx, double? vy,
    double? headingDeg, double? timestamp,
    double? posVariance, double? velVariance,
  }) {
    return KalmanState(
      x: x ?? this.x,
      y: y ?? this.y,
      vx: vx ?? this.vx,
      vy: vy ?? this.vy,
      headingDeg: headingDeg ?? this.headingDeg,
      timestamp: timestamp ?? this.timestamp,
      posVariance: posVariance ?? this.posVariance,
      velVariance: velVariance ?? this.velVariance,
    );
  }
}

/// GPS Kalman Filter using constant velocity model
/// 
/// State vector: [x, y, vx, vy]
/// - x, y: position in local meters
/// - vx, vy: velocity in m/s
class KalmanFilter {
  final double processNoisePos;
  final double processNoiseVel;
  final double measurementNoiseBase;

  // State: [x, y, vx, vy]
  List<double> _state = [0, 0, 0, 0];
  
  // Covariance matrix (4x4)
  Matrix4x4 _P = Matrix4x4.identity().scale(1000);
  
  bool _initialized = false;
  double? _lastTimestamp;

  KalmanFilter({
    this.processNoisePos = 1.0,
    this.processNoiseVel = 2.0,
    this.measurementNoiseBase = 10.0,
  });

  /// Reset the filter
  void reset() {
    _state = [0, 0, 0, 0];
    _P = Matrix4x4.identity().scale(1000);
    _initialized = false;
    _lastTimestamp = null;
  }

  /// Get state transition matrix for time step dt
  Matrix4x4 _getTransitionMatrix(double dt) {
    return Matrix4x4([
      [1, 0, dt, 0],
      [0, 1, 0, dt],
      [0, 0, 1, 0],
      [0, 0, 0, 1],
    ]);
  }

  /// Get process noise matrix
  Matrix4x4 _getProcessNoise(double dt) {
    final q = processNoisePos;
    final qv = processNoiseVel;
    return Matrix4x4([
      [q * dt * dt * dt / 3, 0, q * dt * dt / 2, 0],
      [0, q * dt * dt * dt / 3, 0, q * dt * dt / 2],
      [q * dt * dt / 2, 0, qv * dt, 0],
      [0, q * dt * dt / 2, 0, qv * dt],
    ]);
  }

  /// Predict step
  void _predict(double dt) {
    final F = _getTransitionMatrix(dt);
    final Q = _getProcessNoise(dt);

    // State prediction
    _state = F.multiplyVector(_state);

    // Covariance prediction: P = F * P * F' + Q
    _P = F * _P * F.transpose() + Q;
  }

  /// Update step with measurement
  void _update(double zx, double zy, double accuracyM) {
    final noise = max(accuracyM, measurementNoiseBase);
    final R = noise * noise;

    // Innovation: y = z - H * x (H extracts position)
    final yx = zx - _state[0];
    final yy = zy - _state[1];

    // Innovation covariance: S = H * P * H' + R
    final s00 = _P.data[0][0] + R;
    final s01 = _P.data[0][1];
    final s10 = _P.data[1][0];
    final s11 = _P.data[1][1] + R;

    // Kalman gain: K = P * H' * S^-1
    final S = Matrix2x2([[s00, s01], [s10, s11]]);
    final Sinv = S.inverse();

    // K is 4x2
    final k00 = _P.data[0][0] * Sinv.data[0][0] + _P.data[0][1] * Sinv.data[1][0];
    final k01 = _P.data[0][0] * Sinv.data[0][1] + _P.data[0][1] * Sinv.data[1][1];
    final k10 = _P.data[1][0] * Sinv.data[0][0] + _P.data[1][1] * Sinv.data[1][0];
    final k11 = _P.data[1][0] * Sinv.data[0][1] + _P.data[1][1] * Sinv.data[1][1];
    final k20 = _P.data[2][0] * Sinv.data[0][0] + _P.data[2][1] * Sinv.data[1][0];
    final k21 = _P.data[2][0] * Sinv.data[0][1] + _P.data[2][1] * Sinv.data[1][1];
    final k30 = _P.data[3][0] * Sinv.data[0][0] + _P.data[3][1] * Sinv.data[1][0];
    final k31 = _P.data[3][0] * Sinv.data[0][1] + _P.data[3][1] * Sinv.data[1][1];

    // State update: x = x + K * y
    _state[0] += k00 * yx + k01 * yy;
    _state[1] += k10 * yx + k11 * yy;
    _state[2] += k20 * yx + k21 * yy;
    _state[3] += k30 * yx + k31 * yy;

    // Covariance update: P = (I - K * H) * P
    // Simplified since H = [1 0 0 0; 0 1 0 0]
    final IKH = Matrix4x4([
      [1 - k00, -k01, 0, 0],
      [-k10, 1 - k11, 0, 0],
      [-k20, -k21, 1, 0],
      [-k30, -k31, 0, 1],
    ]);
    _P = IKH * _P;
  }

  /// Process a GPS measurement
  /// Returns the filtered state
  KalmanState process({
    required double x,
    required double y,
    required double timestamp,
    required double accuracyM,
    double? headingDeg,
  }) {
    if (!_initialized) {
      // Initialize from first measurement
      _state = [x, y, 0, 0];
      _P = Matrix4x4([
        [accuracyM * accuracyM, 0, 0, 0],
        [0, accuracyM * accuracyM, 0, 0],
        [0, 0, 10, 0],
        [0, 0, 0, 10],
      ]);
      _initialized = true;
      _lastTimestamp = timestamp;

      return KalmanState(
        x: x, y: y, vx: 0, vy: 0,
        headingDeg: headingDeg ?? 0,
        timestamp: timestamp,
        posVariance: accuracyM,
        velVariance: sqrt(10),
      );
    }

    // Time delta
    var dt = timestamp - _lastTimestamp!;
    if (dt <= 0) dt = 0.1;
    _lastTimestamp = timestamp;

    // Predict & Update
    _predict(dt);
    _update(x, y, accuracyM);

    // Calculate heading from velocity
    final vx = _state[2];
    final vy = _state[3];
    final speed = sqrt(vx * vx + vy * vy);
    
    double heading;
    if (speed > 0.5) {
      heading = atan2(vx, vy) * 180 / pi;
      heading = (heading + 360) % 360;
    } else {
      heading = headingDeg ?? 0;
    }

    return KalmanState(
      x: _state[0],
      y: _state[1],
      vx: _state[2],
      vy: _state[3],
      headingDeg: heading,
      timestamp: timestamp,
      posVariance: sqrt(_P.data[0][0]),
      velVariance: sqrt(_P.data[2][2]),
    );
  }

  /// Check if initialized
  bool get isInitialized => _initialized;

  /// Get current position
  (double x, double y) get position => (_state[0], _state[1]);

  /// Get current velocity
  (double vx, double vy) get velocity => (_state[2], _state[3]);
}
