import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/errors/app_exception.dart' as app;
import '../../../shared/models/enums.dart';
import '../../../shared/models/parse_utils.dart';
import '../../notifications/data/device_token_lifecycle.dart';

class AuthService {
  AuthService({SupabaseClient? client}) : _clientOverride = client;

  final SupabaseClient? _clientOverride;
  late final SupabaseClient _client =
      _clientOverride ?? Supabase.instance.client;

  User? get currentUser => _client.auth.currentUser;
  bool get isAuthenticated => currentUser != null;

  Stream<AuthState> get authStateChanges => _client.auth.onAuthStateChange;

  /// Register with phone + OTP
  Future<void> registerWithPhone(String phone) async {
    try {
      await _client.auth.signInWithOtp(phone: phone);
    } catch (_) {
      throw const app.AuthException('Could not send a code. Please try again.');
    }
  }

  /// Verify OTP
  Future<AuthResponse> verifyOtp(String phone, String token) async {
    try {
      final response = await _client.auth.verifyOTP(
        phone: phone,
        token: token,
        type: OtpType.sms,
      );
      return response;
    } catch (_) {
      throw const app.AuthException(
        'Could not verify the code. Check the code or request a new one.',
      );
    }
  }

  /// Create user profile in the users table
  Future<void> createUserProfile({
    required String name,
    required String phone,
    required UserRole role,
    String? email,
  }) async {
    try {
      final userId = currentUser?.id;
      final verifiedPhone = currentPhone;
      if (userId == null || verifiedPhone == null || verifiedPhone != phone) {
        throw const app.AuthException(
          'Verify the phone number before creating a profile.',
        );
      }

      // Registration may be repeated for an existing account. Its role and
      // original profile must not be overwritten by the registration form.
      await _client
          .from('users')
          .upsert(
            {
              'id': userId,
              'name': name,
              'phone': verifiedPhone,
              'email': email,
              'role': role.name,
            },
            onConflict: 'id',
            ignoreDuplicates: true,
          );
      if (currentUser?.id != userId) {
        throw const app.AuthException(
          'Your session changed. Please sign in again.',
        );
      }
      final saved = await _client
          .from('users')
          .select('id')
          .eq('id', userId)
          .maybeSingle();
      if (currentUser?.id != userId || saved?['id'] != userId) {
        throw const app.ServerException(
          'Could not confirm the account profile.',
        );
      }
    } on app.AppException {
      rethrow;
    } catch (_) {
      throw const app.ServerException(
        'Could not save your profile. Please try again.',
      );
    }
  }

  /// Phone of the signed-in user in +E.164 form (Supabase stores it without '+').
  String? get currentPhone {
    final raw = currentUser?.phone;
    if (raw == null || raw.isEmpty) return null;
    return raw.startsWith('+') ? raw : '+$raw';
  }

  /// Get user role from the users table.
  ///
  /// Returns null ONLY when the user has no profile row yet. Network/DB errors
  /// and unrecognised role values throw, so callers can offer a retry instead
  /// of treating a transient failure as "no profile" (which used to bounce
  /// signed-in users back to the login screen).
  Future<UserRole?> getUserRole() async {
    final userId = currentUser?.id;
    if (userId == null) return null;

    try {
      final response = await _client
          .from('users')
          .select('role')
          .eq('id', userId)
          .maybeSingle();

      if (response == null) return null;
      final role = tryParseEnum(UserRole.values, response['role']);
      if (role == null) {
        throw app.AuthException('Unrecognised account role');
      }
      return role;
    } on app.AuthException {
      rethrow;
    } catch (_) {
      throw const app.ServerException(
        'Could not load your account. Please try again.',
      );
    }
  }

  /// Check if user profile exists
  Future<bool> userProfileExists() async {
    try {
      final userId = currentUser?.id;
      if (userId == null) return false;

      final response = await _client
          .from('users')
          .select('id')
          .eq('id', userId)
          .maybeSingle();

      return response != null;
    } catch (e) {
      return false;
    }
  }

  /// Sign out
  Future<void> signOut() async {
    // Detach the device before invalidating the session. If this fails, keep
    // the session so the user can retry rather than silently retain delivery.
    await deviceTokenLifecycle.signOut(() => _client.auth.signOut());
  }
}
