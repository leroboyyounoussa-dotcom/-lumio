import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/errors.dart';
import '../../core/push_service.dart';
import '../../core/session_info.dart';

class AuthRepository {
  final SupabaseClient _c = Supabase.instance.client;

  /// Cree le compte. Le nom et le telephone sont transmis au serveur,
  /// qui cree le profil et refuse les doublons et les adresses non Gmail.
  Future<void> signUp({
    required String fullName,
    required String email,
    required String phone,
    required String password,
  }) async {
    final res = await _c.auth.signUp(
      email: email.trim().toLowerCase(),
      password: password,
      data: {'full_name': fullName.trim(), 'phone': phone},
    );
    final identities = res.user?.identities;
    if (res.user != null && identities != null && identities.isEmpty) {
      throw const AuthFailure('Cette adresse e-mail est déjà utilisée.');
    }
  }

  Future<void> verifySignup(String email, String code) async {
    await _c.auth.verifyOTP(
      type: OtpType.signup,
      email: email.trim().toLowerCase(),
      token: code,
    );
  }

  Future<void> resendCode(String email) async {
    await _c.auth.resend(
      type: OtpType.signup,
      email: email.trim().toLowerCase(),
    );
  }

  Future<void> signIn(String email, String password) async {
    await _c.auth.signInWithPassword(
      email: email.trim().toLowerCase(),
      password: password,
    );
  }

  Future<void> sendRecoveryCode(String email) async {
    await _c.auth.resetPasswordForEmail(email.trim().toLowerCase());
  }

  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    await _c.auth.verifyOTP(
      type: OtpType.recovery,
      email: email.trim().toLowerCase(),
      token: code,
    );
    await _c.auth.updateUser(UserAttributes(password: newPassword));
  }

  Future<void> signOut() async {
    await PushService.removeToken();
    await _c.auth.signOut();
    SessionInfo.reset();
  }
}
