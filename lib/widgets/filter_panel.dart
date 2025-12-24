import 'package:flutter/material.dart';
import '../state/navigation_state.dart';

/// Floating panel with filter toggle switches
class FilterPanel extends StatelessWidget {
  final NavigationState navState;

  const FilterPanel({super.key, required this.navState});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.15),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Filters',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 8),
          
          // Kalman Filter toggle
          _FilterToggle(
            label: 'Kalman',
            icon: Icons.filter_alt,
            color: Colors.purple,
            enabled: navState.kalmanFilterEnabled,
            onToggle: navState.toggleKalmanFilter,
            tooltip: 'Smooths position using velocity model',
          ),
          
          const SizedBox(height: 6),
          
          // Heading Stabilizer toggle
          _FilterToggle(
            label: 'Heading',
            icon: Icons.explore,
            color: Colors.orange,
            enabled: navState.headingStabilizerEnabled,
            onToggle: navState.toggleHeadingStabilizer,
            tooltip: 'Stabilizes compass heading',
          ),
          
          const SizedBox(height: 6),
          
          // Map Matching toggle
          _FilterToggle(
            label: 'Roads',
            icon: Icons.route,
            color: Colors.green,
            enabled: navState.mapMatchingEnabled,
            onToggle: navState.toggleMapMatching,
            tooltip: 'Snap to road network (uses API)',
          ),
          
          const Divider(height: 16),
          
          // Show/Hide markers
          const Text(
            'Display',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 12,
              color: Colors.grey,
            ),
          ),
          const SizedBox(height: 6),
          
          _FilterToggle(
            label: 'Raw GPS',
            icon: Icons.location_on,
            color: Colors.red,
            enabled: navState.showRawGpsMarker,
            onToggle: navState.toggleShowRawGps,
            tooltip: 'Show raw GPS position',
          ),
          
          const SizedBox(height: 6),
          
          _FilterToggle(
            label: 'Stable',
            icon: Icons.location_on,
            color: Colors.blue,
            enabled: navState.showStabilizedMarker,
            onToggle: navState.toggleShowStabilized,
            tooltip: 'Show stabilized position',
          ),
        ],
      ),
    );
  }
}

class _FilterToggle extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final bool enabled;
  final VoidCallback onToggle;
  final String tooltip;

  const _FilterToggle({
    required this.label,
    required this.icon,
    required this.color,
    required this.enabled,
    required this.onToggle,
    required this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onToggle,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: enabled ? color.withOpacity(0.15) : Colors.grey[100],
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: enabled ? color : Colors.grey[300]!,
              width: 1.5,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 16,
                color: enabled ? color : Colors.grey,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: enabled ? color : Colors.grey,
                ),
              ),
              const SizedBox(width: 4),
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: enabled ? color : Colors.grey[300],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
