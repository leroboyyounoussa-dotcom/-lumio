import 'package:flutter/material.dart';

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

/// Panneau d'emojis (inseres dans le message) et d'autocollants (envoyes tout de suite).
class EmojiPanel extends StatelessWidget {
  final void Function(String emoji) onEmoji;
  final void Function(String sticker) onSticker;

  const EmojiPanel({super.key, required this.onEmoji, required this.onSticker});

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

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 250,
      child: DefaultTabController(
        length: 2,
        child: Column(
          children: [
            const TabBar(
              tabs: [
                Tab(text: 'Emojis'),
                Tab(text: 'Autocollants'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _grid(_emojis, 8, 26, onEmoji),
                  _grid(_stickers, 6, 38, onSticker),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
