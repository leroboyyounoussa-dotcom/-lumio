import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

import '../../core/errors.dart';
import '../../core/events.dart';
import '../../core/video_compressor.dart';
import '../../core/widgets.dart';
import 'video_repository.dart';

/// Publier une video : galerie ou camera, description, hashtags, couverture.
class PublishScreen extends StatefulWidget {
  const PublishScreen({super.key});

  @override
  State<PublishScreen> createState() => _PublishScreenState();
}

class _PublishScreenState extends State<PublishScreen> {
  final _repo = VideoRepository();
  final _picker = ImagePicker();
  final _desc = TextEditingController();
  XFile? _video;
  VideoPlayerController? _preview;
  Uint8List? _cover;
  int? _durationSec;
  bool _publishing = false;
  bool _picking = false;
  String _stage = 'Envoi en cours…';

  @override
  void dispose() {
    _preview?.dispose();
    _desc.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    if (_picking) return;
    setState(() => _picking = true);
    try {
      final x = await _picker.pickVideo(
        source: source,
        maxDuration: const Duration(seconds: 90),
      );
      if (x == null) return;
      if (VideoRepository.mimeFor(x.path) == null) {
        if (mounted) {
          showError(context, 'Format non pris en charge (MP4, MOV ou WebM).');
        }
        return;
      }
      final file = File(x.path);
      final size = await file.length();
      if (size > VideoCompressor.maxSourceBytes) {
        if (mounted) {
          showError(
              context,
              'Vidéo trop lourde (${(size / 1048576).toStringAsFixed(0)} Mo). '
              'Maximum : ${VideoCompressor.maxSourceBytes ~/ 1048576} Mo. Choisissez une vidéo plus courte.');
        }
        return;
      }
      final c = VideoPlayerController.file(file);
      try {
        await c.initialize();
      } catch (_) {
        await c.dispose();
        if (mounted) showError(context, 'Impossible de lire cette vidéo.');
        return;
      }
      await c.setLooping(true);
      await c.setVolume(0);
      await c.play();
      if (!mounted) {
        await c.dispose();
        return;
      }
      final old = _preview;
      setState(() {
        _video = x;
        _preview = c;
        _durationSec = c.value.duration.inSeconds;
      });
      await old?.dispose();
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _pickCover() async {
    try {
      final x = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 720,
        imageQuality: 85,
      );
      if (x == null) return;
      final bytes = await x.readAsBytes();
      if (mounted) setState(() => _cover = bytes);
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    }
  }

  Future<void> _publish() async {
    final v = _video;
    if (v == null || _publishing) return;
    setState(() {
      _publishing = true;
      _stage = 'Compression de la vidéo…';
    });
    File? compressed;
    try {
      final original = File(v.path);
      final toSend = await VideoCompressor.compress(original);
      if (toSend.path != original.path) compressed = toSend;
      if (mounted) setState(() => _stage = 'Envoi en cours…');
      await _repo.publish(
        file: toSend,
        description: _desc.text,
        coverBytes: _cover,
        durationSeconds: _durationSec,
      );
      videosChanged.value++;
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    } finally {
      if (compressed != null) {
        try {
          await compressed.delete();
        } catch (_) {}
      }
      if (mounted) setState(() => _publishing = false);
    }
  }

  Widget _sourceButton(IconData icon, String label, ImageSource source) {
    return Expanded(
      child: OutlinedButton(
        onPressed: _picking ? null : () => _pick(source),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(110),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 34),
            const SizedBox(height: 8),
            Text(label),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final c = _preview;
    final tags = VideoRepository.extractHashtags(_desc.text);
    return Scaffold(
      appBar: AppBar(title: const Text('Nouvelle vidéo')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (c == null) ...[
              Text("Choisissez une vidéo (90 s maximum). Elle est compressée automatiquement avant l'envoi.",
                  style: TextStyle(color: cs.onSurfaceVariant)),
              const SizedBox(height: 16),
              Row(
                children: [
                  _sourceButton(
                      Icons.photo_library_outlined, 'Galerie', ImageSource.gallery),
                  const SizedBox(width: 12),
                  _sourceButton(
                      Icons.videocam_outlined, 'Caméra', ImageSource.camera),
                ],
              ),
              if (_picking)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                ),
            ] else ...[
              Center(
                child: SizedBox(
                  height: 340,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: AspectRatio(
                      aspectRatio: c.value.aspectRatio,
                      child: VideoPlayer(c),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Durée : ${_durationSec ?? 0} s',
                      style: TextStyle(color: cs.onSurfaceVariant)),
                  TextButton.icon(
                    onPressed: (_picking || _publishing)
                        ? null
                        : () => _pick(ImageSource.gallery),
                    icon: const Icon(Icons.swap_horiz),
                    label: const Text('Changer'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _desc,
                maxLength: 500,
                minLines: 3,
                maxLines: 6,
                onChanged: (_) => setState(() {}),
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Description',
                  hintText: 'Décrivez votre vidéo… #hashtags',
                  alignLabelWithHint: true,
                ),
              ),
              if (tags.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Wrap(
                    spacing: 6,
                    children: [
                      for (final t in tags)
                        Chip(
                          label: Text('#$t'),
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 16),
              Row(
                children: [
                  if (_cover != null)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.memory(_cover!,
                          width: 54, height: 84, fit: BoxFit.cover),
                    ),
                  if (_cover != null) const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _publishing ? null : _pickCover,
                      icon: const Icon(Icons.image_outlined),
                      label: Text(_cover == null
                          ? 'Choisir une couverture (optionnel)'
                          : 'Changer la couverture'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(50),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _publishing ? null : _publish,
                child: _publishing
                    ? Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(strokeWidth: 2.5)),
                          SizedBox(width: 12),
                          Text(_stage),
                        ],
                      )
                    : const Text('Publier'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
