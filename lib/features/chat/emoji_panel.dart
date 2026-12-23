import 'package:flutter/material.dart';

import 'create_sticker_screen.dart';
import 'sticker_repository.dart';

const _emojis = [
  '😀', '😃', '😄', '😁', '😆', '😅', '😂', '🤣', '😊', '😇', '🙂', '😉',
  '😍', '🥰', '😘', '😋', '😎', '🤩', '🥳', '😏', '😒', '😔', '😢', '😭',
  '😤', '😡', '🤯', '😱', '🤗', '🤔', '🤫', '🙄', '😴', '🤒', '🥶', '🥵',
  '👍', '👎', '👏', '🙌', '🙏', '💪', '👋', '🤝', '✌️', '🤞', '👌', '🤟',
  '❤️', '🧡', '💛', '💚', '💙', '💜', '🖤', '💔', '🔥', '✨', '🎉', '🎂',
  '🎁', '⭐', '🌹', '☀️', '🌙', '⚡', '💯', '✅', '❌', '🚀', '⚽', '🎵',
];

const _stickers = [
  '🔥', '💯', '😂', '😍', '🥳', '😎', '🤝', '👍', '❤️', '🎉', '😭', '🙏',
  '💪', '🤔', '😴', '🤩', '🙌', '👏', '😡', '🥰', '😱', '✨', '🎂', '🌹',
];

/// Emojis (inseres dans le message), autocollants emoji et "Mes autocollants"
/// (images creees par l'utilisateur, envoyees tout de suite).
class EmojiPanel extends StatefulWidget {
  final void Function(String emoji) onEmoji;
  final void Function(String sticker) onSticker;
  final void Function(String url) onStickerImage;

  const EmojiPanel({
    super.key,
    required this.onEmoji,
    required this.onSticker,
    required this.onStickerImage,
  });

  @override
  State<EmojiPanel> createState() => _EmojiPanelState();
}

class _EmojiPanelState extends State<EmojiPanel> {
  final _repo = StickerRepository();
  List<Map<String, dynamic>> _mine = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await _repo.mine();
      if (mounted) setState(() => _mine = r);
    } catch (_) {}
  }

  Future<void> _create() async {
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const CreateStickerScreen()),
    );
    if (ok == true) _load();
  }

  Future<void> _delete(Map<String, dynamic> s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer cet autocollant ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(minimumSize: const Size(100, 40)),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _repo.delete(s['id'] as String, s['url'] as String);
    } catch (_) {}
    _load();
  }

  Widget _grid(List<String> items, int columns, double size,
      void Function(String) onTap) {
    return GridView.builder(
      padding: const EdgeInsets.all(8),
      itemCount: items.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
      ),
      itemBuilder: (context, i) => InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => onTap(items[i]),
        child: Center(child: Text(items[i], style: TextStyle(fontSize: size))),
      ),
    );
  }

  Widget _mineGrid() {
    final cs = Theme.of(context).colorScheme;
    return GridView.builder(
      padding: const EdgeInsets.all(10),
      itemCount: _mine.length + 1,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
      ),
      itemBuilder: (context, i) {
        if (i == 0) {
          return InkWell(
            onTap: _create,
            borderRadius: BorderRadius.circular(14),
            child: Container(
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(Icons.add_photo_alternate_outlined,
                  size: 30, color: cs.primary),
            ),
          );
        }
        final s = _mine[i - 1];
        return InkWell(
          onTap: () => widget.onStickerImage(s['url'] as String),
          onLongPress: () => _delete(s),
          child: Image.network(
            s['url'] as String,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) =>
                const Icon(Icons.broken_image_outlined),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 250,
      child: DefaultTabController(
        length: 3,
        child: Column(
          children: [
            const TabBar(
              tabs: [
                Tab(text: 'Emojis'),
                Tab(text: 'Autocollants'),
                Tab(text: 'Les miens'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _grid(_emojis, 8, 26, widget.onEmoji),
                  _grid(_stickers, 6, 38, widget.onSticker),
                  _mineGrid(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
