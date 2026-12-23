import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

class StickerRepository {
  final SupabaseClient _c = Supabase.instance.client;

  String get myId => _c.auth.currentUser!.id;

  Future<List<Map<String, dynamic>>> mine() async {
    final rows = await _c
        .from('stickers')
        .select('id, url')
        .eq('owner_id', myId)
        .order('created_at', ascending: false)
        .limit(100);
    return rows;
  }

  Future<void> create(Uint8List png) async {
    final path = '$myId/${DateTime.now().millisecondsSinceEpoch}.png';
    final bucket = _c.storage.from('stickers');
    await bucket.uploadBinary(path, png,
        fileOptions: const FileOptions(contentType: 'image/png'));
    final url = bucket.getPublicUrl(path);
    try {
      await _c.from('stickers').insert({'owner_id': myId, 'url': url});
    } catch (e) {
      try {
        await bucket.remove([path]);
      } catch (_) {}
      rethrow;
    }
  }

  Future<void> delete(String id, String url) async {
    await _c.from('stickers').delete().eq('id', id);
    try {
      const marker = '/object/public/stickers/';
      final i = url.indexOf(marker);
      if (i >= 0) {
        await _c.storage.from('stickers').remove([url.substring(i + marker.length)]);
      }
    } catch (_) {}
  }
}
