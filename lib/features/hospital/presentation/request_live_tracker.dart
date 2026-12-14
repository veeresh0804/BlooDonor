import 'dart:async';

import '../../../shared/widgets/lifepulse.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../config/theme/app_theme.dart';
import '../../../shared/models/blood_request.dart';
import '../../../shared/models/enums.dart';
import '../../../shared/widgets/blood_group_badge.dart';
import '../logic/hospital_provider.dart';
import 'confirm_donation_screen.dart';
import 'hospital_push_summary.dart';
import 'leads_screen.dart';

class RequestLiveTracker extends StatefulWidget {
  final BloodRequest request;

  const RequestLiveTracker({super.key, required this.request});

  @override
  State<RequestLiveTracker> createState() => _RequestLiveTrackerState();
}

class _RequestLiveTrackerState extends State<RequestLiveTracker> {
  List<Map<String, dynamic>> _donorResponses = [];
  bool _isLoading = true;
  String? _loadError;
  String? _requestError;
  bool _requestLoaded = false;
  bool _isCancelling = false;
  RealtimeChannel? _responseChannel;
  RealtimeChannel? _requestChannel;
  bool _responseLiveError = false;
  bool _requestLiveError = false;
  bool _disposed = false;
  Timer? _refreshTimer;
  int _refreshGeneration = 0;

  /// Latest copy of the request. widget.request is a snapshot from when the
  /// screen opened, so units_fulfilled / status would otherwise go stale.
  late BloodRequest _request;

  bool get _isOpen =>
      _request.status == RequestStatus.active ||
      _request.status == RequestStatus.escalating;

  bool get _canUpdateRequest =>
      _requestLoaded && _requestError == null && _isOpen && !_isCancelling;

  String? get _liveError => _responseLiveError || _requestLiveError
      ? 'Some live updates are unavailable. Pull down to refresh.'
      : null;

  @override
  void initState() {
    super.initState();
    _request = widget.request;
    _refresh();
    _subscribeToUpdates();
  }

  @override
  void dispose() {
    _disposed = true;
    _refreshTimer?.cancel();
    for (final channel in [_responseChannel, _requestChannel]) {
      if (channel != null) {
        unawaited(Supabase.instance.client.removeChannel(channel));
      }
    }
    super.dispose();
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    final generation = ++_refreshGeneration;
    await Future.wait([_loadResponses(generation), _reloadRequest(generation)]);
  }

  Future<void> _reloadRequest(int generation) async {
    try {
      final row = await Supabase.instance.client
          .from('blood_requests')
          .select()
          .eq('id', widget.request.id)
          .maybeSingle();
      if (!mounted || generation != _refreshGeneration) return;
      if (row == null) {
        setState(
          () => _requestError = 'Request status is unavailable. Please retry.',
        );
        return;
      }
      setState(() {
        _request = BloodRequest.fromJson(row);
        _requestLoaded = true;
        _requestError = null;
      });
    } catch (_) {
      if (!mounted || generation != _refreshGeneration) return;
      setState(
        () => _requestError = 'Could not refresh request status. Please retry.',
      );
    }
  }

  Future<void> _loadResponses(int generation) async {
    try {
      final response = await Supabase.instance.client
          .from('donor_responses')
          .select(
            'id,donor_id,status,is_cooldown_override,accepted_at,arrived_at,created_at',
          )
          .eq('request_id', widget.request.id)
          .order('created_at', ascending: true);
      if (!mounted || generation != _refreshGeneration) return;

      final summaries = List<Map<String, dynamic>>.from(
        await Supabase.instance.client.rpc(
              'get_hospital_donor_summaries',
              params: {'p_request_id': widget.request.id},
            )
            as List,
      );
      final byDonor = {for (final row in summaries) row['donor_id']: row};
      final projected = response
          .map(
            (row) => {
              ...row,
              'donor_profiles': {
                'id': row['donor_id'],
                ...?byDonor[row['donor_id']],
              },
            },
          )
          .toList();

      if (!mounted || generation != _refreshGeneration) return;
      setState(() {
        _loadError = null;
        _donorResponses = projected;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted || generation != _refreshGeneration) return;
      setState(() {
        _isLoading = false;
        _loadError = 'Could not refresh donor responses. Please retry.';
      });
    }
  }

  void _subscribeToUpdates() {
    final client = Supabase.instance.client;
    _responseChannel = client
        .channel('request-${widget.request.id}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'donor_responses',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'request_id',
            value: widget.request.id,
          ),
          // Any response change (incl. 'donated') can also change the request's
          // units_fulfilled/status, so refresh both.
          callback: (_) => _scheduleRefresh(),
        )
        .subscribe((status, _) => _connectionChanged(status, request: false));
    _requestChannel = client
        .channel(
          'bloodonor-hospital-request:${widget.request.id}',
          opts: const RealtimeChannelConfig(private: true),
        )
        .onBroadcast(
          event: 'request_updated',
          callback: (_) => _scheduleRefresh(),
        )
        .subscribe((status, _) => _connectionChanged(status, request: true));
  }

