import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/utils/city_name.dart';
import '../../../shared/models/enums.dart';
import '../../../shared/models/blood_request.dart';
import '../../../shared/models/hospital_profile.dart';
import '../../../shared/models/parse_utils.dart';
import 'hospital_insights.dart';
import 'referral_status.dart';

class HospitalService {
  HospitalService({SupabaseClient? client}) : _providedClient = client;
  final SupabaseClient? _providedClient;
  late final SupabaseClient _client =
      _providedClient ?? Supabase.instance.client;

  static const _leadColumns =
      'id,request_id,referred_name,referred_phone,status,hospital_notes';

  Future<HospitalInsights> getInsights(String hospitalId, int days) async {
    final data = await _client.rpc(
      'get_hospital_insights',
      params: {'p_hospital_id': hospitalId, 'p_days': days},
    );
    return HospitalInsights.fromJson(Map<String, dynamic>.from(data as Map));
  }

  /// Get all leads for a request
  Future<List<Map<String, dynamic>>> getLeads(String requestId) async {
    try {
      final response = await _client
          .from('leads')
          .select(_leadColumns)
          .eq('request_id', requestId)
          .order('created_at', ascending: false);
      return List<Map<String, dynamic>>.from(response);
    } catch (_) {
      throw const ServerException('Could not load referrals.');
    }
  }

  /// Write only the workflow fields allowed by the hospital lead policy.
  Future<Map<String, dynamic>> updateLead({
    required String requestId,
    required String leadId,
    required ReferralStatus status,
    required String? notes,
  }) async {
    if (notes != null && notes.runes.length > 2000) {
      throw const ServerException(
        'Coordination notes are limited to 2000 characters.',
      );
    }
    try {
      final row = await _client
          .from('leads')
          .update({'status': status.value, 'hospital_notes': notes})
          .eq('request_id', requestId)
          .eq('id', leadId)
          .select(_leadColumns)
          .maybeSingle();
      if (row != null &&
          row['id'] == leadId &&
          row['request_id'] == requestId &&
          row['status'] == status.value &&
          row['hospital_notes'] == notes) {
        return row;
      }
    } catch (_) {
      // RLS denial and transport errors both leave persistence unconfirmed.
    }
    throw const ServerException('Could not confirm the referral update.');
  }

  /// Confirm a donation is complete via RPC
  Future<void> confirmDonation({
    required String requestId,
    required String donorId,
    required DonationType donationType,
    required int units,
  }) async {
    try {
      await _client.rpc(
        'confirm_donation_complete',
        params: {
          'p_request_id': requestId,
          'p_donor_id': donorId,
          'p_donation_type': donationType.name,
          'p_units_donated': units,
        },
      );
    } catch (_) {
      throw const ServerException('Could not confirm the donation.');
    }
  }

  Future<void> submitRating({
    required String requestId,
    required String hospitalId,
    required String donorId,
    required int stars,
    required bool punctual,
    required bool professional,
    required bool helpful,
    required String? comment,
  }) async {
    if (stars < 1 || stars > 5) {
      throw const ServerException(
        'Choose a rating between one and five stars.',
      );
    }
    if (comment != null && comment.runes.length > 1000) {
      throw const ServerException('Keep feedback under 1000 characters.');
    }
    try {
      final row = await _client
          .from('donor_ratings')
          .insert({
            'donor_id': donorId,
            'request_id': requestId,
            'hospital_id': hospitalId,
            'stars': stars,
            'rating_score': stars,
            'punctual': punctual,
            'professional': professional,
            'helpful': helpful,
            'tags': [
              if (punctual) 'punctual',
              if (professional) 'professional',
              if (helpful) 'helpful',
            ],
            'comment': comment,
          })
          .select('id,request_id,hospital_id,donor_id')
          .single();
      if (row['id'] is String &&
          row['request_id'] == requestId &&
          row['hospital_id'] == hospitalId &&
          row['donor_id'] == donorId) {
        return;
      }
    } on PostgrestException catch (error) {
      if (error.code == '23505') {
        throw const ServerException(
          'This donation already has a rating.',
          code: 'rating_exists',
        );
      }
    } catch (_) {
      // Do not expose request identifiers or feedback in an error message.
    }
    throw const ServerException('Could not confirm the rating was saved.');
  }

