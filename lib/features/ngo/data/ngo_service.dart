import 'package:supabase_flutter/supabase_flutter.dart';

class NgoService {
  NgoService({SupabaseClient? client}) : _injectedClient = client;

  final SupabaseClient? _injectedClient;
  SupabaseClient get _client => _injectedClient ?? Supabase.instance.client;

  Future<NgoWorkspace?> loadWorkspace() async {
    final client = _client;
    final accountId = _requireAccount(client);

    final organization = await client
        .from('ngos')
        .select('id,ngo_name,city,verified')
        .eq('user_id', accountId)
        .maybeSingle();
    _checkSession(client, accountId);
    if (organization == null) return null;

    final ngoId = organization['id'] as String;
    final camps = await client
        .from('camps')
        .select('id,title,description,date,city,venue_address,cancelled_at')
        .eq('ngo_id', ngoId)
        .order('date', ascending: false)
        .order('id')
        .limit(50);
    _checkSession(client, accountId);
    final members =
        await _rpc(client, 'list_ngo_workspace_members', {'p_ngo_id': ngoId})
            as List<dynamic>;
    _checkSession(client, accountId);
    return NgoWorkspace(
      id: ngoId,
      name: organization['ngo_name'] as String,
      city: organization['city'] as String?,
      verified: organization['verified'] == true,
      camps: camps.map(NgoCamp.fromJson).toList(),
      members: [
        for (final row in members)
          NgoMember(
            donorId: row['donor_id'] as String,
            name: row['donor_name'] as String?,
            joinedAt: _optionalDate(row['joined_at']),
            hasConsent: row['has_consent'] == true,
          ),
      ],
    );
  }
}

/// Owner and donor actions share the same account checks. Postgres enforces
/// the role, ownership, invitation and publication rules for each operation.
class NgoActions {
  NgoActions({SupabaseClient? client}) : _injectedClient = client;

  final SupabaseClient? _injectedClient;
  SupabaseClient get _client => _injectedClient ?? Supabase.instance.client;

  Future<void> enroll({
    required String name,
    required String registration,
    required String city,
  }) async {
    final result = await _rpc(_client, 'enroll_ngo_workspace', {
      'p_name': name,
      'p_registration': registration,
      'p_city': city,
    });
    _requireId(result);
  }

  Future<void> publishCamp({
    required String ngoId,
    required String title,
    required String? description,
    required DateTime date,
    required String city,
    required String venue,
  }) async {
    final result = await _rpc(_client, 'publish_ngo_camp', {
      'p_ngo_id': ngoId,
      'p_title': title,
      'p_description': description,
      'p_date': date.toIso8601String().split('T').first,
      'p_city': city,
      'p_venue': venue,
    });
    _requireId(result);
  }

  Future<void> cancelCamp(String ngoId, String campId) async {
    final result = await _rpc(_client, 'cancel_ngo_camp', {
      'p_ngo_id': ngoId,
      'p_camp_id': campId,
    });
    _requireSuccess(result);
  }

  Future<String> createInvitation(String ngoId) async {
    final result = await _rpc(_client, 'create_ngo_membership_invite', {
      'p_ngo_id': ngoId,
    });
    return _requireId(result);
  }

  Future<NgoInvitation?> getInvitation(String code) async {
    final rows =
        await _rpc(_client, 'inspect_ngo_membership_invite', {'p_code': code})
            as List<dynamic>;
    if (rows.isEmpty) return null;
    final row = rows.single;
    return NgoInvitation(
      ngoId: row['ngo_id'] as String,
      name: row['organization_name'] as String,
    );
  }

  Future<void> acceptInvitation(String ngoId, String code) async {
    final result = await _rpc(_client, 'accept_ngo_membership_invite', {
      'p_ngo_id': ngoId,
      'p_code': code,
    });
    if (result != ngoId) throw StateError('Membership was not confirmed');
  }

  Future<void> removeMember(String ngoId, String donorId) async {
    final result = await _rpc(_client, 'remove_ngo_workspace_member', {
      'p_ngo_id': ngoId,
      'p_donor_id': donorId,
    });
    _requireSuccess(result);
  }

