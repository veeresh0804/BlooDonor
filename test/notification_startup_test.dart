import 'dart:async';

import 'package:bloodonor/features/notifications/data/notification_service.dart';
import 'package:bloodonor/features/notifications/logic/notification_provider.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';

class _StartupService extends NotificationService {
  final foreground = StreamController<RemoteMessage>();
  final initialMessage = Completer<RemoteMessage?>();

  @override
  Future<void> initialize() async {}

  @override
  Future<RemoteMessage?> getInitialMessage() => initialMessage.future;

  @override
  Stream<RemoteMessage> get onForegroundMessage => foreground.stream;

  @override
  Stream<RemoteMessage> get onMessageOpenedApp => const Stream.empty();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'missing Firebase is reported without throwing during startup',
    () async {
      final provider = NotificationProvider();
      addTearDown(provider.dispose);
      await provider.initialize();
      expect(provider.isInitialized, isFalse);
      expect(provider.error, isNotNull);
      final error = provider.error;
      await provider.initialize();
      expect(provider.error, error);
    },
  );

  test(
    'live delivery remains active after launch-message lookup fails',
    () async {
      final service = _StartupService();
      final provider = NotificationProvider(
        serviceFactory: () => service,
        currentUserId: () => null,
      );
      addTearDown(service.foreground.close);
      addTearDown(provider.dispose);

      final startup = provider.initialize();
      service.initialMessage.completeError(StateError('Lookup unavailable'));
      await startup;
      expect(provider.isInitialized, isTrue);
      expect(provider.error, isNull);

      final observed = Completer<RemoteMessage?>();
      provider.addListener(() => observed.complete(provider.lastMessage));
      const message = RemoteMessage(messageId: 'synthetic-live-message');
      service.foreground.add(message);
      expect(await observed.future, message);
    },
  );
}
