import 'dart:convert';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'errors.dart';

/// Envoi et suppression des videos sur Cloudflare R2 (via le Worker Lumio).
/// Le fichier est envoye en flux : il n'est jamais charge entierement en memoire.
class MediaStorage {
  static bool get enabled => AppConfig.mediaBaseUrl.isNotEmpty;

  /// Vrai si cette adresse de video est hebergee sur Cloudflare.
  static bool owns(String url) =>
      enabled && url.startsWith('${AppConfig.mediaBaseUrl}/v/');

  static String _token() {
    final session = Supabase.instance.client.auth.currentSession;
    if (session == null) {
      throw const AuthFailure('Session expirée. Reconnectez-vous.');
    }
    return session.accessToken;
  }

  /// Retourne l'adresse publique de la video envoyee.
  static Future<String> uploadVideo({
    required File file,
    required String userId,
    required String ext,
    required String mime,
  }) async {
    final token = _token();
    final name = '${DateTime.now().millisecondsSinceEpoch}.$ext';
    final uri = Uri.parse('${AppConfig.mediaBaseUrl}/v/$userId/$name');
    final size = await file.length();
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final req = await client.putUrl(uri);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      req.headers.set(HttpHeaders.contentTypeHeader, mime);
      req.contentLength = size;
      await req.addStream(file.openRead());
      final resp = await req.close().timeout(const Duration(minutes: 10));
      final body = await resp.transform(utf8.decoder).join();
      if (resp.statusCode != 200 && resp.statusCode != 201) {
        var msg = "Envoi de la vidéo refusé (code ${resp.statusCode}).";
        try {
          final j = jsonDecode(body);
          if (j is Map && j['error'] is String) msg = j['error'] as String;
        } catch (_) {}
        throw AuthFailure(msg);
      }
      return uri.toString();
    } finally {
      client.close(force: true);
    }
  }

  /// Supprime une video hebergee sur Cloudflare (sans bloquer si ca echoue).
  static Future<void> delete(String url) async {
    if (!owns(url)) return;
    final client = HttpClient();
    try {
      final req = await client.deleteUrl(Uri.parse(url));
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer ${_token()}');
      final resp = await req.close().timeout(const Duration(seconds: 30));
      await resp.drain<void>();
    } catch (_) {
    } finally {
      client.close(force: true);
    }
  }
}
