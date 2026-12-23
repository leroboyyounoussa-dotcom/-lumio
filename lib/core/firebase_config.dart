import 'package:firebase_core/firebase_core.dart';

/// Configuration Firebase (notifications en arriere-plan).
///
/// Laissez les valeurs vides : l'application marche normalement, sans
/// notifications quand elle est fermee. Pour les activer, remplissez les
/// 4 valeurs ci-dessous (voir README.md, section "Notifications").
/// Ces valeurs ne sont pas secretes (elles sont dans l'application).
class FirebaseConfig {
  static const apiKey = ''; // "current_key" de google-services.json
  static const appId = ''; // "mobilesdk_app_id", ex : 1:123456789:android:abcdef
  static const messagingSenderId = ''; // "project_number"
  static const projectId = ''; // "project_id"

  static bool get isConfigured =>
      apiKey.isNotEmpty &&
      appId.isNotEmpty &&
      messagingSenderId.isNotEmpty &&
      projectId.isNotEmpty;

  static FirebaseOptions get options => const FirebaseOptions(
        apiKey: apiKey,
        appId: appId,
        messagingSenderId: messagingSenderId,
        projectId: projectId,
      );
}
