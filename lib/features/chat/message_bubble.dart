import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../../core/errors.dart';
import '../../core/format.dart';
import '../../core/widgets.dart';
import 'chat_repository.dart';
import 'media_viewers.dart';

/// Texte court decrivant un message (liste, reponse citee, notification).
String messagePreview(Map<String, dynamic> m) {
  if (m['deleted_at'] != null) return 'Message supprimé';
  switch (m['type']) {
    case 'image':
      return '📷 Photo';
    case 'video':
      return '🎥 Vidéo';
    case 'audio':
      return '🎤 Message vocal';
    case 'document':
      return '📄 ${(m['file_name'] as String?) ?? 'Document'}';
    case 'sticker':
      return 'Autocollant';
    case 'call':
      return '📞 Appel';
    default:
      return (m['content'] as String?) ?? '';
  }
}

/// Bulle de message. Glisser vers la droite pour repondre.
class MessageBubble extends StatelessWidget {
  final Map<String, dynamic> message;
  final bool mine;
  final String time;
  final bool showTicks;
  final bool read;
  final String? senderName;
  final Map<String, dynamic>? replied;
  final String? repliedName;
  final ChatRepository repo;
  final VoidCallback onReply;
  final VoidCallback onLongPress;

  const MessageBubble({
    super.key,
    required this.message,
    required this.mine,
    required this.time,
    required this.showTicks,
    required this.read,
    required this.senderName,
    required this.replied,
    required this.repliedName,
    required this.repo,
    required this.onReply,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final deleted = message['deleted_at'] != null;
    final type = deleted ? 'deleted' : ((message['type'] as String?) ?? 'text');
    final sticker = type == 'sticker';
    final media = type == 'image' || type == 'video';
    final bg = sticker
        ? Colors.transparent
        : (mine ? cs.primaryContainer : cs.surfaceContainerHighest);
    final fg = mine ? cs.onPrimaryContainer : cs.onSurface;

    if (type == 'call') {
      return _CallLog(message: message, mine: mine, time: time);
    }

    final bubble = Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: onLongPress,
        child: ConstrainedBox(
          constraints: BoxConstraints(
              maxWidth: MediaQuery.of(context).size.width * 0.78),
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 2),
            padding: media
                ? const EdgeInsets.all(4)
                : (sticker
                    ? const EdgeInsets.symmetric(horizontal: 4)
                    : const EdgeInsets.fromLTRB(12, 8, 10, 6)),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(16),
                topRight: const Radius.circular(16),
                bottomLeft: Radius.circular(mine ? 16 : 4),
                bottomRight: Radius.circular(mine ? 4 : 16),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (senderName != null && !mine)
                  Padding(
                    padding:
                        EdgeInsets.fromLTRB(media ? 8 : 0, media ? 4 : 0, 0, 4),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(senderName!,
                          style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: cs.primary)),
                    ),
                  ),
                if (replied != null && !deleted)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: _Quote(
                      name: repliedName ?? '',
                      text: messagePreview(replied!),
                    ),
                  ),
                _content(context, type, fg),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                      media ? 6 : 0, 2, media ? 6 : 0, media ? 2 : 0),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(time,
                          style: TextStyle(
                              fontSize: 11,
                              color: (sticker ? cs.onSurface : fg)
                                  .withValues(alpha: 0.65))),
                      if (showTicks && !deleted) ...[
                        const SizedBox(width: 4),
                        Icon(
                          read ? Icons.done_all : Icons.done,
                          size: 15,
                          color: read
                              ? Colors.lightBlueAccent
                              : fg.withValues(alpha: 0.65),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return Dismissible(
      key: ValueKey('msg-${message['id']}'),
      direction: DismissDirection.startToEnd,
      dismissThresholds: const {DismissDirection.startToEnd: 0.2},
      confirmDismiss: (_) async {
        onReply();
        return false;
      },
      background: Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.only(left: 16),
          child: Icon(Icons.reply, color: cs.primary),
        ),
      ),
      child: bubble,
    );
  }

  Widget _content(BuildContext context, String type, Color fg) {
    final path = message['media_url'] as String?;
    switch (type) {
      case 'deleted':
        return Align(
          alignment: Alignment.centerLeft,
          child: Text('Message supprimé',
              style: TextStyle(
                  color: fg, fontSize: 15, fontStyle: FontStyle.italic)),
        );
      case 'image':
        return path == null
            ? const SizedBox.shrink()
            : _ImageContent(path: path, repo: repo);
      case 'video':
        return path == null
            ? const SizedBox.shrink()
            : _VideoContent(
                path: path,
                seconds: (message['duration_seconds'] as num?)?.toInt(),
                repo: repo);
      case 'audio':
        return path == null
            ? const SizedBox.shrink()
            : VoiceBubble(
                path: path,
                seconds: (message['duration_seconds'] as num?)?.toInt() ?? 0,
                repo: repo,
                color: fg);
      case 'document':
        return path == null
            ? const SizedBox.shrink()
            : _DocContent(
                path: path,
                name: (message['file_name'] as String?) ?? 'Document',
                size: (message['file_size'] as num?)?.toInt(),
                repo: repo,
                color: fg);
      case 'sticker':
        if (path != null && path.startsWith('http')) {
          return Image.network(
            path,
            width: 150,
            height: 150,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => const SizedBox(
              width: 150,
              height: 150,
              child: Icon(Icons.broken_image_outlined),
            ),
          );
        }
        return Text((message['content'] as String?) ?? '🙂',
            style: const TextStyle(fontSize: 56));
      default:
        return Align(
          alignment: Alignment.centerLeft,
          child: Text((message['content'] as String?) ?? '',
              style: TextStyle(color: fg, fontSize: 15.5)),
        );
    }
  }
}

