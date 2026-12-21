import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/models.dart';

class ChatRepository {
  final SupabaseClient _c = Supabase.instance.client;

  String get myId => _c.auth.currentUser!.id;

  Future<List<ConversationSummary>> conversations() async {
    final res = await _c.rpc('my_conversations');
    return (res as List)
        .map((e) =>
            ConversationSummary.fromMap(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  /// Ouvre (ou cree) la discussion privee. Le serveur exige d'etre amis.
  Future<String> openDm(String otherId) async {
    final res = await _c.rpc('get_or_create_dm', params: {'other_id': otherId});
    return res as String;
  }

  Future<void> sendText(String conversationId, String text) async {
    await _c.from('messages').insert({
      'conversation_id': conversationId,
      'sender_id': myId,
      'type': 'text',
      'content': text.trim(),
    });
  }

  Stream<List<Map<String, dynamic>>> messages(String conversationId) {
    return _c
        .from('messages')
        .stream(primaryKey: ['id'])
        .eq('conversation_id', conversationId)
        .order('created_at', ascending: false)
        .limit(200);
  }

  Stream<List<Map<String, dynamic>>> members(String conversationId) {
    return _c
        .from('conversation_members')
        .stream(primaryKey: ['conversation_id', 'user_id'])
        .eq('conversation_id', conversationId);
  }

  Future<void> markRead(String conversationId) async {
    await _c.rpc('mark_conversation_read',
        params: {'p_conversation': conversationId});
  }
}
