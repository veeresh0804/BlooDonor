import 'package:flutter/material.dart';
import '../../config/theme/app_theme.dart';
import '../models/blood_request.dart';
import '../models/enums.dart';
import 'blood_group_badge.dart';
import 'urgency_badge.dart';
import 'lifepulse.dart';

class RequestCard extends StatelessWidget {
  const RequestCard({super.key, required this.request, this.onTap});
  final BloodRequest request;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final remaining = (request.units - request.unitsFulfilled).clamp(
      0,
      request.units,
    );
    final (status, color) = switch (request.status) {
      RequestStatus.active => ('Active', theme.colorScheme.secondary),
      RequestStatus.fulfilled => ('Fulfilled', theme.colorScheme.secondary),
      RequestStatus.cancelled => (
        'Cancelled',
        theme.colorScheme.onSurfaceVariant,
      ),
      RequestStatus.escalating => ('Escalating', AppColors.urgent),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Card(
        child: InkWell(
          onTap: onTap,
          focusColor: theme.colorScheme.primary.withValues(alpha: .20),
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    HeroMode(
                      enabled: !MediaQuery.disableAnimationsOf(context),
                      child: Hero(
                        tag: 'request-blood-${request.id}',
                        child: Material(
                          color: Colors.transparent,
                          child: BloodGroupBadge(
                            bloodGroup: request.bloodGroupLabel,
                            size: 56,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${request.bloodGroupLabel} blood needed',
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 5),
                          Text(
                            '$remaining of ${request.units} units remaining',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    UrgencyBadge(urgency: request.urgency),
                    LpStatus(label: status, color: color),
                  ],
                ),
                const SizedBox(height: 20),
                Semantics(
                  label:
                      '${request.unitsFulfilled} of ${request.units} units fulfilled',
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      minHeight: 5,
                      value: request.units > 0
                          ? (request.unitsFulfilled / request.units).clamp(0, 1)
                          : 0,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${request.donorsNotified} donors matched',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    if (onTap != null) ...[
                      Expanded(
                        child: Text(
                          'View request',
                          textAlign: TextAlign.end,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        Icons.arrow_forward_rounded,
                        size: 18,
                        color: theme.colorScheme.primary,
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
