import 'dart:async';
import 'package:flutter/material.dart';

import '../services/mock_gps_generator.dart';
import '../services/stabilized_location_service.dart';
import '../filters/coordinate_utils.dart';

/// Original simulation demo screen (without real GPS)
class DemoScreen extends StatefulWidget {
  const DemoScreen({super.key});

  @override
  State<DemoScreen> createState() => _DemoScreenState();
}

class _DemoScreenState extends State<DemoScreen> {
  final MockGpsGenerator _mockGps = MockGpsGenerator(noiseLevel: 12.0);
  final StabilizedLocationService _locationService = StabilizedLocationService();
  
  StreamSubscription? _mockSubscription;
  
  // Track positions for visualization
  final List<_PositionData> _positionHistory = [];
  bool _isRunning = false;
  double _noiseLevel = 12.0;
  
  // Stats
  double _avgRawError = 0;
  double _avgStabilizedError = 0;
  
  @override
  void dispose() {
    _mockSubscription?.cancel();
    _locationService.dispose();
    super.dispose();
  }
  
  void _startSimulation() {
    setState(() {
      _isRunning = true;
      _positionHistory.clear();
    });
    
    _mockGps.reset();
    
    // Listen to mock GPS and feed to stabilization service
    _mockSubscription = _mockGps.startStream(
      interval: const Duration(milliseconds: 500),
    ).listen((reading) {
      // Feed to stabilization service
      _locationService.injectMockPosition(
        latitude: reading.lat,
        longitude: reading.lon,
        accuracy: reading.accuracy,
      );
      
      final stabilized = _locationService.lastPosition;
      if (stabilized != null) {
        setState(() {
          _positionHistory.add(_PositionData(
            trueLat: reading.trueLat,
            trueLon: reading.trueLon,
            rawLat: reading.lat,
            rawLon: reading.lon,
            stabilizedLat: stabilized.latitude,
            stabilizedLon: stabilized.longitude,
          ));
          
          // Keep last 100 points
          if (_positionHistory.length > 100) {
            _positionHistory.removeAt(0);
          }
          
          _updateStats();
        });
      }
    });
  }
  
  void _stopSimulation() {
    _mockSubscription?.cancel();
    _mockSubscription = null;
    setState(() {
      _isRunning = false;
    });
  }
  
  void _updateStats() {
    if (_positionHistory.isEmpty) return;
    
    double totalRawError = 0;
    double totalStabilizedError = 0;
    
    for (final pos in _positionHistory) {
      totalRawError += haversineDistance(
        pos.trueLat, pos.trueLon, pos.rawLat, pos.rawLon
      );
      totalStabilizedError += haversineDistance(
        pos.trueLat, pos.trueLon, pos.stabilizedLat, pos.stabilizedLon
      );
    }
    
    _avgRawError = totalRawError / _positionHistory.length;
    _avgStabilizedError = totalStabilizedError / _positionHistory.length;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Simulation Demo'),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
      ),
      body: Column(
        children: [
          // Legend
          Container(
            padding: const EdgeInsets.all(12),
            color: Colors.grey[100],
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _legendItem(Colors.green, 'True Position'),
                _legendItem(Colors.red, 'Raw GPS (noisy)'),
                _legendItem(Colors.blue, 'Stabilized'),
              ],
            ),
          ),
          
          // Visualization area
          Expanded(
            child: Container(
              color: Colors.grey[200],
              child: _positionHistory.isEmpty
                  ? const Center(
                      child: Text(
                        'Press START to begin simulation',
                        style: TextStyle(fontSize: 18, color: Colors.grey),
                      ),
                    )
                  : CustomPaint(
                      painter: _GpsVisualizationPainter(_positionHistory),
                      size: Size.infinite,
                    ),
            ),
          ),
          
          // Stats
          Container(
            padding: const EdgeInsets.all(16),
            color: Colors.white,
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _statCard(
                      'Raw GPS Error',
                      '${_avgRawError.toStringAsFixed(1)} m',
                      Colors.red,
                    ),
                    _statCard(
                      'Stabilized Error',
                      '${_avgStabilizedError.toStringAsFixed(1)} m',
                      Colors.blue,
                    ),
                    _statCard(
                      'Improvement',
                      _avgRawError > 0 
                          ? '${((1 - _avgStabilizedError / _avgRawError) * 100).toStringAsFixed(0)}%'
                          : '-',
                      Colors.green,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                
                // Noise slider
                Row(
                  children: [
                    const Text('GPS Noise: '),
                    Expanded(
                      child: Slider(
                        value: _noiseLevel,
                        min: 5,
                        max: 30,
                        divisions: 25,
                        label: '${_noiseLevel.toStringAsFixed(0)}m',
                        onChanged: _isRunning ? null : (value) {
                          setState(() {
                            _noiseLevel = value;
                          });
                        },
                      ),
                    ),
                    Text('${_noiseLevel.toStringAsFixed(0)}m'),
                  ],
                ),
              ],
            ),
          ),
          
          // Controls
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                ElevatedButton.icon(
                  onPressed: _isRunning ? null : () {
                    _startSimulation();
                  },
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('START'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: _isRunning ? _stopSimulation : null,
                  icon: const Icon(Icons.stop),
                  label: const Text('STOP'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: () {
                    setState(() {
                      _positionHistory.clear();
                      _avgRawError = 0;
                      _avgStabilizedError = 0;
                    });
                  },
                  icon: const Icon(Icons.refresh),
                  label: const Text('RESET'),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
  
  Widget _legendItem(Color color, String label) {
    return Row(
      children: [
        Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 12)),
      ],
    );
  }
  
  Widget _statCard(String label, String value, Color color) {
    return Column(
      children: [
        Text(label, style: TextStyle(fontSize: 12, color: Colors.grey[600])),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ],
    );
  }
}

