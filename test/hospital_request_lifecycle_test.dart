import 'dart:async';
import 'dart:convert';

import 'package:bloodonor/core/errors/app_exception.dart';
import 'package:bloodonor/features/hospital/data/hospital_service.dart';
import 'package:bloodonor/features/hospital/logic/hospital_provider.dart';
import 'package:bloodonor/features/hospital/presentation/request_detail_screen.dart';
import 'package:bloodonor/shared/models/blood_request.dart';
import 'package:bloodonor/shared/models/enums.dart';
import 'package:bloodonor/shared/models/hospital_profile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

BloodRequest request(RequestStatus status) => BloodRequest(
  id: 'synthetic-request',
  hospitalId: 'synthetic-hospital',
  bloodGroup: BloodGroup.o,
  rhFactor: RhFactor.positive,
  units: 2,
  urgency: Urgency.urgent,
  status: status,
  createdAt: DateTime(2026),
);

class LifecycleService implements HospitalService {
  final cancellation = Completer<void>();
  List<BloodRequest> rows = [request(RequestStatus.active)];
  bool failReload = false;

  @override
  Future<HospitalProfile?> getHospitalProfile(String userId) async =>
      HospitalProfile(
        id: 'synthetic-hospital',
        userId: userId,
        hospitalName: 'Synthetic hospital',
        address: 'Synthetic address',
      );

  @override
  Future<List<BloodRequest>> getHospitalRequests(String hospitalId) async {
    if (failReload) throw StateError('synthetic refresh failure');
    return rows;
  }

  @override
  Future<void> cancelRequest(String id, String reason) => cancellation.future;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('cancellation server acknowledgement', () {
    HospitalService serviceWith(http.Response Function(http.Request) respond) {
      final client = SupabaseClient(
        'https://synthetic.invalid',
        'synthetic-public-key',
        httpClient: MockClient((request) async {
          final response = respond(request);
          return http.Response.bytes(
            response.bodyBytes,
            response.statusCode,
            headers: response.headers,
            request: request,
          );
        }),
      );
      addTearDown(client.dispose);
      return HospitalService(client: client);
    }

    test(
      'only active requests are updated and returned status is checked',
      () async {
        var calls = 0;
        final service = serviceWith((request) {
          calls++;
          expect(request.method, 'PATCH');
          expect(request.url.path, '/rest/v1/blood_requests');
          expect(request.url.queryParameters['id'], 'eq.synthetic-request');
          expect(
            request.url.queryParameters['status'],
            'in.("active","escalating")',
          );
          expect(request.url.queryParameters['select'], 'id,status');
          final payload = jsonDecode(request.body) as Map<String, dynamic>;
          expect(payload['status'], 'cancelled');
          expect(payload['cancel_reason'], 'Created by mistake');
          expect(payload.containsKey('fulfilled_at'), isFalse);
          return http.Response(
            '{"id":"synthetic-request","status":"cancelled"}',
            200,
            headers: {'content-type': 'application/json'},
          );
        });
        await service.cancelRequest('synthetic-request', 'Created by mistake');
        expect(calls, 1);
      },
    );

    for (final (body, statusCode) in [
      (
        '{"code":"PGRST116","details":"The result contains 0 rows","message":"JSON object requested, multiple (or no) rows returned"}',
        406,
      ),
      ('{"id":"synthetic-request","status":"fulfilled"}', 200),
      ('{"id":"other-request","status":"cancelled"}', 200),
    ]) {
      test('does not acknowledge missing or closed request: $body', () async {
        final service = serviceWith(
          (_) => http.Response(
            body,
            statusCode,
            headers: {'content-type': 'application/json'},
          ),
        );
        await expectLater(
          service.cancelRequest('synthetic-request', 'Created by mistake'),
          throwsA(isA<ServerException>()),
        );
      });
    }

    test('permission denial remains a failure', () async {
      final service = serviceWith(
        (_) => http.Response(
          '{"code":"42501","message":"permission denied"}',
          403,
          headers: {'content-type': 'application/json'},
        ),
      );
      await expectLater(
        service.cancelRequest('synthetic-request', 'Created by mistake'),
        throwsA(isA<ServerException>()),
      );
    });
  });

  test('escalating requests stay out of past requests', () async {
    final service = LifecycleService()
      ..rows = [
        request(RequestStatus.active),
        request(RequestStatus.escalating),
        request(RequestStatus.fulfilled),
        request(RequestStatus.cancelled),
      ];
    final provider = HospitalProvider(service: service);
    addTearDown(provider.dispose);
    await provider.loadProfile('synthetic-user');
    expect(provider.activeRequests.map((r) => r.status), [
      RequestStatus.active,
      RequestStatus.escalating,
    ]);
    expect(provider.pastRequests.map((r) => r.status), [
      RequestStatus.fulfilled,
      RequestStatus.cancelled,
    ]);
  });

  test(
    'old account cancellation cannot report success in a new session',
    () async {
      final service = LifecycleService();
      final provider = HospitalProvider(service: service);
      addTearDown(provider.dispose);
      await provider.loadProfile('synthetic-user');
      final pending = provider.cancelRequest(
        'synthetic-request',
        'Created by mistake',
      );
      provider.reset();
      service.cancellation.complete();
      expect(await pending, isFalse);
      expect(provider.requests, isEmpty);
      expect(provider.error, isNull);
    },
  );

  for (final (succeeds, refreshFails) in [
    (true, false),
    (true, true),
    (false, false),
  ]) {
    testWidgets(
      'cancellation UI waits for server; success=$succeeds, refreshFails=$refreshFails',
      (tester) async {
        final service = LifecycleService();
        final provider = HospitalProvider(service: service);
        await provider.loadProfile('synthetic-user');
        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: provider,
            child: MaterialApp(
              home: RequestDetailScreen(request: service.rows.single),
            ),
          ),
        );
        await tester.ensureVisible(find.text('Cancel request'));
        await tester.tap(find.text('Cancel request'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Created by mistake'));
        await tester.pumpAndSettle();
        expect(find.text('Request cancelled.'), findsNothing);
        if (succeeds) {
          service.failReload = refreshFails;
          service.rows = [request(RequestStatus.cancelled)];
          service.cancellation.complete();
        } else {
          service.cancellation.completeError(StateError('synthetic denial'));
        }
        await tester.pumpAndSettle();
        expect(
          find.text(
            succeeds
                ? refreshFails
                      ? 'Request cancelled. Refresh to see its latest status.'
                      : 'Request cancelled.'
                : 'Cancellation could not be confirmed. Refresh and try again.',
          ),
          findsOneWidget,
        );
        if (!succeeds) expect(find.text('Request cancelled.'), findsNothing);
        await tester.pumpWidget(const SizedBox());
        provider.dispose();
      },
    );
  }
}
