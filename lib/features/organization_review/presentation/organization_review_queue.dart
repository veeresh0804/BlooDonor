import 'package:flutter/material.dart';

import '../../../shared/widgets/lifepulse.dart';
import '../data/organization_review_service.dart';
import 'organization_review_dialog.dart';

class OrganizationReviewerAction extends StatefulWidget {
  const OrganizationReviewerAction({super.key});

  @override
  State<OrganizationReviewerAction> createState() =>
      _OrganizationReviewerActionState();
}

class _OrganizationReviewerActionState
    extends State<OrganizationReviewerAction> {
  final _service = const OrganizationReviewService();
  late final Future<bool> _permission = _service.canReview();

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: _permission,
    builder: (context, snapshot) => snapshot.data == true
        ? IconButton(
            tooltip: 'Organization review queue',
            icon: const Icon(Icons.fact_check_outlined),
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => const _OrganizationReviewQueue(),
              ),
            ),
          )
        : const SizedBox.shrink(),
  );
}

class _OrganizationReviewQueue extends StatefulWidget {
  const _OrganizationReviewQueue();

  @override
  State<_OrganizationReviewQueue> createState() =>
      _OrganizationReviewQueueState();
}

class _OrganizationReviewQueueState extends State<_OrganizationReviewQueue> {
  static const _pageSize = 20;
  final _service = const OrganizationReviewService();
  final _search = TextEditingController();
  bool _showVerified = false;
  bool _saving = false;
  String _appliedSearch = '';
  int _offset = 0;
  late Future<List<OrganizationReviewItem>> _items = _load();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<List<OrganizationReviewItem>> _load() => _service.queue(
    filter: _showVerified ? 'verified' : 'pending',
    search: _appliedSearch,
    limit: _pageSize + 1,
    offset: _offset,
  );

  void _reload({int? offset, bool? showVerified, bool applySearch = false}) {
    setState(() {
      if (showVerified != null) _showVerified = showVerified;
      if (applySearch) _appliedSearch = _search.text.trim();
      _offset = offset ?? 0;
      _items = _load();
    });
  }

