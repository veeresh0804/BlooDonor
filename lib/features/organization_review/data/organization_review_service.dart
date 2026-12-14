import 'package:supabase_flutter/supabase_flutter.dart';

enum OrganizationKind {
  hospital('Hospital'),
  ngo('NGO');

  const OrganizationKind(this.label);
  final String label;
}

class OrganizationReviewStatus {
  const OrganizationReviewStatus({
    required this.status,
    required this.identityChanged,
    this.reference,
    this.decisionNote,
    this.updatedAt,
  });

  factory OrganizationReviewStatus.fromJson(Map<String, dynamic> json) {
    return OrganizationReviewStatus(
      status: json['status'] as String,
      identityChanged: json['identity_changed'] == true,
      reference: json['reference'] as String?,
      decisionNote: json['decision_note'] as String?,
      updatedAt: _date(json['updated_at']),
    );
  }

  final String status;
  final bool identityChanged;
  final String? reference, decisionNote;
  final DateTime? updatedAt;
}

class OrganizationReviewItem {
  const OrganizationReviewItem({
    required this.kind,
    required this.id,
    required this.name,
    required this.revision,
    required this.identityChanged,
    this.city,
    this.address,
    this.reference,
    this.updatedAt,
  });

  factory OrganizationReviewItem.fromJson(Map<String, dynamic> json) {
    return OrganizationReviewItem(
      kind: OrganizationKind.values.byName(json['kind'] as String),
      id: json['organization_id'] as String,
      name: json['name'] as String,
      revision: json['revision'] as int,
      identityChanged: json['identity_changed'] == true,
      city: json['city'] as String?,
      address: json['address'] as String?,
      reference: json['reference'] as String?,
      updatedAt: _date(json['updated_at']),
    );
  }

  final OrganizationKind kind;
  final String id, name;
  final int revision;
  final bool identityChanged;
  final String? city, address, reference;
  final DateTime? updatedAt;
}

class OrganizationReviewEvent {
  const OrganizationReviewEvent(this.action, this.at, this.note);

  factory OrganizationReviewEvent.fromJson(Map<String, dynamic> json) {
    return OrganizationReviewEvent(
      json['action'] as String,
      _date(json['recorded_at']),
      json['decision_note'] as String?,
    );
  }

  final String action;
  final DateTime? at;
  final String? note;
}

DateTime? _date(Object? value) =>
    value is String ? DateTime.tryParse(value)?.toLocal() : null;

class OrganizationReviewService {
  const OrganizationReviewService();

  Future<Object?> _rpc(String name, [Map<String, dynamic>? parameters]) async {
    final client = Supabase.instance.client;
    final account = client.auth.currentUser?.id;
    if (account == null) throw StateError('Sign-in required.');
    final result = await client.rpc(name, params: parameters);
    if (account != client.auth.currentUser?.id) {
      throw StateError('The signed-in account changed.');
    }
    return result;
  }

  Future<bool> canReview() async =>
      await _rpc('can_review_organizations') == true;

  Future<OrganizationReviewStatus> loadStatus(
    OrganizationKind kind,
    String organizationId,
  ) async {
    final result = await _rpc('get_my_organization_review', {
      'p_kind': kind.name,
      'p_organization_id': organizationId,
    });
    return OrganizationReviewStatus.fromJson(
      Map<String, dynamic>.from(result as Map),
    );
  }

  Future<void> submit(
    OrganizationKind kind,
    String organizationId,
    String reference,
  ) async {
    final receipt = await _rpc('submit_organization_review', {
      'p_kind': kind.name,
      'p_organization_id': organizationId,
      'p_reference': reference,
    });
    if (receipt is! int || receipt < 1)
      throw StateError('Missing review receipt.');
  }

  Future<List<OrganizationReviewItem>> queue({
    required String filter,
    required String search,
    required int limit,
    required int offset,
  }) async {
    final result = await _rpc('list_organization_reviews', {
      'p_queue': filter,
      'p_search': search,
      'p_limit': limit,
      'p_offset': offset,
    });
    return [
      for (final row in result as List)
        OrganizationReviewItem.fromJson(Map<String, dynamic>.from(row as Map)),
    ];
  }

  Future<List<OrganizationReviewEvent>> history(
    OrganizationReviewItem item,
  ) async {
    final result = await _rpc('get_organization_review_history', {
      'p_kind': item.kind.name,
      'p_organization_id': item.id,
    });
    return [
      for (final row in result as List)
        OrganizationReviewEvent.fromJson(Map<String, dynamic>.from(row as Map)),
    ];
  }

  Future<void> decide({
    required OrganizationReviewItem item,
    required String decision,
    required String note,
  }) async {
    final revision = await _rpc('decide_organization_review', {
      'p_kind': item.kind.name,
      'p_organization_id': item.id,
      'p_revision': item.revision,
      'p_decision': decision,
      'p_note': note,
    });
    if (revision != item.revision + 1)
      throw StateError('Missing decision receipt.');
  }
}
