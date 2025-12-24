import 'package:flutter_tts/flutter_tts.dart';
import '../services/routing_service.dart';

/// Service for voice-based navigation guidance
class VoiceGuidanceService {
  final FlutterTts _tts = FlutterTts();
  bool _isInitialized = false;
  bool _isEnabled = true;
  
  // Track what we've already announced to avoid repetition
  int _lastAnnouncedManeuverIndex = -1;
  double _lastAnnouncedDistance = -1;
  
  // Distance thresholds for announcements (meters)
  static const List<double> _distanceThresholds = [200, 100, 50, 20];
  
  /// Initialize TTS engine
  Future<void> initialize() async {
    if (_isInitialized) return;
    
    await _tts.setLanguage('en-US');
    await _tts.setSpeechRate(0.5);
    await _tts.setVolume(1.0);
    await _tts.setPitch(1.0);
    
    _isInitialized = true;
  }
  
  /// Enable/disable voice guidance
  void setEnabled(bool enabled) {
    _isEnabled = enabled;
    if (!enabled) {
      _tts.stop();
    }
  }
  
  bool get isEnabled => _isEnabled;
  
  /// Speak text
  Future<void> speak(String text) async {
    if (!_isEnabled || !_isInitialized) return;
    
    await _tts.stop();
    await _tts.speak(text);
  }
  
  /// Announce navigation started
  Future<void> announceNavigationStarted(RouteResult route) async {
    _lastAnnouncedManeuverIndex = -1;
    _lastAnnouncedDistance = -1;
    
    final text = 'Starting navigation. ${route.totalDistanceText} walk, '
        'estimated ${route.totalDurationText}.';
    await speak(text);
  }
  
  /// Announce arrival
  Future<void> announceArrival() async {
    await speak('You have arrived at your destination.');
    _lastAnnouncedManeuverIndex = -1;
  }
  
  /// Update with current navigation state
  Future<void> update({
    required int currentManeuverIndex,
    required RouteManeuver? currentManeuver,
    required double distanceToManeuver,
    required bool isNavigating,
  }) async {
    if (!isNavigating || currentManeuver == null) return;
    
    // Check if we need to announce this maneuver
    bool shouldAnnounce = false;
    String? announcement;
    
    // New maneuver
    if (currentManeuverIndex != _lastAnnouncedManeuverIndex) {
      _lastAnnouncedManeuverIndex = currentManeuverIndex;
      _lastAnnouncedDistance = distanceToManeuver;
      
      // Announce the new instruction
      announcement = _formatInstruction(currentManeuver, distanceToManeuver);
      shouldAnnounce = true;
    } else {
      // Check distance thresholds
      for (final threshold in _distanceThresholds) {
        if (_lastAnnouncedDistance > threshold && distanceToManeuver <= threshold) {
          _lastAnnouncedDistance = distanceToManeuver;
          
          // Announce approaching turn
          if (distanceToManeuver <= 20) {
            announcement = _getShortInstruction(currentManeuver);
          } else {
            announcement = 'In ${_formatDistance(distanceToManeuver)}, '
                '${_getShortInstruction(currentManeuver)}';
          }
          shouldAnnounce = true;
          break;
        }
      }
    }
    
    if (shouldAnnounce && announcement != null) {
      await speak(announcement);
    }
  }
  
  String _formatInstruction(RouteManeuver maneuver, double distance) {
    final distText = _formatDistance(distance);
    final action = _getShortInstruction(maneuver);
    
    if (maneuver.maneuverType == 'depart') {
      return maneuver.instruction;
    }
    
    return 'In $distText, $action.';
  }
  
  String _getShortInstruction(RouteManeuver maneuver) {
    switch (maneuver.maneuverType) {
      case 'turn-left':
        return 'turn left';
      case 'turn-right':
        return 'turn right';
      case 'turn-slight-left':
        return 'bear left';
      case 'turn-slight-right':
        return 'bear right';
      case 'turn-sharp-left':
        return 'sharp left';
      case 'turn-sharp-right':
        return 'sharp right';
      case 'uturn-left':
      case 'uturn-right':
        return 'make a U-turn';
      case 'arrive':
        return 'your destination is ahead';
      case 'depart':
        return 'start walking';
      case 'straight':
        return 'continue straight';
      default:
        // Try to extract action from instruction
        final instruction = maneuver.instruction.toLowerCase();
        if (instruction.contains('left')) return 'turn left';
        if (instruction.contains('right')) return 'turn right';
        return 'continue';
    }
  }
  
  String _formatDistance(double meters) {
    if (meters < 50) {
      return '${(meters / 10).round() * 10} meters';
    } else if (meters < 200) {
      return '${(meters / 25).round() * 25} meters';
    } else if (meters < 1000) {
      return '${(meters / 50).round() * 50} meters';
    } else {
      final km = meters / 1000;
      if (km < 10) {
        return '${km.toStringAsFixed(1)} kilometers';
      }
      return '${km.round()} kilometers';
    }
  }
  
  /// Stop speaking
  Future<void> stop() async {
    await _tts.stop();
  }
  
  /// Clean up
  Future<void> dispose() async {
    await _tts.stop();
  }
}
