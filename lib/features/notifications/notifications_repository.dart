import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/models.dart';
import '../profile/profile_repository.dart';

class NotificationsRepository {
  final SupabaseClient _c = Supabase.instance.client;

  String get myId => _c.auth.currentUser!.id;

  Future<int> unreadCount() async {
    final r = await _c.rpc('unread_notification_count');
    return (r as num).toInt();
  }

  Future<void> markAllRead() async {
    await _c.rpc('mark_notifications_read');
  }

  /// Les 100 dernieres notifications + le profil de chaque auteur.
  Future<({List<Map<String, dynamic>> items, Map<String, Profile> actors})>
      load() async {
    final rows = await _c
        .from('notifications')
        .select('id, type, actor_id, video_id, comment_id, is_read, created_at')
        .order('created_at', ascending: false)
        .limit(100);
    final ids = rows
        .map((r) => r['actor_id'])
        .whereType<String>()
        .toSet()
        .toList();
    final profiles = await ProfileRepository().profilesByIds(ids);
    return (items: rows, actors: {for (final p in profiles) p.id: p});
  }

  Future<VideoItem?> videoById(String id) async {
    final row =
        await _c.from('video_feed').select().eq('id', id).maybeSingle();
    return row == null ? null : VideoItem.fromMap(row);
  }
}
