import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/errors/app_exception.dart';
import 'browser_push.dart';
import 'device_token_lifecycle.dart';
import 'notification_installation.dart';

/// Background message handler — must be top-level function
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // The OS handles presentation. No message metadata is logged here.
}

class NotificationService {
  AppLifecycleListener? _appLifecycle;
  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<AuthState>? _authSub;
  bool _disposed = false;
  int _browserGeneration = 0;
  bool _revokingBrowser = false;
  final BrowserPush? _browser = kIsWeb ? BrowserPush() : null;
  late final FirebaseMessaging _fcm = FirebaseMessaging.instance;
  late final SupabaseClient _client = Supabase.instance.client;

  /// Initialize FCM and request permissions
  Future<void> initialize() async {
    if (_disposed) return;
    if (_browser != null) {
      // Browser permission must be requested from the settings button.
      deviceTokenLifecycle.resume();
      _listenToSession();
      _listenToResume();
      unawaited(refreshRegistration());
      return;
    }
    // Background registration starts platform work without returning its Future.
    // Fail through the provider's awaited initialization path before starting it
    // when Firebase has not been configured on this platform.
    Firebase.app();
    // Register background handler
    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

    // Request permission
    final settings = await _fcm.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      provisional: false,
    );

    if (_disposed) return;
    if (settings.authorizationStatus == AuthorizationStatus.denied) {
      final userId = _client.auth.currentUser?.id;
      if (userId != null) {
        await deviceTokenLifecycle.revokeRegistration(userId);
      }
      throw NotificationException('Notification permission denied');
    }

    deviceTokenLifecycle.resume();
    // Set up the listeners before fetching a token. On iOS APNs can finish
    // registration after the permission prompt returns.
    await _tokenRefreshSub?.cancel();
    if (_disposed) return;
    _tokenRefreshSub = _fcm.onTokenRefresh.listen((token) {
      final userId = _client.auth.currentUser?.id;
      if (userId != null) unawaited(_saveTokenToServer(token, userId));
    });
    // The provider initializes once; explicitly bind the existing device token
    // again after account switching, even when FCM has not refreshed it.
    await _authSub?.cancel();
    if (_disposed) return;
    _listenToSession();

