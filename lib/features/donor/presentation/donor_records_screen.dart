import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../shared/models/enums.dart';
import '../../../shared/widgets/lifepulse.dart';
import '../data/donor_achievements_service.dart';
import '../logic/donor_provider.dart';
import 'certificate_screen.dart';

enum DonorRecordKind {
  certificates('Certificates', Icons.workspace_premium_outlined),
  ratings('Hospital feedback', Icons.star_outline);

  const DonorRecordKind(this.title, this.icon);
  final String title;
  final IconData icon;
}

class DonorRecordsScreen extends StatefulWidget {
  const DonorRecordsScreen({
    super.key,
    required this.donorId,
    required this.kind,
    this.service,
  });

  final String donorId;
  final DonorRecordKind kind;
  final DonorAchievementsService? service;

  @override
  State<DonorRecordsScreen> createState() => _DonorRecordsScreenState();
}

class _DonorRecordsScreenState extends State<DonorRecordsScreen> {
  late final _service = widget.service ?? DonorAchievementsService();
  late Future<List<Map<String, dynamic>>> _records = _loadRecords();

  Future<List<Map<String, dynamic>>> _loadRecords() => switch (widget.kind) {
    DonorRecordKind.certificates => _service.getCertificates(widget.donorId),
    DonorRecordKind.ratings => _service.getRatings(widget.donorId),
  };

  @override
  void didUpdateWidget(covariant DonorRecordsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.donorId != widget.donorId || oldWidget.kind != widget.kind) {
      _records = _loadRecords();
    }
  }

  void _retry() {
    final pending = _loadRecords();
    setState(() {
      _records = pending;
    });
  }

  String? _text(Object? value) =>
      value is String && value.trim().isNotEmpty ? value.trim() : null;

  DateTime? _date(Object? value) => switch (value) {
    String date => DateTime.tryParse(date),
    _ => null,
  };

  Widget _certificate(Map<String, dynamic> row) {
    final hospital = _text(row['hospital_name']);
    final date = _date(row['donated_at']);
    final storedGroup = _text(row['blood_group']);
    final bloodGroup = storedGroup
        ?.toUpperCase()
        .replaceFirst('-POSITIVE', '+')
        .replaceFirst('-NEGATIVE', '-');
    final type = DonationType.values
        .where((type) => type.name == row['donation_type'])
        .firstOrNull;
    return ListTile(
      leading: const Icon(Icons.workspace_premium_outlined),
      title: Text(hospital ?? 'Recorded donation'),
      subtitle: date == null
          ? null
          : Text(MaterialLocalizations.of(context).formatMediumDate(date)),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => CertificateScreen(
            certificateId: _text(row['id']),
            bloodGroup: bloodGroup ?? 'Not recorded',
            hospitalName: hospital ?? 'Not recorded',
            city: _text(row['city']) ?? 'Not recorded',
            donatedAt: date,
            donationType: type,
          ),
        ),
      ),
    );
  }

  Widget _rating(Map<String, dynamic> row) {
    final score = row['stars'] ?? row['rating_score'];
    final comment = _text(row['comment']);
    final date = _date(row['created_at'])?.toLocal();
    return ListTile(
      leading: const Icon(Icons.star_outline),
      title: Text(
        score is int && score >= 1 && score <= 5
            ? '$score out of 5'
            : 'Rating not recorded',
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (date != null)
            Text(MaterialLocalizations.of(context).formatMediumDate(date)),
          if (comment != null) Text(comment),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final donor = context.watch<DonorProvider?>();
    return Scaffold(
      appBar: AppBar(title: Text(widget.kind.title)),
      body: LifePulsePage(
        maxWidth: 760,
        child: donor?.profile?.id != widget.donorId
            ? const LpEmptyState(
                icon: Icons.lock_outline,
                title: 'Donor profile unavailable',
                message: 'Open your donor profile to see your records.',
              )
            : FutureBuilder<List<Map<String, dynamic>>>(
                future: _records,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const LpSkeleton();
                  }
                  if (snapshot.hasError) {
                    return LpEmptyState(
                      icon: Icons.cloud_off_outlined,
                      title: 'Could not load records',
                      message: 'Check your connection and try again.',
                      onRetry: _retry,
                    );
                  }
                  final records = snapshot.data ?? const [];
                  if (records.isEmpty) {
                    return LpEmptyState(
                      icon: widget.kind.icon,
                      title: 'No records yet',
                      message:
                          'Saved records appear here after a hospital records them.',
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final row in records)
                        LpCard(
                          child: switch (widget.kind) {
                            DonorRecordKind.certificates => _certificate(row),
                            DonorRecordKind.ratings => _rating(row),
                          },
                        ),
                    ],
                  );
                },
              ),
      ),
    );
  }
}
