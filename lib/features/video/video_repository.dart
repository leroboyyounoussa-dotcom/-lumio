import 'dart:io';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/errors.dart';
import '../../core/media_storage.dart';
import '../../core/models.dart';

enum FeedKind { forYou, recent, popular, following }

class VideoRepository {
  static const pageSize = 15;
  /// 90 Mo avec Cloudflare, 50 Mo avec Supabase (offre gratuite).
  static int get maxMb => MediaStorage.enabled ? 90 : 50;
  static int get maxBytes => maxMb * 1024 * 1024;
  static const _mimes = {
    'mp4': 'video/mp4',
    'mov': 'video/quicktime',
    'webm': 'video/webm',
  };

  final SupabaseClient _c = Supabase.instance.client;

  String get myId => _c.auth.currentUser!.id;

  static String? mimeFor(String path) {
    final dot = path.lastIndexOf('.');
    if (dot < 0) return null;
    return _mimes[path.substring(dot + 1).toLowerCase()];
  }

  static List<String> extractHashtags(String text) {
    final re = RegExp(r'#([\p{L}\p{N}_]+)', unicode: true);
    final tags = <String>{};
    for (final m in re.allMatches(text)) {
      tags.add(m.group(1)!.toLowerCase());
      if (tags.length >= 10) break;
    }
    return tags.toList();
  }

  List<VideoItem> _items(List<Map<String, dynamic>> rows) =>
      rows.map<VideoItem>((m) => VideoItem.fromMap(m)).toList();

  Future<List<VideoItem>> feed(FeedKind kind, {int offset = 0}) async {
    final base = _c.from('video_feed').select();
    final filtered =
        kind == FeedKind.following ? base.eq('is_following', true) : base;
    final ordered = switch (kind) {
      FeedKind.forYou => filtered.order('score', ascending: false),
      FeedKind.recent ||
      FeedKind.following =>
        filtered.order('created_at', ascending: false),
      FeedKind.popular => filtered
          .order('likes_count', ascending: false)
          .order('views_count', ascending: false),
    };
    final rows = await ordered.range(offset, offset + pageSize - 1);
    return _items(rows);
  }

  Future<List<VideoItem>> userVideos(String userId) async {
    final rows = await _c
        .from('video_feed')
        .select()
        .eq('user_id', userId)
        .order('created_at', ascending: false)
        .limit(60);
    return _items(rows);
  }

  Future<void> like(String videoId) async {
    await _c.from('video_likes').insert({'video_id': videoId, 'user_id': myId});
  }

  Future<void> unlike(String videoId) async {
    await _c
        .from('video_likes')
        .delete()
        .eq('video_id', videoId)
        .eq('user_id', myId);
  }

  Future<void> registerView(String videoId) async {
    await _c.rpc('register_view', params: {'p_video': videoId});
  }

  Future<void> registerShare(String videoId) async {
    await _c.rpc('register_share', params: {'p_video': videoId});
  }

  Future<List<Map<String, dynamic>>> comments(String videoId) async {
    final rows = await _c
        .from('comments')
        .select('*, profiles(username, full_name, avatar_url)')
        .eq('video_id', videoId)
        .order('created_at', ascending: true)
        .limit(300);
    return rows;
  }

  Future<void> addComment(String videoId, String text, {String? parentId}) async {
    await _c.from('comments').insert({
      'video_id': videoId,
      'user_id': myId,
      'content': text.trim(),
      'parent_id': parentId,
    });
  }

  Future<void> deleteComment(String commentId) async {
    await _c.from('comments').delete().eq('id', commentId);
  }

  Future<void> publish({
    required File file,
    required String description,
    Uint8List? coverBytes,
    int? durationSeconds,
  }) async {
    final mime = mimeFor(file.path);
    if (mime == null) {
      throw const AuthFailure('Format non pris en charge (MP4, MOV ou WebM).');
    }
    if (await file.length() > maxBytes) {
      throw AuthFailure('Vidéo trop lourde ($maxMb Mo maximum).');
    }
    final ts = DateTime.now().millisecondsSinceEpoch;
    final ext = file.path.substring(file.path.lastIndexOf('.') + 1).toLowerCase();
    final coverPath = '$myId/$ts.jpg';
    final covers = _c.storage.from('covers');

    // 1) la video : Cloudflare R2 (ou Supabase si desactive)
    String videoUrl;
    String? supabasePath;
    if (MediaStorage.enabled) {
      videoUrl = await MediaStorage.uploadVideo(
          file: file, userId: myId, ext: ext, mime: mime);
    } else {
      supabasePath = '$myId/$ts.$ext';
      final videos = _c.storage.from('videos');
      await videos.upload(supabasePath, file,
          fileOptions: FileOptions(contentType: mime));
      videoUrl = videos.getPublicUrl(supabasePath);
    }

    // 2) la couverture (petite image) et la ligne en base : Supabase
    String? coverUrl;
    try {
      if (coverBytes != null) {
        await covers.uploadBinary(coverPath, coverBytes,
            fileOptions: const FileOptions(contentType: 'image/jpeg'));
        coverUrl = covers.getPublicUrl(coverPath);
      }
      await _c.from('videos').insert({
        'user_id': myId,
        'video_url': videoUrl,
        'cover_url': coverUrl,
        'description': description.trim(),
        'hashtags': extractHashtags(description),
        'duration_seconds': durationSeconds,
      });
    } catch (e) {
      // nettoyage des fichiers deja envoyes si l'enregistrement echoue
      try {
        if (supabasePath != null) {
          await _c.storage.from('videos').remove([supabasePath]);
        } else {
          await MediaStorage.delete(videoUrl);
        }
        if (coverBytes != null) await covers.remove([coverPath]);
      } catch (_) {}
      rethrow;
    }
  }

  Future<void> deleteVideo(VideoItem v) async {
    await _c.from('videos').delete().eq('id', v.id);
    if (MediaStorage.owns(v.videoUrl)) {
      await MediaStorage.delete(v.videoUrl);
    } else {
      await _removeFile('videos', v.videoUrl);
    }
    if (v.coverUrl != null) await _removeFile('covers', v.coverUrl!);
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
