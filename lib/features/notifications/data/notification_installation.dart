import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef InstallationSettings = ({bool registered, bool communitySos});

/// The random key belongs to this installation. Only its hash is stored
/// server-side, and account operations derive identity from Supabase Auth.
class NotificationInstallation {
  static const _storageKey = 'bloodonor.notification_installation_key';

  late final _preferences = SharedPreferencesAsync();
  SupabaseClient get _client => Supabase.instance.client;

  Future<String> _createKey() async {
    final current = await _preferences.getString(_storageKey);
    if (current != null) return current;
    final random = Random.secure();
    final key = List<String>.generate(
      32,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    await _preferences.setString(_storageKey, key);
    return key;
  }

  Future<void> register(String token) async {
    final client = _client;
    final owner = client.auth.currentUser?.id;
    if (owner == null) return;
    final key = await _createKey();
    if (client.auth.currentUser?.id != owner) return;
    await client.rpc(
      'register_notification_installation',
      params: {'p_key': key, 'p_token': token},
    );
  }

  Future<void> revoke() async {
    final client = _client;
    final owner = client.auth.currentUser?.id;
    if (owner == null) return;
    final key = await _preferences.getString(_storageKey);
    if (client.auth.currentUser?.id != owner) return;
    if (key != null) {
      try {
        await client.rpc(
          'revoke_notification_installation',
          params: {'p_key': key},
        );
        return;
      } on PostgrestException catch (error) {
        // Only use the old RPC before the installation migration is installed.
        // A failure to revoke an existing registration must block sign-out.
        if (error.code != 'PGRST202') rethrow;
      }
    } else {
      try {
        await client.rpc('revoke_current_notification_installations');
        return;
      } on PostgrestException catch (error) {
        // The private registry may not be installed yet. Keep the legacy
        // cleanup path for the older server contract only.
        if (error.code != 'PGRST202') rethrow;
      }
    }
    if (client.auth.currentUser?.id == owner) {
      await client.rpc('revoke_device_token');
    }
  }

  Future<InstallationSettings> settings() async {
    final key = await _preferences.getString(_storageKey);
    if (key == null) return (registered: false, communitySos: false);
    final row = await _client.rpc<Map<String, dynamic>>(
      'notification_installation_settings',
      params: {'p_key': key},
    );
    return (
      registered: row['registered'] == true,
      communitySos: row['community_sos'] == true,
    );
  }

  Future<void> setCommunitySos(bool enabled) async {
    final client = _client;
    final owner = client.auth.currentUser?.id;
    final key = await _preferences.getString(_storageKey);
    if (owner == null || client.auth.currentUser?.id != owner || key == null) {
      throw StateError('Device registration required');
    }
    final saved = await client.rpc<bool>(
      'set_installation_community_sos',
      params: {'p_key': key, 'p_enabled': enabled},
    );
    if (saved != enabled) throw StateError('Preference save was not confirmed');
  }
}

final notificationInstallation = NotificationInstallation();
