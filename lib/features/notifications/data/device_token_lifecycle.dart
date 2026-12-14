import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'notification_installation.dart';

/// Serializes registration and logout on this installation. Suspending happens
/// before awaiting the queue, so refresh callbacks cannot race a revocation.
class DeviceTokenLifecycle {
  DeviceTokenLifecycle({
    required this.currentUserId,
    required this.registerToken,
    required this.revokeToken,
  });

  final String? Function() currentUserId;
  final Future<void> Function(String token) registerToken;
  final Future<void> Function() revokeToken;
  Future<void> _tail = Future<void>.value();
  bool _suspended = false;
  int _generation = 0;

  Future<void> _enqueue(Future<void> Function() operation) {
    final result = _tail.then((_) => operation());
    _tail = result.then<void>(
      (_) {},
      onError: (Object error, StackTrace stack) {},
    );
    return result;
  }

  void resume() {
    _generation++;
    _suspended = false;
  }

  void suspend() {
    _generation++;
    _suspended = true;
  }

  Future<void> register(String token, String userId) {
    final generation = _generation;
    return _enqueue(() async {
      if (_suspended ||
          generation != _generation ||
          currentUserId() != userId) {
        return;
      }
      await registerToken(token);
    });
  }

  Future<void> revokeRegistration(String userId) {
    final generation = _generation;
    return _enqueue(() async {
      if (_suspended ||
          generation != _generation ||
          currentUserId() != userId) {
        return;
      }
      await revokeToken();
    });
  }

  Future<void> signOut(Future<void> Function() endSession) {
    final userId = currentUserId();
    suspend();
    return _enqueue(() async {
      if (currentUserId() != userId) {
        throw StateError('Account changed during sign out');
      }
      if (userId != null) await revokeToken();
      if (currentUserId() != userId) {
        throw StateError('Account changed during sign out');
      }
      await endSession();
    });
  }
}

final deviceTokenLifecycle = DeviceTokenLifecycle(
  currentUserId: () => Supabase.instance.client.auth.currentUser?.id,
  registerToken: notificationInstallation.register,
  revokeToken: notificationInstallation.revoke,
);
