import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geolocator/geolocator.dart';

import '../state/navigation_state.dart';
import '../widgets/filter_panel.dart';
import '../widgets/navigation_panel.dart';
import '../widgets/stats_panel.dart';

class NavigationScreen extends StatefulWidget {
  const NavigationScreen({super.key});

  @override
  State<NavigationScreen> createState() => _NavigationScreenState();
}

class _NavigationScreenState extends State<NavigationScreen> {
  GoogleMapController? _mapController;
  bool _followUser = true;
  bool _mapReady = false;
  bool _initialLocationFetched = false;
  LatLng _initialPosition = const LatLng(0, 0); // Will be updated with user location
  
  // Custom marker icons
  BitmapDescriptor? _rawMarkerIcon;
  BitmapDescriptor? _stabilizedMarkerIcon;
  BitmapDescriptor? _destinationMarkerIcon;
  BitmapDescriptor? _headingArrowIcon;
  BitmapDescriptor? _directionArrowIcon;

  @override
  void initState() {
    super.initState();
    _loadCustomMarkers();
    _getUserLocation();
  }

  /// Get user's current location to center the map
  Future<void> _getUserLocation() async {
    try {
      // Check if location services are enabled
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        debugPrint('Location services disabled');
        return;
      }
      
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        debugPrint('Location permission denied');
        return;
      }
      
