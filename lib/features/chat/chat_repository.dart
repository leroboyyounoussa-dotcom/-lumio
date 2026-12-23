import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/errors.dart';
import '../../core/models.dart';

class _SignedEntry {
  final Future<String> future;
  final DateTime at;
  _SignedEntry(this.future, this.at);
}

class ChatRepository {
  static const maxBytes = 50 * 1024 * 1024;
  static final Map<String, _SignedEntry> _signed = {};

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

  Future<void> sendText(String conversationId, String text,
      {String? replyTo}) async {
    await _c.from('messages').insert({
      'conversation_id': conversationId,
      'sender_id': myId,
      'type': 'text',
      'content': text.trim(),
      'reply_to': replyTo,
    });
  }

  /// Autocollant emoji.
  Future<void> sendSticker(String conversationId, String emoji,
      {String? replyTo}) async {
    await _c.from('messages').insert({
      'conversation_id': conversationId,
      'sender_id': myId,
      'type': 'sticker',
      'content': emoji,
      'reply_to': replyTo,
    });
  }

  /// Autocollant image (cree par l'utilisateur).
  Future<void> sendStickerImage(String conversationId, String url,
      {String? replyTo}) async {
    await _c.from('messages').insert({
      'conversation_id': conversationId,
      'sender_id': myId,
      'type': 'sticker',
      'media_url': url,
      'reply_to': replyTo,
    });
  }

  static String mimeFor(String name) {
    final dot = name.lastIndexOf('.');
    final ext = dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
    const map = {
      'jpg': 'image/jpeg',
      'jpeg': 'image/jpeg',
      'png': 'image/png',
      'webp': 'image/webp',
      'gif': 'image/gif',
      'mp4': 'video/mp4',
      'mov': 'video/quicktime',
      'webm': 'video/webm',
      'm4a': 'audio/mp4',
      'aac': 'audio/aac',
      'mp3': 'audio/mpeg',
      'pdf': 'application/pdf',
      'txt': 'text/plain',
      'zip': 'application/zip',
      'doc': 'application/msword',
      'docx':
          'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'xls': 'application/vnd.ms-excel',
      'xlsx':
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'ppt': 'application/vnd.ms-powerpoint',
      'pptx':
          'application/vnd.openxmlformats-officedocument.presentationml.presentation',
    };
    return map[ext] ?? 'application/octet-stream';
  }

  /// Envoie une photo, une video, un vocal ou un document (50 Mo max).
  Future<void> sendFile({
    required String conversationId,
    required File file,
    required String type,
    required String fileName,
    int? durationSeconds,
    String? replyTo,
  }) async {
    final size = await file.length();
    if (size > maxBytes) {
      throw const AuthFailure('Fichier trop lourd (50 Mo maximum).');
    }
    final safe = fileName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final path = '$conversationId/${DateTime.now().millisecondsSinceEpoch}_$safe';
    final bucket = _c.storage.from('chat-media');
    await bucket.upload(path, file,
        fileOptions: FileOptions(contentType: mimeFor(fileName)));
    try {
      await _c.from('messages').insert({
        'conversation_id': conversationId,
        'sender_id': myId,
        'type': type,
        'media_url': path,
        'file_name': fileName,
        'file_size': size,
        'duration_seconds': durationSeconds,
        'reply_to': replyTo,
      });
    } catch (e) {
      try {
        await bucket.remove([path]);
      } catch (_) {}
      rethrow;
    }
  }

  /// Lien temporaire (1 h) vers un fichier prive de discussion.
  Future<String> signedUrl(String path) {
    final e = _signed[path];
    if (e != null && DateTime.now().difference(e.at).inMinutes < 45) {
      return e.future;
    }
    final f = _c.storage.from('chat-media').createSignedUrl(path, 3600);
    _signed[path] = _SignedEntry(f, DateTime.now());
    f.catchError((Object _) {
      _signed.remove(path);
      return '';
    });
    return f;
  }

  Future<void> deleteMessage(String messageId) async {
    await _c
        .from('messages')
        .update({'deleted_at': DateTime.now().toUtc().toIso8601String()}).eq(
            'id', messageId);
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

  // --- parametres de la discussion --------------------------------------

  Future<bool> isMuted(String conversationId) async {
    final row = await _c
        .from('conversation_members')
        .select('muted')
        .eq('conversation_id', conversationId)
        .eq('user_id', myId)
        .maybeSingle();
    return (row?['muted'] as bool?) ?? false;
  }

  Future<void> setMuted(String conversationId, bool muted) async {
    await _c
        .from('conversation_members')
        .update({'muted': muted})
        .eq('conversation_id', conversationId)
        .eq('user_id', myId);
  }

  // --- groupes ---------------------------------------------------------

  Future<String> createGroup(String name, List<String> memberIds) async {
    final res = await _c.rpc('create_group',
        params: {'p_name': name, 'p_member_ids': memberIds});
    return res as String;
  }

  Future<void> addMembers(String conversationId, List<String> ids) async {
    await _c.rpc('add_group_members',
        params: {'p_conversation': conversationId, 'p_member_ids': ids});
  }

  Future<void> leaveGroup(String conversationId) async {
    await _c
        .from('conversation_members')
        .delete()
        .eq('conversation_id', conversationId)
        .eq('user_id', myId);
  }

  Future<List<Map<String, dynamic>>> memberRows(String conversationId) async {
    final rows = await _c
        .from('conversation_members')
        .select('user_id, role')
        .eq('conversation_id', conversationId);
    return rows;
  }
}
