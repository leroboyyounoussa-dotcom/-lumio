import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/models.dart';
import '../profile/profile_repository.dart';

class SafetyRepository {
  final SupabaseClient _c = Supabase.instance.client;

  String get myId => _c.auth.currentUser!.id;

  /// type : video, comment, user ou message
  Future<void> report({
    required String type,
    required String targetId,
    required String reason,
  }) async {
    await _c.from('reports').insert({
      'reporter_id': myId,
      'target_type': type,
      'target_id': targetId,
      'reason': reason,
    });
  }

  Future<void> block(String userId) async {
    await _c.rpc('block_user', params: {'p_target': userId});
  }

  Future<void> unblock(String userId) async {
    await _c.rpc('unblock_user', params: {'p_target': userId});
  }

  Future<bool> isBlocked(String userId) async {
    final row = await _c
        .from('blocks')
        .select('blocked_id')
        .eq('blocker_id', myId)
        .eq('blocked_id', userId)
        .maybeSingle();
    return row != null;
  }

  Future<List<Profile>> blockedUsers() async {
    final rows =
        await _c.from('blocks').select('blocked_id').eq('blocker_id', myId);
    final ids = rows.map<String>((r) => r['blocked_id'] as String).toList();
    return ProfileRepository().profilesByIds(ids);
  }
}
