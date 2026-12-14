import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/errors/app_exception.dart';

class DonorAchievementsService {
  late final SupabaseClient _client = Supabase.instance.client;

  /// Get donor achievements
  Future<Map<String, dynamic>?> getAchievements(String donorId) async {
    try {
      final response = await _client
          .from('donor_achievements')
          .select()
          .eq('donor_id', donorId)
          .maybeSingle();
      return response;
    } catch (_) {
      throw const ServerException('Could not load your achievements.');
    }
  }

  /// Get donation history for a donor
  Future<List<Map<String, dynamic>>> getDonationHistory(String donorId) async {
    try {
      final response = await _client
          .from('donor_responses')
          .select('*, blood_requests(*)')
          .eq('donor_id', donorId)
          .eq('status', 'donated')
          .order('accepted_at', ascending: false);
      return List<Map<String, dynamic>>.from(response);
    } catch (_) {
      throw const ServerException('Could not load your donation history.');
    }
  }

  /// Get donation certificates for a donor
  Future<List<Map<String, dynamic>>> getCertificates(String donorId) async {
    try {
      final response = await _client
          .from('donation_certificates')
          .select('id,blood_group,hospital_name,city,donated_at,donation_type')
          .eq('donor_id', donorId)
          .order('created_at', ascending: false);
      return List<Map<String, dynamic>>.from(response);
    } catch (_) {
      throw const ServerException('Could not load your certificates.');
    }
  }

  /// Get donor ratings
  Future<List<Map<String, dynamic>>> getRatings(String donorId) async {
    try {
      final response = await _client
          .from('donor_ratings')
          .select('id,stars,rating_score,comment,created_at')
          .eq('donor_id', donorId)
          .order('created_at', ascending: false);
      return List<Map<String, dynamic>>.from(response);
    } catch (_) {
      throw const ServerException('Could not load your ratings.');
    }
  }

  /// Get today's heroes (donors who donated today) — city-wide.
  /// Served by the SECURITY DEFINER rpc get_todays_heroes (see
  /// 009_security_hardening.sql) because base-table reads are
  /// restricted to owners + matched parties.
  Future<List<Map<String, dynamic>>> getTodaysHeroes() async {
    try {
      final response = await _client.rpc(
        'get_todays_heroes',
        params: {'p_limit': 20},
      );
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      // Silently return empty on failure
      return [];
    }
  }
}