/// Position data for visualization
class _PositionData {
  final double trueLat, trueLon;
  final double rawLat, rawLon;
  final double stabilizedLat, stabilizedLon;
  
  _PositionData({
    required this.trueLat,
    required this.trueLon,
    required this.rawLat,
    required this.rawLon,
    required this.stabilizedLat,
    required this.stabilizedLon,
  });
}

/// Custom painter for GPS visualization
class _GpsVisualizationPainter extends CustomPainter {
  final List<_PositionData> positions;
  
  _GpsVisualizationPainter(this.positions);
  
  @override
  void paint(Canvas canvas, Size size) {
    if (positions.isEmpty) return;
    
    // Find bounds
    double minLat = positions.first.trueLat;
    double maxLat = positions.first.trueLat;
    double minLon = positions.first.trueLon;
    double maxLon = positions.first.trueLon;
    
    for (final pos in positions) {
      for (final lat in [pos.trueLat, pos.rawLat, pos.stabilizedLat]) {
        minLat = lat < minLat ? lat : minLat;
        maxLat = lat > maxLat ? lat : maxLat;
      }
      for (final lon in [pos.trueLon, pos.rawLon, pos.stabilizedLon]) {
        minLon = lon < minLon ? lon : minLon;
        maxLon = lon > maxLon ? lon : maxLon;
      }
    }
    
    // Add padding
    final latRange = (maxLat - minLat) * 1.2;
    final lonRange = (maxLon - minLon) * 1.2;
    final centerLat = (minLat + maxLat) / 2;
    final centerLon = (minLon + maxLon) / 2;
    
    // Convert lat/lon to screen coords
    Offset toScreen(double lat, double lon) {
      final x = (lon - (centerLon - lonRange / 2)) / lonRange * size.width;
      final y = size.height - (lat - (centerLat - latRange / 2)) / latRange * size.height;
      return Offset(x, y);
    }
    
    // Draw trails
    final truePaint = Paint()
      ..color = Colors.green.withOpacity(0.5)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    
    final rawPaint = Paint()
      ..color = Colors.red.withOpacity(0.3)
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    
    final stabilizedPaint = Paint()
      ..color = Colors.blue.withOpacity(0.7)
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke;
    
    // Draw paths
    final truePath = Path();
    final rawPath = Path();
    final stabilizedPath = Path();
    
    for (int i = 0; i < positions.length; i++) {
      final pos = positions[i];
      final truePoint = toScreen(pos.trueLat, pos.trueLon);
      final rawPoint = toScreen(pos.rawLat, pos.rawLon);
      final stabPoint = toScreen(pos.stabilizedLat, pos.stabilizedLon);
      
      if (i == 0) {
        truePath.moveTo(truePoint.dx, truePoint.dy);
        rawPath.moveTo(rawPoint.dx, rawPoint.dy);
        stabilizedPath.moveTo(stabPoint.dx, stabPoint.dy);
      } else {
        truePath.lineTo(truePoint.dx, truePoint.dy);
        rawPath.lineTo(rawPoint.dx, rawPoint.dy);
        stabilizedPath.lineTo(stabPoint.dx, stabPoint.dy);
      }
    }
    
    canvas.drawPath(truePath, truePaint);
    canvas.drawPath(rawPath, rawPaint);
    canvas.drawPath(stabilizedPath, stabilizedPaint);
    
    // Draw current positions (last point)
    if (positions.isNotEmpty) {
      final last = positions.last;
      
      // True (green)
      canvas.drawCircle(
        toScreen(last.trueLat, last.trueLon),
        10,
        Paint()..color = Colors.green,
      );
      
      // Raw (red X)
      final rawPoint = toScreen(last.rawLat, last.rawLon);
      final xPaint = Paint()
        ..color = Colors.red
        ..strokeWidth = 3
        ..style = PaintingStyle.stroke;
      canvas.drawLine(
        rawPoint + const Offset(-8, -8),
        rawPoint + const Offset(8, 8),
        xPaint,
      );
      canvas.drawLine(
        rawPoint + const Offset(-8, 8),
        rawPoint + const Offset(8, -8),
        xPaint,
      );
      
      // Stabilized (blue diamond)
      final stabPoint = toScreen(last.stabilizedLat, last.stabilizedLon);
      final diamondPath = Path()
        ..moveTo(stabPoint.dx, stabPoint.dy - 10)
        ..lineTo(stabPoint.dx + 10, stabPoint.dy)
        ..lineTo(stabPoint.dx, stabPoint.dy + 10)
        ..lineTo(stabPoint.dx - 10, stabPoint.dy)
        ..close();
      canvas.drawPath(diamondPath, Paint()..color = Colors.blue);
    }
  }
  
  @override
  bool shouldRepaint(covariant _GpsVisualizationPainter oldDelegate) {
    return oldDelegate.positions.length != positions.length;
  }
}
