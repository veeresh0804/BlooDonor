import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/utils/phone_utils.dart';
import '../../../shared/models/enums.dart';

/// The request status and this donor's response from the same scoped read.
typedef DonorJourneyState = ({
  DonorResponseStatus status,
  RequestStatus requestStatus,
  bool isCooldownOverride,
});

class DonorJourneyService {
  late final SupabaseClient _client = Supabase.instance.client;

  Future<DonorJourneyState?> getJourney({
    required String requestId,
    required String donorId,
  }) async {
    final row = await _client
        .from('donor_responses')
        .select('status,is_cooldown_override,blood_requests!inner(status)')
        .eq('request_id', requestId)
        .eq('donor_id', donorId)
        .maybeSingle();
    if (row == null) return null;
    final request = row['blood_requests'] as Map<String, dynamic>;
    return (
      status: DonorResponseStatus.values.byName(row['status'] as String),
      requestStatus: RequestStatus.values.byName(request['status'] as String),
      isCooldownOverride: row['is_cooldown_override'] == true,
    );
  }

  /// Resolve the referrer from the signed-in account; RLS enforces ownership.
  Future<void> submitOwnLead(
    String requestId,
    String name,
    String phone,
  ) async {
    if (name.trim().length < 2 ||
        name.trim().length > 100 ||
        validateIndianPhone(phone) != null) {
      throw ServerException('Enter a valid name and phone number.');
    }
    await _client.rpc(
      'submit_community_lead',
      params: {
        'p_request_id': requestId,
        'p_name': name.trim(),
        'p_phone': normalizeIndianPhone(phone),
        'p_consent': true,
      },
    );
  }

  /// Submit a lead for an unregistered donor
  Future<void> submitLead({
    required String requestId,
    required String referredByDonorId,
    required String name,
    required String phone,
  }) async {
    if (name.trim().length < 2 ||
        name.trim().length > 100 ||
        validateIndianPhone(phone) != null) {
      throw ServerException('Enter a valid name and phone number.');
    }
    try {
      // The server derives the referrer; caller-supplied donor IDs are ignored.
      await submitOwnLead(requestId, name, phone);
    } catch (_) {
      throw const ServerException('Could not confirm the referral was saved.');
    }
  }

  /// Update the status of a donor response
  Future<void> updateResponseStatus({
    required String requestId,
    required String donorId,
    required DonorResponseStatus status,
    // Nullable = "don't touch". Passing false would overwrite a true value
    // set by an earlier transition (e.g. accepted -> on_the_way clearing
    // health_check_passed), so callers omit what they don't own.
    bool? healthCheckPassed,
    bool? isCooldownOverride,
  }) async {
    try {
      // Update the donor response record. Timestamps are stamped only on
      // entry into their state and flags only when explicitly passed —
      // never nulled by later transitions (that used to erase history).
      final update = <String, dynamic>{'status': status.name};
      if (healthCheckPassed != null) {
        update['health_check_passed'] = healthCheckPassed;
      }
      if (isCooldownOverride != null) {
        update['is_cooldown_override'] = isCooldownOverride;
      }
      if (status == DonorResponseStatus.accepted) {
        update['accepted_at'] = DateTime.now().toIso8601String();
      } else if (status == DonorResponseStatus.arrived) {
        update['arrived_at'] = DateTime.now().toIso8601String();
      }
      await _client
          .from('donor_responses')
          .update(update)
          .eq('request_id', requestId)
          .eq('donor_id', donorId)
          .select('id')
          .single();
    } catch (_) {
      throw const ServerException('Could not update your donor response.');
    }
  }

  /// Let donor step back (cancel)
  Future<void> stepBack({required String requestId, required String donorId}) =>
      updateResponseStatus(
        requestId: requestId,
        donorId: donorId,
        status: DonorResponseStatus.stepped_back,
      );
}