    // Configure foreground presentation
    await _fcm.setForegroundNotificationPresentationOptions(
      alert: true,
      badge: true,
      sound: true,
    );
    if (_disposed) return;
    _listenToResume();
    unawaited(refreshRegistration());
  }

  void _listenToSession() {
    _authSub = _client.auth.onAuthStateChange.listen((state) {
      if (state.event == AuthChangeEvent.signedOut) {
        _browserGeneration++;
        _browser?.stopListening();
        if (BrowserPush.available) _browser?.clearPendingRoutes();
        deviceTokenLifecycle.suspend();
      } else if (state.event == AuthChangeEvent.signedIn) {
        _browserGeneration++;
        _browser?.stopListening();
        deviceTokenLifecycle.resume();
        // Leave Supabase's auth callback before using Auth/PostgREST.
        unawaited(Future<void>(refreshRegistration));
      }
    });
  }

  void _listenToResume() {
    _appLifecycle = AppLifecycleListener(
      onResume: () => unawaited(refreshRegistration()),
    );
  }

  /// Save FCM token to Supabase for targeted notifications
  Future<void> refreshRegistration() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;
    if (_browser != null) {
      try {
        await _registerBrowserToken(userId);
      } catch (_) {
        debugPrint('Could not refresh browser notifications for this session');
      }
    } else {
      await _registerCurrentToken(userId);
    }
  }

  /// Called directly by the browser settings action, while a user gesture is active.
  Future<void> enableBrowserPush() async {
    final browser = _browser;
    final session = _client.auth.currentSession;
    final generation = _browserGeneration;
    if (_disposed ||
        browser == null ||
        session == null ||
        !BrowserPush.available) {
      throw const NotificationException(
        'Browser notifications are unavailable',
      );
    }
    final granted = await browser.requestPermission();
    if (_disposed ||
        generation != _browserGeneration ||
        session != _client.auth.currentSession) {
      throw const NotificationException('Your session changed during setup');
    }
    if (!granted) {
      await _registerBrowserToken(session.user.id);
      throw const NotificationException(
        'Browser notification permission is required',
      );
    }
    await _registerBrowserToken(session.user.id, enable: true);
  }

  Future<void> disableBrowserPush() async {
    final browser = _browser;
    final userId = _client.auth.currentUser?.id;
    if (_disposed || browser == null || userId == null) return;
    _browserGeneration++;
    _revokingBrowser = true;
    browser.stopListening();
    try {
      if (BrowserPush.available) {
        await browser.exclusive(
          () => deviceTokenLifecycle.revokeRegistration(userId),
        );
      } else {
        // Disabling must still work if this build is missing Firebase config.
        await deviceTokenLifecycle.revokeRegistration(userId);
      }
    } finally {
      _revokingBrowser = false;
    }
  }

  Future<void> _registerBrowserToken(
    String userId, {
    bool enable = false,
  }) async {
    final browser = _browser;
    if (browser == null || !BrowserPush.available) return;
    final session = _client.auth.currentSession;
    final generation = _browserGeneration;
    bool current() =>
        !_disposed &&
        !_revokingBrowser &&
        session?.user.id == userId &&
        session == _client.auth.currentSession &&
        generation == _browserGeneration;
    await browser.exclusive(() async {
      if (!current()) return;

      if (!enable || !browser.granted) {
        final existing = await notificationInstallation.settings();
        if (!current()) return;
        if (!browser.granted) {
          browser.stopListening();
          if (existing.registered) {
            await deviceTokenLifecycle.revokeRegistration(userId);
          }
          return;
        }
        // OS/browser permission applies to the whole origin. A different
        // account must explicitly enable alerts before rebinding the token.
        if (!existing.registered) {
          browser.stopListening();
          return;
        }
      }

      final token = await browser.token();
      if (!current() || !browser.granted) return;
      await deviceTokenLifecycle.register(token, userId);
      if (current()) await browser.listen();
    });
  }

  Future<void> _registerCurrentToken(String userId) async {
    try {
      if (_disposed) return;
      final settings = await _fcm.getNotificationSettings();
      if (_disposed) return;
      if (settings.authorizationStatus == AuthorizationStatus.denied ||
          settings.authorizationStatus == AuthorizationStatus.notDetermined) {
        await deviceTokenLifecycle.revokeRegistration(userId);
        return;
      }
      if (defaultTargetPlatform == TargetPlatform.iOS &&
          await _fcm.getAPNSToken() == null) {
        return;
      }
      if (_disposed || _client.auth.currentUser?.id != userId) return;
      final token = await _fcm.getToken();
      if (_disposed) return;
      if (token != null) await _saveTokenToServer(token, userId);
    } catch (_) {
      debugPrint('Could not register notifications for this session');
    }
  }

  Future<void> _saveTokenToServer(String token, String userId) async {
    try {
      await deviceTokenLifecycle.register(token, userId);
    } catch (_) {
      debugPrint('Notification registration unavailable');
    }
  }

  /// Listen for foreground messages
  Stream<RemoteMessage> get onForegroundMessage =>
      _browser?.messages ?? FirebaseMessaging.onMessage;

  /// Listen for message tap (opens app)
  Stream<RemoteMessage> get onMessageOpenedApp => _browser == null
      ? FirebaseMessaging.onMessageOpenedApp
      : const Stream.empty();

  /// Check if app was opened from a notification
  Future<RemoteMessage?> getInitialMessage() async {
    return _browser == null ? await _fcm.getInitialMessage() : null;
  }

  void dispose() {
    _disposed = true;
    _browser?.dispose();
    _appLifecycle?.dispose();
    unawaited(_tokenRefreshSub?.cancel());
    unawaited(_authSub?.cancel());
  }
}
