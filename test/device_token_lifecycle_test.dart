import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:bloodonor/features/notifications/data/device_token_lifecycle.dart';

void main() {
  test(
    'logout waits for in-flight registration and rejects queued refresh',
    () async {
      String? user = 'A';
      final started = Completer<void>();
      final finish = Completer<void>();
      final events = <String>[];
      final lifecycle = DeviceTokenLifecycle(
        currentUserId: () => user,
        registerToken: (token) async {
          events.add('register:$token');
          started.complete();
          await finish.future;
        },
        revokeToken: () async => events.add('revoke'),
      );
      final registration = lifecycle.register('initial', 'A');
      await started.future;
      final queued = lifecycle.register('stale', 'A');
      final logout = lifecycle.signOut(() async {
        events.add('signout');
        user = null;
      });
      final refresh = lifecycle.register('refresh', 'A');
      finish.complete();
      await Future.wait([registration, queued, logout, refresh]);
      expect(events, ['register:initial', 'revoke', 'signout']);
      user = 'B';
      lifecycle.resume();
      // A's delayed token fetch must not attach to B.
      await lifecycle.register('old-account', 'A');
      expect(events.length, 3);
    },
  );

  test(
    'revocation failure prevents signout and subsequent refresh writes',
    () async {
      var registrations = 0;
      var signedOut = false;
      final lifecycle = DeviceTokenLifecycle(
        currentUserId: () => 'A',
        registerToken: (_) async {
          registrations++;
        },
        revokeToken: () async => throw StateError('offline'),
      );
      await expectLater(
        lifecycle.signOut(() async {
          signedOut = true;
        }),
        throwsStateError,
      );
      await lifecycle.register('refresh', 'A');
      expect(signedOut, false);
      expect(registrations, 0);
    },
  );
}