  Future<void> leaveOrganization(String ngoId) async {
    final result = await _rpc(_client, 'leave_ngo_membership', {
      'p_ngo_id': ngoId,
    });
    _requireSuccess(result);
  }

  Future<DonorCommunity> loadCommunity() async {
    final client = _client;
    final results = await Future.wait([
      _rpc(client, 'list_my_ngo_memberships'),
      _rpc(client, 'list_published_ngo_camps'),
    ]);
    final memberships = results[0] as List<dynamic>;
    final camps = results[1] as List<dynamic>;
    return DonorCommunity(
      memberships: [
        for (final row in memberships)
          NgoMembership(
            ngoId: row['ngo_id'] as String,
            name: row['organization_name'] as String,
            joinedAt: _optionalDate(row['joined_at']),
            hasConsent: row['has_consent'] == true,
          ),
      ],
      camps: [
        for (final row in camps)
          NgoCamp.fromJson(Map<String, dynamic>.from(row as Map)),
      ],
    );
  }
}

String _requireAccount(SupabaseClient client) =>
    client.auth.currentUser?.id ?? (throw StateError('An account is required'));

void _checkSession(SupabaseClient client, String accountId) {
  if (client.auth.currentUser?.id != accountId) {
    throw StateError('Account changed during the NGO operation');
  }
}

Future<Object?> _rpc(
  SupabaseClient client,
  String name, [
  Map<String, dynamic>? params,
]) async {
  final accountId = _requireAccount(client);
  final result = await client.rpc(name, params: params);
  _checkSession(client, accountId);
  return result;
}

String _requireId(Object? result) {
  if (result is String && result.isNotEmpty) return result;
  throw StateError('The save was not confirmed');
}

void _requireSuccess(Object? result) {
  if (result != true) throw StateError('The change was not confirmed');
}

DateTime? _optionalDate(Object? value) =>
    value is String ? DateTime.tryParse(value) : null;

class NgoWorkspace {
  const NgoWorkspace({
    this.id,
    required this.name,
    required this.city,
    required this.verified,
    required this.camps,
    this.members = const [],
  });

  final String? id;
  final String name;
  final String? city;
  final bool verified;
  final List<NgoCamp> camps;
  final List<NgoMember> members;
}

class NgoCamp {
  const NgoCamp({
    this.id,
    required this.title,
    required this.description,
    required this.date,
    required this.city,
    this.venue,
    this.cancelledAt,
    this.organizationName,
  });

  factory NgoCamp.fromJson(Map<String, dynamic> row) => NgoCamp(
    id: (row['id'] ?? row['camp_id']) as String?,
    title: row['title'] as String,
    description: row['description'] as String?,
    date: DateTime.parse(row['date'] as String),
    city: row['city'] as String?,
    venue: row['venue_address'] as String?,
    cancelledAt: _optionalDate(row['cancelled_at']),
    organizationName: row['organization_name'] as String?,
  );

  final String? id;
  final String title;
  final String? description;
  final DateTime date;
  final String? city;
  final String? venue;
  final DateTime? cancelledAt;
  final String? organizationName;
}

class NgoInvitation {
  const NgoInvitation({required this.ngoId, required this.name});

  final String ngoId;
  final String name;
}

class NgoMember {
  const NgoMember({
    required this.donorId,
    required this.name,
    required this.joinedAt,
    required this.hasConsent,
  });

  final String donorId;
  final String? name;
  final DateTime? joinedAt;
  final bool hasConsent;
}

class NgoMembership {
  const NgoMembership({
    required this.ngoId,
    required this.name,
    required this.joinedAt,
    required this.hasConsent,
  });

  final String ngoId;
  final String name;
  final DateTime? joinedAt;
  final bool hasConsent;
}

class DonorCommunity {
  const DonorCommunity({required this.memberships, required this.camps});

  final List<NgoMembership> memberships;
  final List<NgoCamp> camps;
}
