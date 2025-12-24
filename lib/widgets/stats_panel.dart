import 'package:flutter/material.dart';
import '../state/navigation_state.dart';

/// Stats panel showing accuracy comparison
class StatsPanel extends StatelessWidget {
  final NavigationState navState;

  const StatsPanel({super.key, required this.navState});

  @override
  Widget build(BuildContext context) {
    if (!navState.isTracking) {
      return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.all(12),
      constraints: const BoxConstraints(maxWidth: 140),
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
            'Distance',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 12,
              color: Colors.grey,
            ),
          ),
          const SizedBox(height: 8),
          
          // Raw distance
          _StatRow(
            label: 'Raw GPS',
            value: _formatDistance(navState.totalRawDistance),
            color: Colors.red,
          ),
          
          const SizedBox(height: 4),
          
          // Stabilized distance
          _StatRow(
            label: 'Stabilized',
            value: _formatDistance(navState.totalStabilizedDistance),
            color: Colors.blue,
          ),
          
          const Divider(height: 16),
          
          // Improvement
          Row(
            children: [
              Icon(
                navState.distanceSaved > 0 
                    ? Icons.trending_down 
                    : Icons.trending_flat,
                size: 16,
                color: Colors.green,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  navState.improvementPercent > 0
                      ? '${navState.improvementPercent.toStringAsFixed(0)}% less jitter'
                      : 'Measuring...',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: Colors.green,
                  ),
                ),
              ),
            ],
          ),
          
          if (navState.currentPosition?.roadName != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(
                  Icons.route,
                  size: 14,
                  color: Colors.grey,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    navState.currentPosition!.roadName!,
                    style: const TextStyle(
                      fontSize: 10,
                      color: Colors.grey,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  String _formatDistance(double meters) {
    if (meters < 1000) {
      return '${meters.toStringAsFixed(0)} m';
    }
    return '${(meters / 1000).toStringAsFixed(2)} km';
  }
}

class _StatRow extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _StatRow({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                color: Colors.grey[600],
              ),
            ),
          ],
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ],
    );
  }
}