/// Citation du message auquel on repond.
class _Quote extends StatelessWidget {
  final String name;
  final String text;
  const _Quote({required this.name, required this.text});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border(left: BorderSide(color: cs.primary, width: 3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (name.isNotEmpty)
            Text(name,
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: cs.primary)),
          Text(text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13)),
        ],
      ),
    );
  }
}

class _ImageContent extends StatelessWidget {
  final String path;
  final ChatRepository repo;
  const _ImageContent({required this.path, required this.repo});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      future: repo.signedUrl(path),
      builder: (context, snap) {
        final url = snap.data;
        if (url == null || url.isEmpty) {
          return SizedBox(
            width: 220,
            height: 160,
            child: Center(
              child: snap.hasError
                  ? const Icon(Icons.broken_image_outlined)
                  : const CircularProgressIndicator(strokeWidth: 2),
            ),
          );
        }
        return GestureDetector(
          onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => ImageViewerScreen(url: url))),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.network(
              url,
              width: 220,
              height: 220,
              fit: BoxFit.cover,
              loadingBuilder: (c, child, p) => p == null
                  ? child
                  : const SizedBox(
                      width: 220,
                      height: 220,
                      child: Center(
                          child: CircularProgressIndicator(strokeWidth: 2)),
                    ),
              errorBuilder: (_, __, ___) => const SizedBox(
                width: 220,
                height: 160,
                child: Icon(Icons.broken_image_outlined),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _VideoContent extends StatelessWidget {
  final String path;
  final int? seconds;
  final ChatRepository repo;
  const _VideoContent(
      {required this.path, required this.seconds, required this.repo});

  Future<void> _open(BuildContext context) async {
    try {
      final url = await repo.signedUrl(path);
      if (!context.mounted) return;
      await Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => ChatVideoScreen(url: url)));
    } catch (e) {
      if (context.mounted) showError(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => _open(context),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: 220,
          height: 150,
          color: Colors.black87,
          child: Stack(
            alignment: Alignment.center,
            children: [
              const Icon(Icons.play_circle_fill_rounded,
                  size: 56, color: Colors.white70),
              if (seconds != null)
                Positioned(
                  left: 8,
                  bottom: 6,
                  child: Text(mmss(seconds!),
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700)),
                ),
              const Positioned(
                left: 8,
                top: 6,
                child: Icon(Icons.videocam, size: 18, color: Colors.white70),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DocContent extends StatelessWidget {
  final String path;
  final String name;
  final int? size;
  final ChatRepository repo;
  final Color color;
  const _DocContent({
    required this.path,
    required this.name,
    required this.size,
    required this.repo,
    required this.color,
  });

  Future<void> _open(BuildContext context) async {
    try {
      final url = await repo.signedUrl(path);
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (e) {
      if (context.mounted) showError(context, "Impossible d'ouvrir ce fichier.");
    }
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => _open(context),
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: 220,
        child: Row(
          children: [
            Icon(Icons.insert_drive_file_outlined, size: 34, color: color),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: color,
                          fontSize: 14,
                          fontWeight: FontWeight.w600)),
                  if (size != null)
                    Text(fileSize(size!),
                        style: TextStyle(
                            color: color.withValues(alpha: 0.7), fontSize: 12)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Message vocal : lecture / pause avec barre de progression.
class VoiceBubble extends StatefulWidget {
  final String path;
  final int seconds;
  final ChatRepository repo;
  final Color color;

  const VoiceBubble({
    super.key,
    required this.path,
    required this.seconds,
    required this.repo,
    required this.color,
  });

  @override
  State<VoiceBubble> createState() => _VoiceBubbleState();
}

class _VoiceBubbleState extends State<VoiceBubble> {
  VideoPlayerController? _c;
  bool _loading = false;
  bool _playing = false;
  Duration _pos = Duration.zero;

  @override
  void dispose() {
    _c?.removeListener(_onTick);
    _c?.dispose();
    super.dispose();
  }

  void _onTick() {
    final c = _c;
    if (c == null || !mounted) return;
    setState(() {
      _playing = c.value.isPlaying;
      _pos = c.value.position;
    });
  }

  Future<void> _toggle() async {
    if (_loading) return;
    if (_c == null) {
      setState(() => _loading = true);
      try {
        final url = await widget.repo.signedUrl(widget.path);
        final c = VideoPlayerController.networkUrl(Uri.parse(url));
        await c.initialize();
        c.addListener(_onTick);
        _c = c;
      } catch (_) {
        if (mounted) setState(() => _loading = false);
        return;
      }
      if (mounted) setState(() => _loading = false);
    }
    final c = _c;
    if (c == null) return;
    if (c.value.isPlaying) {
      await c.pause();
    } else {
      if (c.value.position >= c.value.duration) {
        await c.seekTo(Duration.zero);
      }
      await c.play();
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = _c?.value.duration.inMilliseconds ?? widget.seconds * 1000;
    final progress =
        total > 0 ? (_pos.inMilliseconds / total).clamp(0.0, 1.0) : 0.0;
    final shown =
        _playing || _pos > Duration.zero ? _pos.inSeconds : widget.seconds;
    return SizedBox(
      width: 220,
      child: Row(
        children: [
          _loading
              ? const SizedBox(
                  width: 40,
                  height: 40,
                  child: Padding(
                    padding: EdgeInsets.all(10),
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : IconButton(
                  onPressed: _toggle,
                  icon: Icon(
                      _playing
                          ? Icons.pause_circle_filled
                          : Icons.play_circle_fill,
                      size: 36,
                      color: widget.color),
                ),
          Expanded(
            child: LinearProgressIndicator(
              value: progress.toDouble(),
              minHeight: 4,
              borderRadius: BorderRadius.circular(2),
              backgroundColor: widget.color.withValues(alpha: 0.2),
              color: widget.color,
            ),
          ),
          const SizedBox(width: 8),
          Text(mmss(shown),
              style: TextStyle(color: widget.color, fontSize: 12)),
        ],
      ),
    );
  }
}

/// Ligne du journal d'appels, au milieu de la discussion.
/// Contenu : "audio:missed", "video:ended:125" (type:resultat[:secondes]).
class _CallLog extends StatelessWidget {
  final Map<String, dynamic> message;
  final bool mine; // true = c'est moi qui ai appele
  final String time;
  const _CallLog({required this.message, required this.mine, required this.time});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final parts = ((message['content'] as String?) ?? '').split(':');
    final video = parts.isNotEmpty && parts[0] == 'video';
    final outcome = parts.length > 1 ? parts[1] : 'ended';
    final secs = parts.length > 2 ? (int.tryParse(parts[2]) ?? 0) : 0;
    final label = video ? 'Appel vidéo' : 'Appel vocal';
    String text;
    IconData icon;
    var bad = false;
    switch (outcome) {
      case 'missed':
        text = mine ? '$label sans réponse' : '$label manqué';
        icon = Icons.call_missed;
        bad = !mine;
        break;
      case 'canceled':
        text = mine ? '$label annulé' : '$label manqué';
        icon = Icons.call_missed;
        bad = !mine;
        break;
      case 'declined':
        text = '$label refusé';
        icon = Icons.call_end;
        bad = !mine;
        break;
      default:
        text = '$label · ${mmss(secs)}';
        icon = video ? Icons.videocam : Icons.call;
    }
    final color = bad ? cs.error : cs.onSurfaceVariant;
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: cs.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 8),
            Text(text, style: TextStyle(color: color, fontSize: 13.5)),
            const SizedBox(width: 10),
            Text(time,
                style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }
}
