import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:provider/provider.dart';
import 'package:bloodonor/core/services/navigation_service.dart';
import 'package:bloodonor/features/community/presentation/community_sos_screen.dart';
import 'package:bloodonor/features/matching/logic/matching_provider.dart';
import 'package:bloodonor/features/notifications/logic/notification_provider.dart';

const requestId = '00000000-0000-4000-8000-000000000001';
Map<String, dynamic> sos() => {
  'id': requestId,
  'hospital_id': 'hospital',
  'hospital_name': 'Test hospital',
  'blood_group': 'o',
  'rh_factor': 'positive',
  'units': 1,
  'urgency': 'urgent',
  'status': 'active',
  'created_at': '2026-11-15T00:00:00Z',
};

class FakeMatching extends MatchingProvider {
  final pending = Completer<Map<String, dynamic>?>();
  @override
  Future<Map<String, dynamic>?> getCommunitySos(String id) => pending.future;
}

void main() {
  Future<void> mount(WidgetTester tester, FakeMatching matching) async {
    await tester.pumpWidget(
      ChangeNotifierProvider<MatchingProvider>.value(
        value: matching,
        child: MaterialApp(
          navigatorKey: NavigationService.navigatorKey,
          home: const Scaffold(body: Text('Home')),
        ),
      ),
    );
  }

  testWidgets('SOS uses minimal authorized projection and opens form', (
    tester,
  ) async {
    final matching = FakeMatching();
    final notifications = NotificationProvider(currentUserId: () => 'A');
    addTearDown(notifications.dispose);
    addTearDown(matching.dispose);
    await mount(tester, matching);
    final handled = notifications.handleMessage(
      const RemoteMessage(
        data: {'type': 'community_sos', 'request_id': requestId},
      ),
    );
    matching.pending.complete(sos());
    await handled;
    await tester.pumpAndSettle();
    expect(find.byType(CommunitySosScreen), findsOneWidget);
    expect(find.text('Test hospital'), findsOneWidget);
  });
  testWidgets('account switch suppresses an in-flight notification route', (
    tester,
  ) async {
    String? user = 'A';
    final matching = FakeMatching();
    final notifications = NotificationProvider(currentUserId: () => user);
    addTearDown(notifications.dispose);
    addTearDown(matching.dispose);
    await mount(tester, matching);
    final handled = notifications.handleMessage(
      const RemoteMessage(
        data: {'type': 'community_sos', 'request_id': requestId},
      ),
    );
    user = 'B';
    matching.pending.complete(sos());
    await handled;
    await tester.pumpAndSettle();
    expect(find.byType(CommunitySosScreen), findsNothing);
    expect(find.text('Home'), findsOneWidget);
  });
  testWidgets('failed SOS read is actionable and never opens form', (
    tester,
  ) async {
    final matching = FakeMatching();
    final notifications = NotificationProvider(currentUserId: () => 'A');
    addTearDown(notifications.dispose);
    addTearDown(matching.dispose);
    await mount(tester, matching);
    final handled = notifications.handleMessage(
      const RemoteMessage(
        data: {'type': 'community_sos', 'request_id': requestId},
      ),
    );
    matching.pending.completeError(StateError('offline'));
    await handled;
    await tester.pump();
    expect(find.byType(CommunitySosScreen), findsNothing);
    expect(notifications.error, contains('Check your connection'));
  });

  testWidgets(
    'ending a session drops pending navigation after same-user sign-in',
    (tester) async {
      String? user = 'A';
      final matching = FakeMatching();
      final notifications = NotificationProvider(currentUserId: () => user);
      addTearDown(notifications.dispose);
      addTearDown(matching.dispose);
      await mount(tester, matching);
      final handled = notifications.handleMessage(
        const RemoteMessage(
          data: {'type': 'community_sos', 'request_id': requestId},
        ),
      );
      user = null;
      notifications.invalidateSession();
      user = 'A';
      notifications.invalidateSession();
      matching.pending.complete(sos());
      await handled;
      await tester.pumpAndSettle();
      expect(find.text('Home'), findsOneWidget);
      expect(find.byType(CommunitySosScreen), findsNothing);
    },
  );
}
