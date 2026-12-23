import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/errors.dart';
import '../../core/widgets.dart';
import 'sticker_maker.dart';
import 'sticker_repository.dart';

/// Creer son propre autocollant a partir d'une photo.
class CreateStickerScreen extends StatefulWidget {
  const CreateStickerScreen({super.key});

  @override
  State<CreateStickerScreen> createState() => _CreateStickerScreenState();
}

class _CreateStickerScreenState extends State<CreateStickerScreen> {
  final _picker = ImagePicker();
  final _repo = StickerRepository();
  final _caption = TextEditingController();
  Uint8List? _src;
  bool _busy = false;

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    try {
      final x = await _picker.pickImage(
          source: source, maxWidth: 1024, imageQuality: 90);
      if (x == null) return;
      final bytes = await x.readAsBytes();
      if (mounted) setState(() => _src = bytes);
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    }
  }

  Future<void> _create() async {
    final src = _src;
    if (src == null || _busy) return;
    setState(() => _busy = true);
    try {
      final png = await StickerMaker.make(src, caption: _caption.text);
      await _repo.create(png);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final src = _src;
    return Scaffold(
      appBar: AppBar(title: const Text('Créer un autocollant')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (src == null) ...[
              Text(
                  'Choisissez une photo. Elle sera recadrée en carré avec les coins arrondis.',
                  style: TextStyle(color: cs.onSurfaceVariant)),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pick(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_outlined),
                      label: const Text('Galerie'),
                      style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(56)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pick(ImageSource.camera),
                      icon: const Icon(Icons.photo_camera_outlined),
                      label: const Text('Caméra'),
                      style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(56)),
                    ),
                  ),
                ],
              ),
            ] else ...[
              Center(
                child: SizedBox(
                  width: 300,
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(56),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.memory(src, fit: BoxFit.cover),
                          if (_caption.text.trim().isNotEmpty)
                            Align(
                              alignment: Alignment.bottomCenter,
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Text(
                                  _caption.text.trim(),
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 28,
                                    fontWeight: FontWeight.w900,
                                    shadows: [
                                      Shadow(blurRadius: 6, color: Colors.black),
                                      Shadow(blurRadius: 2, color: Colors.black),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Center(
                child: TextButton.icon(
                  onPressed: _busy ? null : () => _pick(ImageSource.gallery),
                  icon: const Icon(Icons.swap_horiz),
                  label: const Text('Changer de photo'),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _caption,
                maxLength: 30,
                onChanged: (_) => setState(() {}),
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: 'Texte sur l\'autocollant (facultatif)',
                  counterText: '',
                  prefixIcon: Icon(Icons.text_fields),
                ),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _busy ? null : _create,
                child: _busy
                    ? const SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.5))
                    : const Text("Créer l'autocollant"),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
