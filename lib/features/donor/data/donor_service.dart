import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/utils/city_name.dart';
import '../../../shared/models/enums.dart';
import '../../../shared/models/donor_profile.dart';

class DonorService {
  late final SupabaseClient _client = Supabase.instance.client;

  /// Latest active requests already matched to this donor. RLS authorizes both
  /// response ownership and request visibility; this does not perform matching.
  Future<List<Map<String, dynamic>>> getMatchedRequests(String donorId) async {
    final rows = await _client
        .from('donor_responses')
        .select(
          'status,blood_requests!inner(id,hospital_id,blood_group,rh_factor,units,units_fulfilled,urgency,status,city,lat,lng,created_at,hospitals(hospital_name))',
        )
        .eq('donor_id', donorId)
        .inFilter('status', [
          'notified',
          'accepted',
          'on_the_way',
          'delayed',
          'arrived',
          'confirmed',
          'cooldown_override',
        ])
        .inFilter('blood_requests.status', ['active', 'escalating'])
        .order('created_at', ascending: false)
        .limit(20);
    return rows
        .map(
          (row) => <String, dynamic>{
            ...Map<String, dynamic>.from(row['blood_requests'] as Map),
            'response_status': row['status'],
          },
        )
        .toList();
  }

  /// Create or update donor profile
  Future<void> saveDonorProfile({
    required String userId,
    required BloodGroup bloodGroup,
    required RhFactor rhFactor,
    required String city,
    required double lat,
    required double lng,
    int radiusKm = 10,
    String? emergencyContactName,
    String? emergencyContactPhone,
  }) async {
    final normalizedCity = normalizeCityName(city);
    if (normalizedCity == null) {
      throw const ServerException('Enter a valid city name.');
    }
    try {
      await _client
          .from('donor_profiles')
          .upsert(
            {
              'user_id': userId,
              'blood_group': bloodGroup.name,
              'rh_factor': rhFactor.name,
              'city': normalizedCity,
              'lat': lat,
              'lng': lng,
              'matching_location_confirmed': true,
              'radius_km': radiusKm,
              // Defaults apply on insert. Preserve availability, DND and
              // server-maintained cooldown when an existing profile is edited.
              'emergency_contact_name': emergencyContactName,
              'emergency_contact_phone': emergencyContactPhone,
              // NOTE: never write 'points' here — donor_profiles.points is a
              // cached copy synced from donor_achievements by the database
              // (see 009_security_hardening.sql). Sending 0 reset it on save.
            },
            onConflict: 'user_id', // requires UNIQUE(user_id), added in 009
          )
          .select('id')
          .single();
    } catch (_) {
      throw const ServerException('Could not save your donor profile.');
    }
  }

  /// Get donor profile for current user
  Future<DonorProfile?> getDonorProfile(String userId) async {
    try {
      final response = await _client
          .from('donor_profiles')
          .select()
          .eq('user_id', userId)
          .maybeSingle();

      if (response == null) return null;
      return DonorProfile.fromJson(response);
    } catch (_) {
      throw const ServerException('Could not load your donor profile.');
    }
  }

  /// Toggle availability
  Future<void> toggleAvailability(String profileId, bool available) async {
    try {
      await _client
          .from('donor_profiles')
          .update({'availability': available})
          .eq('id', profileId)
          .select('id')
          .single();
    } catch (_) {
      throw const ServerException('Could not update your availability.');
    }
  }

  /// Toggle DND mode
  Future<void> toggleDndMode(String profileId, bool dnd) async {
    try {
      await _client
          .from('donor_profiles')
          .update({'dnd_mode': dnd})
          .eq('id', profileId)
          .select('id')
          .single();
    } catch (_) {
      throw const ServerException('Could not update Do Not Disturb.');
    }
  }

  /// Update location
  Future<void> updateLocation(String profileId, double lat, double lng) async {
    try {
      await _client
          .from('donor_profiles')
          .update({'lat': lat, 'lng': lng, 'matching_location_confirmed': true})
          .eq('id', profileId)
          .select('id')
          .single();
    } catch (_) {
      throw const ServerException('Could not update your location.');
    }
  }

  /// Update radius preference
  Future<void> updateRadius(String profileId, int radiusKm) async {
    try {
      await _client
          .from('donor_profiles')
          .update({'radius_km': radiusKm})
          .eq('id', profileId)
          .select('id')
          .single();
    } catch (_) {
      throw const ServerException('Could not update your search radius.');
    }
  }
}
