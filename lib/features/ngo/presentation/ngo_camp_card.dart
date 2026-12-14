import 'package:flutter/material.dart';

import '../../../shared/widgets/lifepulse.dart';
import '../data/ngo_service.dart';

class NgoCampCard extends StatelessWidget {
  const NgoCampCard({
    super.key,
    required this.camp,
    this.organizationVerified,
    this.onCancel,
  });

  final NgoCamp camp;
  final bool? organizationVerified;
  final VoidCallback? onCancel;

  String get _status {
    if (camp.cancelledAt != null) return 'Cancelled';
    if (camp.date.isBefore(DateUtils.dateOnly(DateTime.now()))) return 'Past';
    if (camp.venue == null) return 'Recorded';
    return organizationVerified == true ? 'Published' : 'Publication paused';
  }

  @override
  Widget build(BuildContext context) => LpCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (camp.organizationName case final organization?) Text(organization),
        Text(camp.title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Text(MaterialLocalizations.of(context).formatMediumDate(camp.date)),
        if (camp.venue case final venue?) Text(venue),
        if (camp.city case final city?) Text(city),
        if (camp.description case final description?) ...[
          const SizedBox(height: 8),
          Text(description),
        ],
        if (organizationVerified != null) ...[
          const SizedBox(height: 12),
          LpStatus(label: _status),
        ],
        if (onCancel != null)
          TextButton(onPressed: onCancel, child: const Text('Cancel camp')),
      ],
    ),
  );
}
