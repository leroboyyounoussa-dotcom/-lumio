import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/models.dart';
import '../profile/profile_repository.dart';

enum FriendStatus { none, requestSent, requestReceived, friends }

class FriendInfo {
  final FriendStatus status;
  final String? friendshipId;
  const FriendInfo(this.status, this.friendshipId);
}

class FriendRequest {
  final String id;
  final Profile profile;
  final bool incoming;
  const FriendRequest({
    required this.id,
    required this.profile,
    required this.incoming,
  });
}

class FriendsRepository {
  final SupabaseClient _c = Supabase.instance.client;
  final ProfileRepository _profiles = ProfileRepository();

  String get myId => _c.auth.currentUser!.id;

  Future<FriendInfo> status(String otherId) async {
    final row = await _c
        .from('friendships')
        .select()
        .or('and(requester_id.eq.$myId,addressee_id.eq.$otherId),'
            'and(requester_id.eq.$otherId,addressee_id.eq.$myId)')
        .maybeSingle();
    if (row == null) return const FriendInfo(FriendStatus.none, null);
    final id = row['id'] as String;
    if (row['status'] == 'accepted') return FriendInfo(FriendStatus.friends, id);
    return row['requester_id'] == myId
        ? FriendInfo(FriendStatus.requestSent, id)
        : FriendInfo(FriendStatus.requestReceived, id);
  }

  /// Retourne : sent, accepted, already_sent ou already_friends.
  Future<String> sendRequest(String userId) async {
    final r = await _c.rpc('send_friend_request', params: {'p_target': userId});
    return r as String;
  }

  Future<void> respond(String requestId, bool accept) async {
    await _c.rpc('respond_friend_request',
        params: {'p_id': requestId, 'p_accept': accept});
  }

  /// Annuler une demande, refuser ou retirer un ami.
  Future<void> remove(String friendshipId) async {
    await _c.from('friendships').delete().eq('id', friendshipId);
  }

  Future<List<Profile>> friends() async {
    final rows = await _c
        .from('friendships')
        .select()
        .eq('status', 'accepted')
        .or('requester_id.eq.$myId,addressee_id.eq.$myId');
    final ids = rows
        .map<String>((r) => r['requester_id'] == myId
            ? r['addressee_id'] as String
            : r['requester_id'] as String)
        .toList();
    return _profiles.profilesByIds(ids);
  }

  Future<List<FriendRequest>> requests() async {
    final rows = await _c
        .from('friendships')
        .select()
        .eq('status', 'pending')
        .or('requester_id.eq.$myId,addressee_id.eq.$myId')
        .order('created_at', ascending: false);
    final ids = rows
        .map<String>((r) => r['requester_id'] == myId
            ? r['addressee_id'] as String
            : r['requester_id'] as String)
        .toList();
    final profiles = await _profiles.profilesByIds(ids);
    final byId = {for (final p in profiles) p.id: p};
    final result = <FriendRequest>[];
    for (final r in rows) {
      final incoming = r['addressee_id'] == myId;
      final otherId =
          (incoming ? r['requester_id'] : r['addressee_id']) as String;
      final p = byId[otherId];
      if (p == null) continue;
      result.add(FriendRequest(
          id: r['id'] as String, profile: p, incoming: incoming));
    }
    return result;
  }

  Future<int> incomingCount() async {
    final rows = await _c
        .from('friendships')
        .select('id')
        .eq('status', 'pending')
        .eq('addressee_id', myId);
    return rows.length;
  }
}
