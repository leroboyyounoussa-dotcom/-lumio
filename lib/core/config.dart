/// Configuration publique du backend Supabase.
/// La cle "publishable" est faite pour etre dans l'application :
/// la securite repose sur les regles RLS cote serveur.
class AppConfig {
  static const supabaseUrl = 'https://aweivvscxjudpfnhkhbr.supabase.co';
  static const supabaseKey = 'sb_publishable_OrXspKLLcy0lAmCMX_jEUQ_vhAEDnqX';
  static const appName = 'Lumio';

  /// Stockage des videos publiees sur Cloudflare R2 (via un Worker).
  /// VIDE = les videos restent sur Supabase (reglage actuel).
  /// Pour activer Cloudflare plus tard : voir cloudflare/README.md.
  static const mediaBaseUrl = '';
}
