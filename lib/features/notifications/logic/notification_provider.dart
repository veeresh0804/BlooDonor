import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/services/navigation_service.dart';
import '../../../shared/models/blood_request.dart';
import '../../community/presentation/community_sos_screen.dart';
import '../../donor/presentation/emergency_card_screen.dart';
import '../../matching/logic/matching_provider.dart';
import '../data/notification_service.dart';

class NotificationProvider extends ChangeNotifier {
  NotificationProvider({
    NotificationService Function()? serviceFactory,
    String? Function()? currentUserId,
  }) : _serviceFactory = serviceFactory ?? NotificationService.new,
       _currentUserId =
           currentUserId ??
           (() => Supabase.instance.client.auth.currentUser?.id);

  final NotificationService Function() _serviceFactory;
  final String? Function() _currentUserId;
  NotificationService? _service;
  RemoteMessage? _lastMessage;
  bool _isInitialized = false;
  bool _isInitializing = false;
  bool _attempted = false;
  bool _disposed = false;
  int _sessionGeneration = 0;
  String? _registeredUser;
  String? _error;
  StreamSubscription<RemoteMessage>? _foregroundSub;
  StreamSubscription<RemoteMessage>? _openedSub;

  RemoteMessage? get lastMessage => _lastMessage;
  bool get isInitialized => _isInitialized;
  String? get error => _error;

  Future<void> retryRegistration() async {
    if (kIsWeb) {
      final service = _service;
      if (_disposed || service == null || !_isInitialized) {
        throw StateError('Browser notification settings are not ready');
      }
      await service.enableBrowserPush();
      return;
    }
    if (_disposed || _isInitializing) return;
    if (_isInitialized) {
      await _service?.refreshRegistration();
      return;
    }
    _attempted = false;
    _error = null;
    await initialize();
  }

  Future<void> disableBrowserPush() async {
    final service = _service;
    if (_disposed || service == null || !_isInitialized) {
      throw StateError('Browser notification settings are not ready');
    }
    await service.disableBrowserPush();
  }

  Future<void> initialize() async {
    if (_disposed) return;
    if (_isInitialized) {
      final userId = _currentUserId();
      if (userId != null && userId != _registeredUser) {
        _registeredUser = userId;
        await _service?.refreshRegistration();
      }
      return;
    }
    if (_isInitializing || _attempted) return;
    _isInitializing = true;
    _attempted = true;
    final generation = _sessionGeneration;
    try {
      final service = _service = _serviceFactory();
      await service.initialize();
      if (_disposed) {
        service.dispose();
        return;
      }
      _registeredUser = _currentUserId();
      void receive(RemoteMessage message) {
        if (_disposed) return;
        _lastMessage = message;
        notifyListeners();
        unawaited(handleMessage(message));
      }

      _foregroundSub = service.onForegroundMessage.listen(receive);
      _openedSub = service.onMessageOpenedApp.listen(receive);
      _isInitialized = true;
      RemoteMessage? initial;
      try {
        initial = await service.getInitialMessage();
      } catch (_) {
        // A failed launch-message lookup does not disable the live streams.
      }
      if (initial != null && generation == _sessionGeneration) {
        receive(initial);
      }
      if (!_disposed) notifyListeners();
    } catch (_) {
      unawaited(_foregroundSub?.cancel());
      unawaited(_openedSub?.cancel());
      _service?.dispose();
      _service = null;
      _isInitialized = false;
      if (!_disposed) {
        _error = 'Notifications are unavailable. Please try again later.';
        notifyListeners();
      }
    } finally {
      _isInitializing = false;
    }
  }

  /// Message data is a hint only. Backend reads must authorize the current
  /// account, and a completed read must never navigate a different account.
  Future<void> handleMessage(RemoteMessage message) async {
    if (_disposed) return;
    final context = NavigationService.navigatorKey.currentContext;
    final userId = _currentUserId();
    if (context == null || userId == null) return;
    final generation = _sessionGeneration;
    bool stillCurrent() =>
        !_disposed &&
        context.mounted &&
        generation == _sessionGeneration &&
        _currentUserId() == userId;
    try {
      final data = message.data;
      final type = data['type'];
      if (type == 'emergency_resolved') {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('An emergency was resolved. Thank you!'),
          ),
        );
        return;
      }
      if (![
        'emergency_request',
        'cooldown_override_request',
        'community_sos',
      ].contains(type)) {
        return;
      }
      final requestId = data['request_id'];
      if (requestId is! String ||
          !RegExp(
            r'^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$',
            caseSensitive: false,
          ).hasMatch(requestId)) {
        return;
      }
      final matching = context.read<MatchingProvider>();
      Widget destination;
      if (type == 'community_sos') {
        final row = await matching.getCommunitySos(requestId);
        if (!stillCurrent() || row == null) return;
        destination = CommunitySosScreen(
          request: BloodRequest.fromJson(row),
          hospitalName: row['hospital_name'] as String,
        );
      } else {
        final request = await matching.getBloodRequestById(requestId);
        if (!stillCurrent() || request == null) return;
        final name = await matching.getHospitalName(request.hospitalId);
        if (!stillCurrent()) return;
        // The card reads the saved donor response before offering any action.
        // The push label itself cannot establish a cooldown override.
        destination = EmergencyCardScreen(
          request: request,
          hospitalName: name,
          distanceKm: -1,
        );
      }
      if (!stillCurrent()) return;
      unawaited(
        NavigationService.navigatorKey.currentState?.push<void>(
          MaterialPageRoute(
            builder: (_) => destination,
            fullscreenDialog: true,
          ),
        ),
      );
    } catch (_) {
      if (stillCurrent() && context.mounted) {
        _error =
            'Could not load the notification. Check your connection and try again.';
        notifyListeners();
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_error!)));
      }
    }
  }

  /// Invalidate pending reads even when a different session reuses the same ID.
  /// AuthGate invokes this synchronously before the next frame resets providers.
  void invalidateSession() {
    _sessionGeneration++;
    _lastMessage = null;
    _registeredUser = null;
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_foregroundSub?.cancel());
    unawaited(_openedSub?.cancel());
    _service?.dispose();
    super.dispose();
  }
}
