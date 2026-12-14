import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/errors/app_exception.dart';
import '../../../shared/models/blood_request.dart';

/// Donor matching and fan-out notification are done server-side by the
/// `handle_new_blood_request` database trigger. The client only needs to load
/// a request when a push notification is tapped.
class MatchingService {
  late final SupabaseClient _client = Supabase.instance.client;

  Future<Map<String, dynamic>?> getCommunitySos(String requestId) async {
    final rows = await _client.rpc(
      'get_community_sos',
      params: {'p_request_id': requestId},
    );
    final result = List<Map<String, dynamic>>.from(rows as List);
    return result.isEmpty ? null : result.single;
  }

  Future<String> getHospitalName(String hospitalId) async {
    final hospital = await _client
        .from('hospitals')
        .select('hospital_name')
        .eq('id', hospitalId)
        .maybeSingle();
    return hospital?['hospital_name'] as String? ?? 'Requesting hospital';
  }

  /// Get a single blood request by ID
  Future<BloodRequest?> getBloodRequestById(String requestId) async {
    try {
      final response = await _client
          .from('blood_requests')
          .select()
          .eq('id', requestId)
          .maybeSingle();

      if (response == null) return null;
      return BloodRequest.fromJson(response);
    } catch (_) {
      throw const ServerException('Could not load the blood request.');
    }
  }
}