  void _connectionChanged(
    RealtimeSubscribeStatus status, {
    required bool request,
  }) {
    if (!mounted || _disposed) return;
    final failed =
        status == RealtimeSubscribeStatus.channelError ||
        status == RealtimeSubscribeStatus.timedOut ||
        status == RealtimeSubscribeStatus.closed;
    if (status != RealtimeSubscribeStatus.subscribed && !failed) return;
    if ((request ? _requestLiveError : _responseLiveError) != failed) {
      setState(() {
        if (request) {
          _requestLiveError = failed;
        } else {
          _responseLiveError = failed;
        }
      });
    }
    if (!failed) _scheduleRefresh();
  }

  void _scheduleRefresh() {
    if (!mounted || _disposed) return;
    _refreshTimer ??= Timer(const Duration(milliseconds: 200), () {
      _refreshTimer = null;
      if (!_disposed) unawaited(_refresh());
    });
  }

  @override
  Widget build(BuildContext context) {
    final request = _request;
    final scheme = Theme.of(context).colorScheme;
    final urgencyColor = switch (request.urgency) {
      Urgency.critical => AppColors.critical,
      Urgency.urgent => AppColors.urgent,
      Urgency.normal => AppColors.normal,
    };

    return Scaffold(
      appBar: AppBar(
        title: Text('Request: ${request.bloodGroupLabel}'),
        actions: [
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'cancel' && _canUpdateRequest) {
                _showCancelDialog(context);
              } else if (value == 'leads') {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => LeadsScreen(
                      requestId: request.id,
                      bloodGroup: request.bloodGroupLabel,
                    ),
                  ),
                );
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(value: 'leads', child: Text('View Leads')),
              if (_isOpen) ...[
                const PopupMenuDivider(),
                const PopupMenuItem(
                  enabled: false,
                  child: Text('Fulfilment is recorded automatically'),
                ),
                PopupMenuItem(
                  value: 'cancel',
                  enabled: _canUpdateRequest,
                  child: const Text('Cancel Request'),
                ),
              ],
            ],
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const LpHeader(
              eyebrow: 'Live coordination',
              title: 'Follow every response.',
              subtitle:
                  'Donor progress updates as responses are recorded. Pull down to refresh.',
            ),
            if (_loadError != null ||
                _requestError != null ||
                _liveError != null)
              LpEmptyState(
                icon: Icons.sync_problem,
                title: 'Updates unavailable',
                message: _requestError ?? _loadError ?? _liveError!,
                onRetry: _refresh,
              ),
            // Request header
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: urgencyColor,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Hero(
                        tag: 'request-blood-${request.id}',
                        child: BloodGroupBadge(
                          bloodGroup: request.bloodGroupLabel,
                          size: 56,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${request.units} unit${request.units > 1 ? 's' : ''} needed',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              request.urgency.name.toUpperCase(),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                letterSpacing: 1,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Stats row
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      Expanded(
                        child: _LiveStat(
                          icon: Icons.people,
                          label: 'Matched',
                          value: '${request.donorsNotified}',
                        ),
                      ),
                      Expanded(
                        child: _LiveStat(
                          icon: Icons.check_circle,
                          label: 'Responded',
                          value: _isLoading || _loadError != null
                              ? '—'
                              : '${_donorResponses.where((r) => _respondedStatuses.contains(r['status'])).length}',
                        ),
                      ),
                      Expanded(
                        child: _LiveStat(
                          icon: Icons.water_drop,
                          label: 'Fulfilled',
                          value: '${request.unitsFulfilled}/${request.units}',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            if (!_isOpen) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.normal.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'This request is ${request.status.name}.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(height: 20),
            ],

            // Blood drop fill animation
            _BloodDropProgress(
              fulfilled: request.unitsFulfilled,
              total: request.units,
            ),
            const SizedBox(height: 20),
            HospitalPushSummary(
              key: ValueKey(request.id),
              requestId: request.id,
              refreshGeneration: _refreshGeneration,
            ),
            const SizedBox(height: 20),

            // Patient story
            if (request.patientStory != null) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: scheme.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: urgencyColor.withValues(alpha: 0.3),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.favorite,
                          color: AppStatusColors.foreground(
                            scheme,
                            urgencyColor,
                          ),
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          "Patient's Story",
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: AppStatusColors.foreground(
                              scheme,
                              urgencyColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      request.patientStory!,
                      style: const TextStyle(
                        height: 1.5,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
            ],

            // Donor responses
            Text(
              'Donor Responses',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),

            if (_isLoading)
              const LpSkeleton(height: 160)
            else if (_donorResponses.isEmpty && _loadError == null)
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: scheme.surface,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.hourglass_empty,
                      size: 48,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Waiting for donor responses...',
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${request.donorsNotified} donors matched',
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              )
            else
              ..._donorResponses.map(
                (response) => _DonorResponseCard(
                  canConfirm: _canUpdateRequest && _loadError == null,
                  response: response,
                  onConfirmDonation: () => _confirmDonation(response),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDonation(Map<String, dynamic> response) async {
    if (!_canUpdateRequest || _loadError != null) return;
    final donorProfile = response['donor_profiles'];
    final donorId = donorProfile?['id'] as String?;
    final bloodGroup = donorProfile?['blood_group'] as String?;
    final rh = switch (donorProfile?['rh_factor']) {
      'positive' => '+',
      'negative' => '-',
      _ => null,
    };
    // Donor identity is anonymous to the hospital here; show blood group, never a UUID.
    final donorBloodGroup = bloodGroup != null && rh != null
        ? '${bloodGroup.toUpperCase()}$rh'
        : null;
    final donorName = donorBloodGroup == null
        ? 'Donor'
        : '$donorBloodGroup donor';

    if (donorId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Error: Donor ID not found')),
      );
      return;
    }

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ConfirmDonationScreen(
          donorId: donorId,
          donorName: donorName,
          bloodGroup: donorBloodGroup ?? 'Unavailable',
          requestId: widget.request.id,
        ),
      ),
    );
    if (mounted) await _refresh();
  }

  Future<void> _showCancelDialog(BuildContext context) async {
    if (!_canUpdateRequest) return;
    String? selectedReason;
    final reason = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Cancel Request'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Why are you cancelling?'),
              const SizedBox(height: 16),
              RadioGroup<String>(
                groupValue: selectedReason,
                onChanged: (v) => setDialogState(() => selectedReason = v),
                child: Column(
                  children:
                      [
                            'Found blood elsewhere',
                            'Patient condition changed',
                            'Created by mistake',
                          ]
                          .map(
                            (r) =>
                                RadioListTile<String>(title: Text(r), value: r),
                          )
                          .toList(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Back'),
            ),
            ElevatedButton(
              onPressed: selectedReason == null
                  ? null
                  : () => Navigator.pop(context, selectedReason),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.critical,
              ),
              child: const Text('Cancel Request'),
            ),
          ],
        ),
      ),
    );
    if (reason == null || !context.mounted || !_canUpdateRequest) return;
    setState(() => _isCancelling = true);
    final cancelled = await context.read<HospitalProvider>().cancelRequest(
      widget.request.id,
      reason,
    );
    if (!mounted) return;
    await _refresh();
    if (!context.mounted) return;
    setState(() => _isCancelling = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          cancelled
              ? 'Request cancelled.'
              : 'Cancellation could not be confirmed. Refresh and try again.',
        ),
      ),
    );
  }
}

