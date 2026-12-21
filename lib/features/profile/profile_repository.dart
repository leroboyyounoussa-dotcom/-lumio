import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/models.dart';

class ProfileRepository {
  final SupabaseClient _c = Supabase.instance.client;

  String get myId => _c.auth.currentUser!.id;

  List<Profile> _toProfiles(List<Map<String, dynamic>> rows) =>
      rows.map<Profile>((m) => Profile.fromMap(m)).toList();

  Future<Profile> getProfile(String id) async {
    final m = await _c.from('profiles').select().eq('id', id).single();
    return Profile.fromMap(m);
  }

  Future<void> updateProfile({
    required String fullName,
    required String username,
    required String bio,
    String? avatarUrl,
  }) async {
    final data = <String, dynamic>{
      'full_name': fullName.trim(),
      'username': username.trim().toLowerCase(),
      'bio': bio.trim(),
    };
    if (avatarUrl != null) data['avatar_url'] = avatarUrl;
    await _c.from('profiles').update(data).eq('id', myId);
  }

  Future<String> uploadAvatar(Uint8List bytes) async {
    final path = '$myId/avatar.jpg';
    await _c.storage.from('avatars').uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: true),
        );
    final url = _c.storage.from('avatars').getPublicUrl(path);
    return '$url?v=${DateTime.now().millisecondsSinceEpoch}';
  }

  Future<List<Profile>> search(String query) async {
    final q = query.replaceAll(RegExp(r'[,()%*\\]'), ' ').trim();
    if (q.isEmpty) return [];
    final rows = await _c
        .from('profiles')
        .select()
        .or('full_name.ilike.%$q%,username.ilike.%$q%')
        .neq('id', myId)
        .limit(30);
    return _toProfiles(rows);
  }

  Future<Set<String>> followingIds() async {
    final rows =
        await _c.from('follows').select('following_id').eq('follower_id', myId);
    return rows.map<String>((m) => m['following_id'] as String).toSet();
  }

  Future<List<Profile>> profilesByIds(List<String> ids) async {
    if (ids.isEmpty) return [];
    final rows =
        await _c.from('profiles').select().inFilter('id', ids).order('full_name');
    return _toProfiles(rows);
  }

  Future<List<Profile>> suggestions() async {
    final rows = await _c
        .from('profiles')
        .select()
        .neq('id', myId)
        .order('created_at', ascending: false)
        .limit(30);
    return _toProfiles(rows);
  }

  Future<bool> isFollowing(String id) async {
    final row = await _c
        .from('follows')
        .select('follower_id')
        .eq('follower_id', myId)
        .eq('following_id', id)
        .maybeSingle();
    return row != null;
  }

  Future<void> follow(String id) async {
    await _c.from('follows').insert({'follower_id': myId, 'following_id': id});
  }

  Future<void> unfollow(String id) async {
    await _c
        .from('follows')
        .delete()
        .eq('follower_id', myId)
        .eq('following_id', id);
  }
}
