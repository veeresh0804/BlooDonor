import 'dart:convert';

import 'package:bloodonor/core/errors/app_exception.dart';
import 'package:bloodonor/features/hospital/data/hospital_service.dart';
import 'package:bloodonor/features/hospital/data/referral_status.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  HospitalService serviceWith(
    Map<String, dynamic> Function(http.Request) respond,
  ) {
    final client = SupabaseClient(
      'https://synthetic.invalid',
      'synthetic-key',
      httpClient: MockClient(
        (request) async => http.Response(
          jsonEncode(respond(request)),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        ),
      ),
    );
    addTearDown(client.dispose);
    return HospitalService(client: client);
  }

  test(
    'referral update scopes by request and lead and checks stored fields',
    () async {
      final service = serviceWith((request) {
        expect(request.method, 'PATCH');
        expect(request.url.path, '/rest/v1/leads');
        expect(request.url.queryParameters['request_id'], 'eq.request');
        expect(request.url.queryParameters['id'], 'eq.lead');
        expect(jsonDecode(request.body), {
          'status': 'contacted',
          'hospital_notes': 'Follow-up arranged',
        });
        return {
          'id': 'lead',
          'request_id': 'request',
          'status': 'contacted',
          'hospital_notes': 'Follow-up arranged',
        };
      });
      final saved = await service.updateLead(
        requestId: 'request',
        leadId: 'lead',
        status: ReferralStatus.contacted,
        notes: 'Follow-up arranged',
      );
      expect(saved['status'], 'contacted');
    },
  );

  test('a rating with a mismatched acknowledgement fails', () async {
    http.Request? sent;
    final service = serviceWith((request) {
      sent = request;
      return {
        'id': 'rating',
        'request_id': 'request',
        'hospital_id': 'hospital',
        'donor_id': 'another-donor',
      };
    });
    await expectLater(
      service.submitRating(
        requestId: 'request',
        hospitalId: 'hospital',
        donorId: 'donor',
        stars: 4,
        punctual: true,
        professional: false,
        helpful: true,
        comment: null,
      ),
      throwsA(isA<ServerException>()),
    );
    expect(sent?.method, 'POST');
    expect(sent?.url.path, '/rest/v1/donor_ratings');
    expect(jsonDecode(sent!.body)['rating_score'], 4);
  });
}