      debugPrint('Fetching current position...');
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );
      
      debugPrint('Got position: ${position.latitude}, ${position.longitude}');
      
      setState(() {
        _initialPosition = LatLng(position.latitude, position.longitude);
        _initialLocationFetched = true;
      });
      
      // Move camera to user location if map is ready
      if (_mapController != null && _mapReady) {
        _mapController!.animateCamera(
          CameraUpdate.newLatLngZoom(_initialPosition, 17),
        );
      }
    } catch (e) {
      debugPrint('Could not get initial location: $e');
    }
  }

  Future<void> _loadCustomMarkers() async {
    // For now, use default markers with different hues
    // In production, you could load custom PNG assets
    setState(() {
      _rawMarkerIcon = BitmapDescriptor.defaultMarkerWithHue(
        BitmapDescriptor.hueRed,
      );
      _stabilizedMarkerIcon = BitmapDescriptor.defaultMarkerWithHue(
        BitmapDescriptor.hueBlue,
      );
      _destinationMarkerIcon = BitmapDescriptor.defaultMarkerWithHue(
        BitmapDescriptor.hueGreen,
      );
    });
    
    // Create custom direction arrow icon
    _directionArrowIcon = await _createArrowIcon();
    if (mounted) setState(() {});
  }

  /// Create a custom arrow icon for route direction
  Future<BitmapDescriptor> _createArrowIcon() async {
    const size = 48.0;
    final pictureRecorder = ui.PictureRecorder();
    final canvas = Canvas(pictureRecorder);
    
    // Draw arrow pointing up (will be rotated based on bearing)
    final paint = Paint()
      ..color = const Color(0xFF1A73E8) // Google blue
      ..style = PaintingStyle.fill;
    
    final outlinePaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    
    // Arrow path pointing up
    final path = Path();
    path.moveTo(size / 2, 8); // Top point
    path.lineTo(size - 12, size - 8); // Bottom right
    path.lineTo(size / 2, size - 16); // Bottom center indent
    path.lineTo(12, size - 8); // Bottom left
    path.close();
    
    // Draw outline first, then fill
    canvas.drawPath(path, outlinePaint);
    canvas.drawPath(path, paint);
    
    final picture = pictureRecorder.endRecording();
    final image = await picture.toImage(size.toInt(), size.toInt());
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    
    if (bytes != null) {
      return BitmapDescriptor.bytes(bytes.buffer.asUint8List());
    }
    
    return BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure);
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<NavigationState>(
      builder: (context, navState, child) {
        return Scaffold(
          body: Stack(
            children: [
              // Google Map
              GoogleMap(
                initialCameraPosition: CameraPosition(
                  target: _initialLocationFetched 
                      ? _initialPosition 
                      : const LatLng(40.7128, -74.0060), // NYC fallback
                  zoom: 17,
                ),
                onMapCreated: (controller) {
                  _mapController = controller;
                  setState(() => _mapReady = true);
                  debugPrint('=== MAP CREATED ===');
                  debugPrint('Initial position: $_initialPosition');
                  debugPrint('Initial location fetched: $_initialLocationFetched');
                  // Center on user if we already have their location
                  if (_initialLocationFetched) {
                    debugPrint('Moving camera to user location...');
                    controller.animateCamera(
                      CameraUpdate.newLatLngZoom(_initialPosition, 17),
                    );
                  }
                },
                myLocationEnabled: true, // Enable built-in location indicator
                myLocationButtonEnabled: true,
                zoomControlsEnabled: true,
                mapToolbarEnabled: false,
                markers: {
                  ..._buildMarkers(navState),
                  ..._buildArrowMarkers(navState),
                },
                polylines: _buildPolylines(navState),
                onLongPress: (latLng) => _handleLongPress(latLng, navState),
                onCameraMove: (_) {
                  // User is moving the map, stop following
                  if (_followUser) {
                    setState(() => _followUser = false);
                  }
                },
              ),

              // Top bar with destination search hint
              Positioned(
                top: MediaQuery.of(context).padding.top + 8,
                left: 16,
                right: 16,
                child: _buildTopBar(navState),
              ),

              // Filter control panel (left side)
              Positioned(
                left: 16,
                bottom: 200,
                child: FilterPanel(navState: navState),
              ),

              // Stats panel (right side)
              Positioned(
                right: 16,
                top: MediaQuery.of(context).padding.top + 80,
                child: StatsPanel(navState: navState),
              ),

              // Navigation instructions panel (bottom)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: NavigationPanel(navState: navState),
              ),

              // Follow user button
              Positioned(
                right: 16,
                bottom: 220,
                child: FloatingActionButton.small(
                  heroTag: 'follow',
                  onPressed: () {
                    setState(() => _followUser = true);
                    _centerOnUser(navState);
                  },
                  backgroundColor: _followUser ? Colors.blue : Colors.white,
                  child: Icon(
                    Icons.my_location,
                    color: _followUser ? Colors.white : Colors.grey[700],
                  ),
                ),
              ),

              // Start/Stop tracking button
              Positioned(
                right: 16,
                bottom: 280,
                child: FloatingActionButton(
                  heroTag: 'tracking',
                  onPressed: () => _toggleTracking(navState),
                  backgroundColor: navState.isTracking ? Colors.red : Colors.green,
                  child: Icon(
                    navState.isTracking ? Icons.stop : Icons.play_arrow,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTopBar(NavigationState navState) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 8,
          ),
        ],
      ),
      child: Row(
        children: [
          const Icon(Icons.search, color: Colors.grey),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              navState.destination != null
                  ? 'Navigating to destination'
                  : 'Long press on map to set destination',
              style: TextStyle(
                color: Colors.grey[600],
                fontSize: 16,
              ),
            ),
          ),
          if (navState.destination != null)
            IconButton(
              icon: const Icon(Icons.close, color: Colors.grey),
              onPressed: () => navState.clearNavigation(),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
            ),
        ],
      ),
    );
  }

  Set<Marker> _buildMarkers(NavigationState navState) {
    final markers = <Marker>{};
    
    final pos = navState.currentPosition;
    if (pos == null) {
      debugPrint('No current position for markers');
      return markers;
    }
    
    debugPrint('Building markers at: ${pos.raw.latitude}, ${pos.raw.longitude}');

    // Raw GPS marker (red)
    if (navState.showRawGpsMarker) {
      markers.add(Marker(
        markerId: const MarkerId('raw_gps'),
        position: LatLng(pos.raw.latitude, pos.raw.longitude),
        icon: _rawMarkerIcon ?? BitmapDescriptor.defaultMarkerWithHue(
          BitmapDescriptor.hueRed,
        ),
        anchor: const Offset(0.5, 0.5),
        infoWindow: const InfoWindow(title: 'Raw GPS'),
        zIndex: 1,
      ));
    }

    // Stabilized marker (blue) with heading rotation
    if (navState.showStabilizedMarker) {
      final stabLat = pos.getEffectiveLat(
        kalmanEnabled: navState.kalmanFilterEnabled,
        mapMatchingEnabled: navState.mapMatchingEnabled,
      );
      final stabLon = pos.getEffectiveLon(
        kalmanEnabled: navState.kalmanFilterEnabled,
        mapMatchingEnabled: navState.mapMatchingEnabled,
      );
      
      // Get heading
      final heading = pos.getEffectiveHeading(
        headingEnabled: navState.headingStabilizerEnabled,
      );
      
      markers.add(Marker(
        markerId: const MarkerId('stabilized'),
        position: LatLng(stabLat, stabLon),
        icon: _stabilizedMarkerIcon ?? BitmapDescriptor.defaultMarkerWithHue(
          BitmapDescriptor.hueBlue,
        ),
        anchor: const Offset(0.5, 0.5),
        rotation: heading, // Rotate marker based on heading
        flat: true, // Flat marker rotates with heading
        infoWindow: InfoWindow(
          title: 'Stabilized',
          snippet: pos.roadName ?? 'Heading: ${heading.toStringAsFixed(0)}°',
        ),
        zIndex: 2,
      ));
    }

    // Destination marker (green)
    if (navState.destination != null) {
      markers.add(Marker(
        markerId: const MarkerId('destination'),
        position: LatLng(
          navState.destination!.latitude,
          navState.destination!.longitude,
        ),
        icon: _destinationMarkerIcon ?? BitmapDescriptor.defaultMarkerWithHue(
          BitmapDescriptor.hueGreen,
        ),
        infoWindow: const InfoWindow(title: 'Destination'),
        zIndex: 3,
      ));
    }

    // Center map on user if following
    if (_followUser && _mapController != null) {
      final targetLat = navState.showStabilizedMarker
          ? pos.getEffectiveLat(
              kalmanEnabled: navState.kalmanFilterEnabled,
              mapMatchingEnabled: navState.mapMatchingEnabled,
            )
          : pos.raw.latitude;
      final targetLon = navState.showStabilizedMarker
          ? pos.getEffectiveLon(
              kalmanEnabled: navState.kalmanFilterEnabled,
              mapMatchingEnabled: navState.mapMatchingEnabled,
            )
          : pos.raw.longitude;
      
      _mapController!.animateCamera(
        CameraUpdate.newLatLng(LatLng(targetLat, targetLon)),
      );
    }

    return markers;
  }

  Set<Polyline> _buildPolylines(NavigationState navState) {
    final polylines = <Polyline>{};

    // Raw GPS trail (red, thin)
    if (navState.showRawGpsMarker && navState.positionHistory.isNotEmpty) {
      final rawPoints = navState.positionHistory
          .map((p) => LatLng(p.raw.latitude, p.raw.longitude))
          .toList();
      
      polylines.add(Polyline(
        polylineId: const PolylineId('raw_trail'),
        points: rawPoints,
        color: Colors.red.withOpacity(0.5),
        width: 3,
      ));
    }

    // Stabilized trail (blue, thicker)
    if (navState.showStabilizedMarker && navState.positionHistory.isNotEmpty) {
      final stabPoints = navState.positionHistory
          .map((p) => LatLng(
            p.getEffectiveLat(
              kalmanEnabled: navState.kalmanFilterEnabled,
              mapMatchingEnabled: navState.mapMatchingEnabled,
            ),
            p.getEffectiveLon(
              kalmanEnabled: navState.kalmanFilterEnabled,
              mapMatchingEnabled: navState.mapMatchingEnabled,
            ),
          ))
          .toList();
      
      polylines.add(Polyline(
        polylineId: const PolylineId('stabilized_trail'),
        points: stabPoints,
        color: Colors.blue.withOpacity(0.8),
        width: 5,
      ));
    }

    // Route polyline - Google Navigation style
    if (navState.currentRoute != null && navState.currentRoute!.polylinePoints.isNotEmpty) {
      final allRoutePoints = navState.currentRoute!.polylinePoints
          .map((p) => LatLng(p.latitude, p.longitude))
          .toList();
      
      // Find closest point on route to current position for splitting
      int closestIdx = 0;
      if (navState.currentPosition != null && allRoutePoints.length > 1) {
        double minDist = double.infinity;
        final currLat = navState.currentPosition!.raw.latitude;
        final currLon = navState.currentPosition!.raw.longitude;
        
        for (int i = 0; i < allRoutePoints.length; i++) {
          final dist = _calculateDistance(
            currLat, currLon,
            allRoutePoints[i].latitude, allRoutePoints[i].longitude,
          );
          if (dist < minDist) {
            minDist = dist;
            closestIdx = i;
          }
        }
      }
      
      // Traveled portion (grey/dimmed)
      if (closestIdx > 0) {
        final traveledPoints = allRoutePoints.sublist(0, closestIdx + 1);
        polylines.add(Polyline(
          polylineId: const PolylineId('route_traveled'),
          points: traveledPoints,
          color: Colors.grey.withOpacity(0.5),
          width: 6,
        ));
      }
      
      // Remaining route (blue - Google Maps navigation color)
      final remainingPoints = allRoutePoints.sublist(closestIdx);
      if (remainingPoints.length >= 2) {
        polylines.add(Polyline(
          polylineId: const PolylineId('route_remaining'),
          points: remainingPoints,
          color: const Color(0xFF4285F4), // Google Blue
          width: 8,
          startCap: Cap.roundCap,
          endCap: Cap.roundCap,
          jointType: JointType.round,
        ));
        
        // Add a darker outline for better visibility
        polylines.add(Polyline(
          polylineId: const PolylineId('route_outline'),
          points: remainingPoints,
          color: const Color(0xFF1A73E8), // Darker blue
          width: 10,
          startCap: Cap.roundCap,
          endCap: Cap.roundCap,
          jointType: JointType.round,
          zIndex: -1,
        ));
      }
    }

    return polylines;
  }

  /// Build arrow markers along the route
  Set<Marker> _buildArrowMarkers(NavigationState navState) {
    final arrows = <Marker>{};
    
    if (navState.currentRoute == null || 
        navState.currentRoute!.polylinePoints.length < 2) {
      return arrows;
    }
    
    final routePoints = navState.currentRoute!.polylinePoints;
    
    // Find closest point index (same as in polylines)
    int closestIdx = 0;
    if (navState.currentPosition != null) {
      double minDist = double.infinity;
      final currLat = navState.currentPosition!.raw.latitude;
      final currLon = navState.currentPosition!.raw.longitude;
      
      for (int i = 0; i < routePoints.length; i++) {
        final dist = _calculateDistance(
          currLat, currLon,
          routePoints[i].latitude, routePoints[i].longitude,
        );
        if (dist < minDist) {
          minDist = dist;
          closestIdx = i;
        }
      }
    }
    
    // Add arrow markers every ~50 meters along the remaining route
    double accumulatedDistance = 0;
    const arrowInterval = 80.0; // meters between arrows
    
    for (int i = closestIdx; i < routePoints.length - 1; i++) {
      final p1 = routePoints[i];
      final p2 = routePoints[i + 1];
      
      final segmentDist = _calculateDistance(
        p1.latitude, p1.longitude,
        p2.latitude, p2.longitude,
      );
      
      accumulatedDistance += segmentDist;
      
      if (accumulatedDistance >= arrowInterval) {
        accumulatedDistance = 0;
        
        // Calculate bearing/heading for this segment
        final bearing = _calculateBearing(
          p1.latitude, p1.longitude,
          p2.latitude, p2.longitude,
        );
        
        // Place arrow at midpoint of segment
        final midLat = (p1.latitude + p2.latitude) / 2;
        final midLon = (p1.longitude + p2.longitude) / 2;
        
        arrows.add(Marker(
          markerId: MarkerId('arrow_$i'),
          position: LatLng(midLat, midLon),
          icon: _directionArrowIcon ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
          rotation: bearing,
          anchor: const Offset(0.5, 0.5),
          flat: true,
          zIndex: 5,
        ));
      }
    }
    
    return arrows;
  }
  
  /// Calculate distance between two points in meters (haversine)
  double _calculateDistance(double lat1, double lon1, double lat2, double lon2) {
    const R = 6371000.0; // Earth radius in meters
    final dLat = (lat2 - lat1) * math.pi / 180;
    final dLon = (lon2 - lon1) * math.pi / 180;
    final lat1Rad = lat1 * math.pi / 180;
    final lat2Rad = lat2 * math.pi / 180;
    
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1Rad) * math.cos(lat2Rad) *
            math.sin(dLon / 2) * math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return R * c;
  }
  
  /// Calculate bearing from point 1 to point 2 in degrees
  double _calculateBearing(double lat1, double lon1, double lat2, double lon2) {
    final lat1Rad = lat1 * math.pi / 180;
    final lat2Rad = lat2 * math.pi / 180;
    final dLon = (lon2 - lon1) * math.pi / 180;
    
    final y = math.sin(dLon) * math.cos(lat2Rad);
    final x = math.cos(lat1Rad) * math.sin(lat2Rad) -
        math.sin(lat1Rad) * math.cos(lat2Rad) * math.cos(dLon);
    
    final bearing = math.atan2(y, x) * 180 / math.pi;
    return (bearing + 360) % 360;
  }

  void _handleLongPress(LatLng latLng, NavigationState navState) {
    if (!navState.isTracking) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Start GPS tracking first'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    // Show confirmation dialog
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Set Destination'),
        content: Text(
          'Navigate to:\n${latLng.latitude.toStringAsFixed(5)}, '
          '${latLng.longitude.toStringAsFixed(5)}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              
              final success = await navState.setDestination(
                latLng.latitude,
                latLng.longitude,
              );
              
              if (!success && mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Could not fetch route'),
                    backgroundColor: Colors.red,
                  ),
                );
              }
            },
            child: const Text('Navigate'),
          ),
        ],
      ),
    );
  }

  Future<void> _toggleTracking(NavigationState navState) async {
    if (navState.isTracking) {
      navState.stopTracking();
    } else {
      // Show loading indicator
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Starting GPS...'),
          duration: Duration(seconds: 1),
        ),
      );
      
      final success = await navState.startTracking();
      if (!success && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not access location. Please enable location services and grant permission in Settings.'),
            backgroundColor: Colors.red,
            duration: Duration(seconds: 4),
          ),
        );
        
        // Optionally open app settings
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Location Permission Required'),
            content: const Text(
              'This app needs location access to track your position and provide navigation.\n\n'
              'Please go to Settings and enable location permissions for this app.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () {
                  Navigator.pop(context);
                  Geolocator.openAppSettings();
                },
                child: const Text('Open Settings'),
              ),
            ],
          ),
        );
      } else if (success) {
        setState(() => _followUser = true);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('GPS tracking started'),
              backgroundColor: Colors.green,
              duration: Duration(seconds: 2),
            ),
          );
        }
      }
    }
  }

  void _centerOnUser(NavigationState navState) {
    if (navState.currentPosition == null || _mapController == null) return;
    
    final pos = navState.currentPosition!;
    _mapController!.animateCamera(
      CameraUpdate.newLatLng(LatLng(pos.raw.latitude, pos.raw.longitude)),
    );
  }

  @override
  void dispose() {
    _mapController?.dispose();
    super.dispose();
  }
}
