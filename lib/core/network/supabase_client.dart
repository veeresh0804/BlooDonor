import 'package:supabase_flutter/supabase_flutter.dart';
import '../../config/env/env_config.dart';

class SupabaseConfig {
  static Future<void> initialize() async {
    if (!EnvConfig.hasPublicSupabaseConfig) {
      throw StateError('A public Supabase configuration is required.');
    }
    await Supabase.initialize(
      url: EnvConfig.supabaseUrl,
      anonKey: EnvConfig.supabaseAnonKey,
    );
  }

  static SupabaseClient get client => Supabase.instance.client;
}
