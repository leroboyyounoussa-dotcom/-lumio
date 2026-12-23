import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Etat du compte connecte : administrateur ? suspendu ?
/// (l'application ne fait que l'afficher : le serveur controle toujours les droits)
class SessionInfo {
  static final ValueNotifier<bool> isAdmin = ValueNotifier<bool>(false);
  static final ValueNotifier<bool> banned = ValueNotifier<bool>(false);

  static Future<void> load() async {
    try {
      final c = Supabase.instance.client;
      final uid = c.auth.currentUser?.id;
      if (uid == null) return;
      final row = await c
          .from('profiles')
          .select('is_admin, is_banned')
          .eq('id', uid)
          .single();
      isAdmin.value = row['is_admin'] == true;
      banned.value = row['is_banned'] == true;
    } catch (_) {}
  }

  static void reset() {
    isAdmin.value = false;
    banned.value = false;
  }
}
