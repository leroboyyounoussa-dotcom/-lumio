import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'firebase_config.dart';

/// Notifications en arriere-plan (Firebase Cloud Messaging).
/// Ne fait rien tant que firebase_config.dart n'est pas rempli.
class PushService {
  static bool _listening = false;

  static Future<void> init() async {
    if (!FirebaseConfig.isConfigured) return;
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(options: FirebaseConfig.options);
      }
      final fm = FirebaseMessaging.instance;
      await fm.requestPermission();
      final token = await fm.getToken();
      if (token != null) await _register(token);
      if (!_listening) {
        _listening = true;
        fm.onTokenRefresh.listen(_register);
      }
    } catch (_) {}
  }

  static Future<void> _register(String token) async {
    try {
      await Supabase.instance.client.rpc('register_device_token',
          params: {'p_token': token, 'p_platform': 'android'});
    } catch (_) {}
  }

  /// A appeler avant la deconnexion : cet appareil ne recevra plus les
  /// notifications de ce compte.
  static Future<void> removeToken() async {
    if (!FirebaseConfig.isConfigured || Firebase.apps.isEmpty) return;
    try {
      final t = await FirebaseMessaging.instance.getToken();
      if (t != null) {
        await Supabase.instance.client
            .rpc('unregister_device_token', params: {'p_token': t});
      }
    } catch (_) {}
  }
}
