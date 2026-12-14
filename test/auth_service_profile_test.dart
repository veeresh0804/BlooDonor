import 'dart:convert';

import 'package:bloodonor/core/errors/app_exception.dart' as app;
import 'package:bloodonor/features/auth/data/auth_service.dart';
import 'package:bloodonor/shared/models/enums.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  const userId = 'synthetic-user';
  const verifiedPhone = '+919000000001';
  late AuthService service;
  late List<http.Request> requests;

  setUp(() async {
    requests = [];
    final client = SupabaseClient(
      'https://synthetic.invalid',
      'synthetic-public-key',
      httpClient: MockClient((request) async {
        requests.add(request);
        return http.Response(
          request.method == 'POST' ? '' : '[{"id":"$userId"}]',
          request.method == 'POST' ? 201 : 200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }),
    );
    addTearDown(client.dispose);
    await client.auth.recoverSession(
      jsonEncode({
        'access_token': 'synthetic-token',
        'token_type': 'bearer',
        'user': {
          'id': userId,
          'aud': 'authenticated',
          'phone': verifiedPhone.substring(1),
          'created_at': '2026-01-01T00:00:00Z',
        },
      }),
    );
    service = AuthService(client: client);
  });

  test(
    'profile creation uses the verified number and preserves existing rows',
    () async {
      await service.createUserProfile(
        name: 'Synthetic user',
        phone: verifiedPhone,
        role: UserRole.donor,
      );

      expect(requests.map((request) => request.method), ['POST', 'GET']);
      final save = requests.first;
      expect(save.url.path, '/rest/v1/users');
      expect(save.url.queryParameters['on_conflict'], 'id');
      expect(save.headers['prefer'], contains('resolution=ignore-duplicates'));
      expect(jsonDecode(save.body), {
        'id': userId,
        'name': 'Synthetic user',
        'phone': verifiedPhone,
        'role': 'donor',
        'email': null,
      });
      expect(requests.last.url.queryParameters['id'], 'eq.$userId');
    },
  );

  test(
    'profile creation rejects a different number before any writes',
    () async {
      await expectLater(
        service.createUserProfile(
          name: 'Synthetic user',
          phone: '+919000000002',
          role: UserRole.donor,
        ),
        throwsA(isA<app.AuthException>()),
      );
      expect(requests, isEmpty);
    },
  );
}
