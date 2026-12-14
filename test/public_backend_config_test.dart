import 'dart:convert';

import 'package:bloodonor/config/env/env_config.dart';
import 'package:flutter_test/flutter_test.dart';

// Synthetic payloads exercise the local configuration check. No key is sent.
String fixtureJwt(String role) =>
    'header.${base64Url.encode(utf8.encode(jsonEncode({'role': role})))}.signature';

void main() {
  const url = 'https://synthetic.invalid';
  const publicKey = 'sb_publishable_synthetic';
  final accepts = EnvConfig.acceptsPublicSupabaseConfig;

  test('accepts only public client keys', () {
    expect(accepts(url, publicKey), isTrue);
    expect(accepts(url, fixtureJwt('anon')), isTrue);
    for (final key in [
      '',
      'your_supabase_key_here',
      'sb_secret_synthetic',
      'header.bad%payload.signature',
      fixtureJwt('service_role'),
      fixtureJwt('authenticated'),
    ]) {
      expect(accepts(url, key), isFalse);
    }
  });

  test('only permits HTTPS endpoints or explicit loopback HTTP', () {
    expect(accepts('http://127.0.0.1:54321', publicKey), isTrue);
    for (final invalid in [
      '',
      'http://synthetic.invalid',
      'ftp://synthetic.invalid',
      'https://user@synthetic.invalid',
      'https://synthetic.invalid?secret=fixture',
      'https://synthetic.invalid/#fragment',
    ]) {
      expect(accepts(invalid, publicKey), isFalse);
    }
  });
}
