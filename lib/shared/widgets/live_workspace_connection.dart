import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/network/browser_connection.dart';

enum _Availability { unknown, reachable, browserOffline, unconfirmed }

/// Checks the signed-in account's own lightweight profile lookup. This is a
/// backend reachability signal, not a guarantee that any particular read or
/// write will succeed. Only reads are refreshed after a successful check.
class LiveWorkspaceConnection extends StatefulWidget {
  const LiveWorkspaceConnection({
    super.key,
    this.onRefresh,
    required this.child,
  });

  final Future<void> Function(String userId)? onRefresh;
  final Widget child;

  static int refreshRevisionOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<_WorkspaceRefresh>()
          ?.revision ??
      0;

  @override
  State<LiveWorkspaceConnection> createState() =>
      _LiveWorkspaceConnectionState();
}

class _LiveWorkspaceConnectionState extends State<LiveWorkspaceConnection> {
  late final AppLifecycleListener _lifecycle;
  late final StreamSubscription<bool> _browserSubscription;
  Timer? _scheduledCheck;
  _Availability _availability = _Availability.unknown;
  bool _routeIsCurrent = false;
  bool _hasEnteredRoute = false;
  bool _checking = false;
  bool _checkQueued = false;
  bool _refreshRequested = false;
  int _refreshRevision = 0;

  bool get _mayCheck {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    return _routeIsCurrent &&
        (lifecycle == null || lifecycle == AppLifecycleState.resumed);
  }

  bool get _showNotice =>
      _availability == _Availability.browserOffline ||
      _availability == _Availability.unconfirmed;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () => _requestCheck(refresh: true),
    );
    _browserSubscription = browserConnectionChanges.listen((online) {
      if (online) {
        _requestCheck(refresh: true);
      } else if (mounted) {
        setState(() => _availability = _Availability.browserOffline);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final active = ModalRoute.isCurrentOf(context) ?? true;
    if (active && !_routeIsCurrent) {
      // The initial screen already loads its normal content.
      _routeIsCurrent = true;
      _requestCheck(refresh: _hasEnteredRoute);
      _hasEnteredRoute = true;
    } else {
      _routeIsCurrent = active;
    }
  }

  void _requestCheck({required bool refresh}) {
    if (!mounted || !_mayCheck) return;
    final client = _configuredClient();
    if (client?.auth.currentSession == null) return;
    _checkQueued = true;
    _refreshRequested |= refresh;
    if (_checking || _scheduledCheck != null) return;
    _scheduledCheck = Timer(const Duration(milliseconds: 250), () {
      _scheduledCheck = null;
      unawaited(_checkConnection());
    });
  }

  Future<void> _checkConnection() async {
    if (!mounted || !_mayCheck || _checking) return;
    final refresh = _refreshRequested || _showNotice;
    _checkQueued = false;
    _refreshRequested = false;

    final client = _configuredClient();
    final session = client?.auth.currentSession;
    if (client == null || session == null) return;
    if (browserIsOnline == false) {
      setState(() => _availability = _Availability.browserOffline);
      return;
    }

    setState(() => _checking = true);
    var reachable = false;
    try {
      // A missing profile row is valid during onboarding. The response still
      // proves that this authorized route answered.
      await client
          .from('users')
          .select('id')
          .eq('id', session.user.id)
          .limit(1)
          .retry(enabled: false)
          .timeout(const Duration(seconds: 5));
      reachable = true;
    } catch (_) {
      // Never echo gateway, auth or transport error details into the UI.
    }
    if (!mounted) return;
    final sameSession = session == client.auth.currentSession;
    final online = browserIsOnline != false;
    final refreshContent =
        _mayCheck && sameSession && reachable && online && refresh;
    setState(() {
      _checking = false;
      if (sameSession && _mayCheck) {
        _availability = !online
            ? _Availability.browserOffline
            : reachable
            ? _Availability.reachable
            : _Availability.unconfirmed;
        if (refreshContent) _refreshRevision++;
      }
    });
    if (refreshContent) {
      final onRefresh = widget.onRefresh;
      if (onRefresh != null)
        unawaited(_refreshContent(onRefresh, session.user.id));
    }
    if (_checkQueued) _requestCheck(refresh: _refreshRequested);
  }

  SupabaseClient? _configuredClient() {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  Future<void> _refreshContent(
    Future<void> Function(String) onRefresh,
    String userId,
  ) async {
    try {
      await onRefresh(userId);
    } catch (_) {
      // The individual workspace keeps responsibility for its read errors.
    }
  }

  @override
  void dispose() {
    _scheduledCheck?.cancel();
    _lifecycle.dispose();
    unawaited(_browserSubscription.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      children: [
        if (_showNotice)
          Material(
            color: colors.errorContainer,
            child: SizedBox(
              width: double.infinity,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                child: Wrap(
                  spacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Icon(
                      Icons.cloud_off_outlined,
                      color: colors.onErrorContainer,
                    ),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        _checking
                            ? 'Checking the connection…'
                            : _availability == _Availability.browserOffline
                            ? 'Your browser is offline. Information may be out of date.'
                            : 'Live connection could not be confirmed. Information may be out of date.',
                        style: TextStyle(color: colors.onErrorContainer),
                      ),
                    ),
                    TextButton(
                      onPressed: _checking
                          ? null
                          : () => _requestCheck(refresh: true),
                      style: TextButton.styleFrom(
                        foregroundColor: colors.onErrorContainer,
                      ),
                      child: const Text('Retry connection'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        Expanded(
          child: _WorkspaceRefresh(
            revision: _refreshRevision,
            child: widget.child,
          ),
        ),
      ],
    );
  }
}

class _WorkspaceRefresh extends InheritedWidget {
  const _WorkspaceRefresh({required this.revision, required super.child});

  final int revision;

  @override
  bool updateShouldNotify(_WorkspaceRefresh oldWidget) =>
      revision != oldWidget.revision;
}