  /// Create or update hospital profile
  Future<void> saveHospitalProfile({
    required String userId,
    required String hospitalName,
    required String address,
    required String city,
    required double lat,
    required double lng,
  }) async {
    final normalizedCity = normalizeCityName(city);
    if (normalizedCity == null) {
      throw const ServerException('Enter a valid city name.');
    }
    try {
      // Requires a UNIQUE(user_id) constraint (migration 009/011). `verified`
      // is intentionally omitted: new rows get the column default (false) and
      // edits no longer un-verify an already-verified hospital.
      await _client
          .from('hospitals')
          .upsert(
            {
              'user_id': userId,
              'hospital_name': hospitalName,
              'address': address,
              'city': normalizedCity,
              'lat': lat,
              'lng': lng,
              'matching_location_confirmed': true,
            },
            onConflict: 'user_id',
            defaultToNull: false,
          )
          .select('id')
          .single();
    } catch (_) {
      throw const ServerException('Could not save the hospital profile.');
    }
  }

  /// Get hospital profile for current user
  Future<HospitalProfile?> getHospitalProfile(String userId) async {
    try {
      final response = await _client
          .from('hospitals')
          .select()
          .eq('user_id', userId)
          .maybeSingle();

      if (response == null) return null;
      return HospitalProfile.fromJson(response);
    } catch (_) {
      throw const ServerException('Could not load the hospital profile.');
    }
  }

  /// Create a blood request
  Future<BloodRequest> createBloodRequest({
    required String hospitalId,
    required String city,
    required BloodGroup bloodGroup,
    required RhFactor rhFactor,
    required int units,
    required Urgency urgency,
    String? patientStory,
    String? description,
    double? lat,
    double? lng,
  }) async {
    final normalizedCity = normalizeCityName(city);
    if (normalizedCity == null) {
      throw const ServerException('Enter a valid city name.');
    }
    try {
      final response = await _client
          .from('blood_requests')
          .insert({
            'hospital_id': hospitalId,
            'blood_group': bloodGroup.name,
            'rh_factor': rhFactor.name,
            'units': units,
            'urgency': urgency.name,
            'status': 'active',
            'city': normalizedCity,
            'lat': lat,
            'lng': lng,
            'patient_story': patientStory,
            'description': description,
            'current_radius_km': 10,
            'donors_notified': 0,
            'created_at': DateTime.now().toIso8601String(),
          })
          .select()
          .single();

      return BloodRequest.fromJson(response);
    } catch (_) {
      throw const ServerException(
        'Could not confirm the blood request was created.',
      );
    }
  }

  /// Get all requests for a hospital
  Future<List<BloodRequest>> getHospitalRequests(String hospitalId) async {
    try {
      final response = await _client
          .from('blood_requests')
          .select()
          .eq('hospital_id', hospitalId)
          .order('created_at', ascending: false);

      return parseRows(
        response as List,
        BloodRequest.fromJson,
        label: 'blood request',
      );
    } catch (_) {
      throw const ServerException('Could not load the blood requests.');
    }
  }

  /// Cancel a blood request
  Future<void> cancelRequest(String requestId, String reason) async {
    try {
      final row = await _client
          .from('blood_requests')
          .update({
            'status': 'cancelled',
            'cancel_reason': reason,
            'cancelled_at': DateTime.now().toIso8601String(),
          })
          .eq('id', requestId)
          .inFilter('status', ['active', 'escalating'])
          .select('id,status')
          .maybeSingle();
      // RLS and concurrent closure can both produce a successful HTTP response
      // with no updated row. Only acknowledge server-confirmed cancellation.
      if (row == null ||
          row['id'] != requestId ||
          row['status'] != 'cancelled') {
        throw const ServerException(
          'Cancellation was not confirmed. Refresh the request and try again.',
        );
      }
    } on ServerException {
      rethrow;
    } catch (_) {
      throw const ServerException(
        'Could not confirm the request cancellation.',
      );
    }
  }
}