  Future<void> _decide(OrganizationReviewItem item, _Decision decision) async {
    if (_saving) return;
    final note = await showOrganizationReviewInput(
      context,
      title: '${decision.label} ${item.name}?',
      explanation:
          '${decision.explanation} The organization can see your note. '
          'Keep patient and personal information out of it.',
      label: 'Reason for decision',
      action: decision.label,
      maximumLength: 500,
    );
    if (!mounted || note == null || _saving) return;
    setState(() => _saving = true);
    var message = 'Review decision saved.';
    try {
      await _service.decide(item: item, decision: decision.value, note: note);
    } catch (_) {
      message =
          'Could not confirm the decision. Reload the queue before trying again.';
    }
    if (!mounted) return;
    setState(() => _saving = false);
    _reload();
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  void _showHistory(OrganizationReviewItem item) {
    final history = _service.history(item);
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Review history for ${item.name}'),
        scrollable: true,
        content: SizedBox(
          width: 420,
          child: FutureBuilder<List<OrganizationReviewEvent>>(
            future: history,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const LpSkeleton(height: 64);
              }
              final events = snapshot.data;
              if (events == null)
                return const Text('Could not load review history.');
              if (events.isEmpty)
                return const Text('No review events have been recorded.');
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final event in events)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(switch (event.action) {
                            'submitted' => 'Application submitted',
                            'approved' => 'Approved',
                            'rejected' => 'Rejected',
                            _ => 'Revoked',
                          }, style: Theme.of(context).textTheme.titleSmall),
                          if (event.at case final date?)
                            Text(
                              MaterialLocalizations.of(
                                context,
                              ).formatMediumDate(date),
                            ),
                          if (event.note case final note?) Text(note),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Organization reviews'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Reload review queue',
            onPressed: _saving ? null : () => _reload(),
          ),
        ],
      ),
      body: LifePulsePage(
        maxWidth: 760,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const LpHeader(
              eyebrow: 'Organization reviews',
              title: 'Review registrations.',
              subtitle: 'Check official organization records before deciding.',
            ),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('Pending applications'),
                  selected: !_showVerified,
                  onSelected: _saving
                      ? null
                      : (selected) {
                          if (selected) _reload(showVerified: false);
                        },
                ),
                ChoiceChip(
                  label: const Text('Verified organizations'),
                  selected: _showVerified,
                  onSelected: _saving
                      ? null
                      : (selected) {
                          if (selected) _reload(showVerified: true);
                        },
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _search,
              enabled: !_saving,
              maxLength: 100,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                labelText: 'Organization name',
                suffixIcon: IconButton(
                  icon: const Icon(Icons.search),
                  tooltip: 'Search organizations',
                  onPressed: _saving ? null : () => _reload(applySearch: true),
                ),
              ),
              onSubmitted: (_) => _reload(applySearch: true),
            ),
            if (_saving) const LinearProgressIndicator(),
            const SizedBox(height: 16),
            FutureBuilder<List<OrganizationReviewItem>>(
              future: _items,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done)
                  return const LpSkeleton();
                final data = snapshot.data;
                if (data == null) {
                  return LpEmptyState(
                    icon: Icons.cloud_off_outlined,
                    title: 'Could not load reviews',
                    message:
                        'Check your connection or confirm reviewer access with an operator.',
                    onRetry: () => _reload(),
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (data.isEmpty)
                      const LpEmptyState(
                        icon: Icons.inbox_outlined,
                        title: 'No matching organizations',
                        message: 'Try another name or open a different queue.',
                      ),
                    for (final item in data.take(_pageSize)) ...[
                      _card(context, item),
                      const SizedBox(height: 12),
                    ],
                    if (_offset > 0 || data.length > _pageSize)
                      Wrap(
                        spacing: 8,
                        children: [
                          OutlinedButton(
                            onPressed: _saving || _offset == 0
                                ? null
                                : () => _reload(offset: _offset - _pageSize),
                            child: const Text('Previous page'),
                          ),
                          OutlinedButton(
                            onPressed:
                                _saving ||
                                    data.length <= _pageSize ||
                                    _offset + _pageSize > 10000
                                ? null
                                : () => _reload(offset: _offset + _pageSize),
                            child: const Text('Next page'),
                          ),
                        ],
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _card(BuildContext context, OrganizationReviewItem item) => LpCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(item.name, style: Theme.of(context).textTheme.titleLarge),
        Text(item.kind.label),
        if (item.address case final address?) Text(address),
        if (item.city case final city?) Text(city),
        if (item.reference case final reference?)
          Text('Registration reference: $reference'),
        if (item.updatedAt case final updated?)
          Text(
            'Updated ${MaterialLocalizations.of(context).formatMediumDate(updated)}',
          ),
        if (item.identityChanged)
          const Text(
            'The profile changed after submission. Ask the owner to submit again.',
          ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton(
              onPressed: () => _showHistory(item),
              child: const Text('Review history'),
            ),
            if (_showVerified)
              OutlinedButton(
                onPressed: _saving
                    ? null
                    : () => _decide(item, _Decision.revoke),
                child: const Text('Revoke verification'),
              )
            else ...[
              OutlinedButton(
                onPressed: _saving
                    ? null
                    : () => _decide(item, _Decision.reject),
                child: const Text('Reject'),
              ),
              FilledButton(
                onPressed: _saving || item.identityChanged
                    ? null
                    : () => _decide(item, _Decision.approve),
                child: const Text('Approve'),
              ),
            ],
          ],
        ),
      ],
    ),
  );
}

enum _Decision {
  approve(
    'approved',
    'Approve',
    'Approve only after checking the official registration.',
  ),
  reject('rejected', 'Reject', 'Describe what the owner should correct.'),
  revoke(
    'revoked',
    'Revoke verification for',
    'Verification-gated features will be suspended.',
  );

  const _Decision(this.value, this.label, this.explanation);
  final String value, label, explanation;
}
