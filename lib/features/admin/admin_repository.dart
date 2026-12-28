import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/media_storage.dart';

/// Toutes les actions d'administration passent par des fonctions du serveur
/// qui refusent tout compte non administrateur.
class AdminRepository {
  final SupabaseClient _c = Supabase.instance.client;

  List<Map<String, dynamic>> _list(dynamic r) => (r as List)
      .map((e) => Map<String, dynamic>.from(e as Map))
      .toList();

  Future<Map<String, dynamic>> stats() async {
    final r = await _c.rpc('admin_stats');
    return Map<String, dynamic>.from(r as Map);
  }

  Future<List<Map<String, dynamic>>> users({String? search, int offset = 0}) async {
    final r = await _c.rpc('admin_list_users',
        params: {'p_search': search, 'p_limit': 30, 'p_offset': offset});
    return _list(r);
  }

  Future<Map<String, dynamic>> user(String id) async {
    final r = await _c.rpc('admin_get_user', params: {'p_user': id});
    return Map<String, dynamic>.from(r as Map);
  }

  Future<void> setBan(String userId, bool banned) async {
    await _c.rpc('admin_set_ban', params: {'p_user': userId, 'p_banned': banned});
  }

  Future<void> deleteUser(String userId) async {
    await _c.rpc('admin_delete_user', params: {'p_user': userId});
  }

  Future<List<Map<String, dynamic>>> reports() async {
    final r = await _c.rpc('admin_list_reports', params: {'p_limit': 200});
    return _list(r);
  }

  Future<void> resolveReport(String id, String status) async {
    await _c.rpc('admin_resolve_report', params: {'p_id': id, 'p_status': status});
  }

  /// type : video, comment ou message
  Future<void> deleteContent(String type, String id, {String? reportId}) async {
    await _c.rpc('admin_delete_content',
        params: {'p_type': type, 'p_id': id, 'p_report': reportId});
  }

  Future<List<Map<String, dynamic>>> actions() async {
    final r = await _c.rpc('admin_recent_actions', params: {'p_limit': 100});
    return _list(r);
  }

  /// Nettoyage des fichiers d'une video supprimee (sans bloquer si ca echoue).
  Future<void> removeVideoFiles(String? videoUrl, String? coverUrl) async {
    if (videoUrl != null) {
      if (MediaStorage.owns(videoUrl)) {
        await MediaStorage.delete(videoUrl);
      } else {
        await _removeFile('videos', videoUrl);
      }
    }
    if (coverUrl != null) await _removeFile('covers', coverUrl);
  }

  Future<void> _removeFile(String bucket, String url) async {
    try {
      final marker = '/object/public/$bucket/';
      final i = url.indexOf(marker);
      if (i < 0) return;
      final path = url.substring(i + marker.length).split('?').first;
      await _c.storage.from(bucket).remove([path]);
    } catch (_) {}
  }
}
