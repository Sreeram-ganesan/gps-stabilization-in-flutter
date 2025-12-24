import 'package:flutter/material.dart';
import '../state/navigation_state.dart';

/// Bottom panel showing navigation instructions
class NavigationPanel extends StatelessWidget {
  final NavigationState navState;

  const NavigationPanel({super.key, required this.navState});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).padding.bottom + 16,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 10,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: navState.isNavigating && navState.currentRoute != null
          ? _buildNavigationContent(context)
          : _buildIdleContent(context),
    );
  }

  Widget _buildIdleContent(BuildContext context) {
    if (!navState.isTracking) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.directions_walk, size: 40, color: Colors.grey[400]),
          const SizedBox(height: 8),
          Text(
            'Press play to start GPS tracking',
            style: TextStyle(
              fontSize: 16,
              color: Colors.grey[600],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Then long-press on the map to set a destination',
            style: TextStyle(
              fontSize: 12,
              color: Colors.grey[400],
            ),
          ),
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.gps_fixed,
                color: Colors.blue,
                size: 24,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'GPS Tracking Active',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Long-press map to set destination',
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.grey[600],
                    ),
                  ),
                ],
              ),
            ),
            _buildAccuracyBadge(),
          ],
        ),
      ],
    );
  }

  Widget _buildNavigationContent(BuildContext context) {
    final maneuver = navState.currentManeuver;
    final route = navState.currentRoute!;
    final distToManeuver = navState.getDistanceToManeuver();
    final distToDest = navState.getDistanceToDestination();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Current instruction
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.green.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                _getManeuverIcon(maneuver?.maneuverType ?? 'straight'),
                color: Colors.green,
                size: 32,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (distToManeuver != null)
                    Text(
                      _formatDistance(distToManeuver),
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  Text(
                    maneuver?.instruction ?? 'Continue',
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.grey[700],
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
        
        const SizedBox(height: 16),
        
        // Route summary
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.grey[100],
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildSummaryItem(
                Icons.flag,
                distToDest != null ? _formatDistance(distToDest) : route.totalDistanceText,
                'Remaining',
              ),
              Container(
                width: 1,
                height: 30,
                color: Colors.grey[300],
              ),
              _buildSummaryItem(
                Icons.access_time,
                route.totalDurationText,
                'Est. time',
              ),
              Container(
                width: 1,
                height: 30,
                color: Colors.grey[300],
              ),
              _buildSummaryItem(
                Icons.directions,
                '${route.maneuvers.length}',
                'Steps',
              ),
            ],
          ),
        ),
        
        const SizedBox(height: 12),
        
        // Cancel button
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: navState.clearNavigation,
            icon: const Icon(Icons.close),
            label: const Text('End Navigation'),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.red,
              side: const BorderSide(color: Colors.red),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAccuracyBadge() {
    final pos = navState.currentPosition;
    if (pos == null) return const SizedBox.shrink();
    
    final accuracy = pos.raw.accuracy;
    Color badgeColor;
    String label;
    
    if (accuracy < 5) {
      badgeColor = Colors.green;
      label = 'Excellent';
    } else if (accuracy < 15) {
      badgeColor = Colors.orange;
      label = 'Good';
    } else {
      badgeColor = Colors.red;
      label = 'Poor';
    }
    
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: badgeColor.withOpacity(0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.gps_fixed, size: 14, color: badgeColor),
          const SizedBox(width: 4),
          Text(
            '±${accuracy.toStringAsFixed(0)}m',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: badgeColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryItem(IconData icon, String value, String label) {
    return Column(
      children: [
        Row(
          children: [
            Icon(icon, size: 16, color: Colors.grey[600]),
            const SizedBox(width: 4),
            Text(
              value,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: Colors.grey[500],
          ),
        ),
      ],
    );
  }

  IconData _getManeuverIcon(String maneuverType) {
    switch (maneuverType) {
      case 'turn-left':
        return Icons.turn_left;
      case 'turn-right':
        return Icons.turn_right;
      case 'turn-slight-left':
        return Icons.turn_slight_left;
      case 'turn-slight-right':
        return Icons.turn_slight_right;
      case 'turn-sharp-left':
        return Icons.turn_sharp_left;
      case 'turn-sharp-right':
        return Icons.turn_sharp_right;
      case 'uturn-left':
        return Icons.u_turn_left;
      case 'uturn-right':
        return Icons.u_turn_right;
      case 'arrive':
        return Icons.flag;
      case 'depart':
        return Icons.directions_walk;
      default:
        return Icons.straight;
    }
  }

  String _formatDistance(double meters) {
    if (meters < 1000) {
      return '${meters.toStringAsFixed(0)} m';
    }
    return '${(meters / 1000).toStringAsFixed(1)} km';
  }
}
