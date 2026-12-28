import 'dart:io';

import 'package:light_compressor/light_compressor.dart';

/// Reduit le poids d'une video sur le telephone avant l'envoi
/// (qualite "moyenne", format H.264 compatible partout).
/// En cas de probleme, la video d'origine est envoyee telle quelle.
class VideoCompressor {
  /// Taille maximale acceptee AVANT compression.
  static const maxSourceBytes = 300 * 1024 * 1024;

  /// En dessous de ce poids, inutile de compresser.
  static const skipBelowBytes = 6 * 1024 * 1024;

  static Future<File> compress(File input) async {
    try {
      final size = await input.length();
      if (size < skipBelowBytes) return input;
      final name = 'lumio_${DateTime.now().millisecondsSinceEpoch}.mp4';
      final dynamic response = await LightCompressor().compressVideo(
        path: input.path,
        videoQuality: VideoQuality.medium,
        isMinBitrateCheckEnabled: false,
        video: Video(videoName: name),
        android: AndroidConfig(isSharedStorage: false, saveAt: SaveAt.Movies),
        ios: IOSConfig(saveInGallery: false),
      );
      if (response is OnSuccess) {
        final out = File(response.destinationPath);
        if (await out.exists()) {
          final outSize = await out.length();
          if (outSize > 0 && outSize < size) return out;
          await out.delete();
        }
      }
    } catch (_) {}
    return input;
  }
}