const _respondedStatuses = {
  'accepted',
  'on_the_way',
  'delayed',
  'arrived',
  'confirmed',
  'donated',
  'stepped_back',
  'accident',
};

class _LiveStat extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _LiveStat({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, color: Colors.white, size: 20),
        const SizedBox(height: 4),
        Text(
          value,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
        Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white, fontSize: 12),
        ),
      ],
    );
  }
}

class _BloodDropProgress extends StatelessWidget {
  final int fulfilled;
  final int total;

  const _BloodDropProgress({required this.fulfilled, required this.total});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final progress = total > 0 ? fulfilled / total : 0.0;
    final success = AppStatusColors.foreground(scheme, AppColors.eligible);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(Icons.water_drop, color: scheme.primary),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Blood collection progress',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '$fulfilled / $total units',
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 12,
              backgroundColor: scheme.primaryContainer,
              valueColor: AlwaysStoppedAnimation<Color>(
                progress >= 1.0 ? success : scheme.primary,
              ),
            ),
          ),
          if (progress >= 1.0) ...[
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.check_circle, color: success, size: 16),
                const SizedBox(width: 4),
                Text(
                  'Fully Fulfilled!',
                  style: TextStyle(color: success, fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _DonorResponseCard extends StatelessWidget {
  final Map<String, dynamic> response;
  final VoidCallback onConfirmDonation;
  final bool canConfirm;

  const _DonorResponseCard({
    required this.canConfirm,
    required this.response,
    required this.onConfirmDonation,
  });

  @override
  Widget build(BuildContext context) {
    final status = response['status'] as String;
    final scheme = Theme.of(context).colorScheme;
    final statusColor = AppStatusColors.foreground(
      scheme,
      _statusColor(status),
    );
    final statusLabel = _statusLabel(status);
    final donor = response['donor_profiles'];

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: statusColor.withValues(alpha: 0.15),
          child: Icon(_statusIcon(status), color: statusColor, size: 20),
        ),
        title: Text(
          donor?['blood_group'] != null
              ? '${(donor['blood_group'] as String).toUpperCase()}${donor['rh_factor'] == 'positive' ? '+' : '-'} donor'
              : 'Donor',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Row(
          children: [
            Flexible(child: Text(statusLabel)),
            if (response['is_cooldown_override'] == true) ...[
              const SizedBox(width: 8),
              Tooltip(
                message: 'This donor is in a cooldown period.',
                child: Icon(
                  Icons.warning_amber_rounded,
                  size: 16,
                  color: AppStatusColors.foreground(scheme, AppColors.urgent),
                ),
              ),
            ],
          ],
        ),
        trailing: canConfirm && (status == 'arrived' || status == 'confirmed')
            ? ElevatedButton(
                onPressed: onConfirmDonation,
                style: ElevatedButton.styleFrom(
                  backgroundColor: scheme.secondary,
                  foregroundColor: scheme.onSecondary,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                ),
                child: const Text('Confirm', style: TextStyle(fontSize: 12)),
              )
            : null,
      ),
    );
  }

  Color _statusColor(String status) {
    return switch (status) {
      'notified' => AppColors.textSecondary,
      'accepted' => AppColors.eligible,
      'on_the_way' => AppColors.normal,
      'delayed' => AppColors.urgent,
      'arrived' => AppColors.eligible,
      'confirmed' => AppColors.normal,
      'donated' => AppColors.eligible,
      'stepped_back' => AppColors.cooldown,
      'accident' => AppColors.critical,
      'missed' => AppColors.cooldown,
      _ => AppColors.textSecondary,
    };
  }

  String _statusLabel(String status) {
    return switch (status) {
      'notified' => 'Matched — waiting for response',
      'accepted' => 'Accepted',
      'on_the_way' => 'On the way',
      'delayed' => 'Delayed',
      'arrived' => 'Arrived at hospital',
      'confirmed' => 'Presence confirmed',
      'donated' => 'Donation complete',
      'stepped_back' => 'Stepped back',
      'accident' => 'Accident reported',
      'missed' => 'No response',
      _ => status,
    };
  }

  IconData _statusIcon(String status) {
    return switch (status) {
      'notified' => Icons.notifications,
      'accepted' => Icons.check,
      'on_the_way' => Icons.directions_car,
      'delayed' => Icons.access_time,
      'arrived' => Icons.location_on,
      'confirmed' => Icons.verified,
      'donated' => Icons.bloodtype,
      'stepped_back' => Icons.arrow_back,
      'accident' => Icons.warning,
      'missed' => Icons.hourglass_empty,
      _ => Icons.info,
    };
  }
}
