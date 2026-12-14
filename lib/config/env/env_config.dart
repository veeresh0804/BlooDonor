import 'dart:convert';

class EnvConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: String.fromEnvironment('SUPABASE_ANON_KEY'),
  );

  static bool get hasPublicSupabaseConfig =>
      acceptsPublicSupabaseConfig(supabaseUrl, supabaseAnonKey);

  static bool acceptsPublicSupabaseConfig(String url, String key) {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.path.isNotEmpty && uri.path != '/')) {
      return false;
    }
    // Plain HTTP is only useful for an explicitly local development gateway.
    const loopback = {'127.0.0.1', 'localhost', '::1'};
    if (uri.scheme != 'https' &&
        !(uri.scheme == 'http' && loopback.contains(uri.host))) {
      return false;
    }
    if (RegExp(r'^sb_publishable_[a-zA-Z0-9_-]+$').hasMatch(key)) {
      return true;
    }

    // Legacy public keys are JWTs with an anon claim. This is a local check to
    // reject credential mixups. Supabase still validates the key itself.
    final parts = key.split('.');
    if (parts.length != 3 || parts.any((part) => part.isEmpty)) return false;
    try {
      final claim = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      return claim is Map<String, dynamic> && claim['role'] == 'anon';
    } on FormatException {
      return false;
    }
  }
}
