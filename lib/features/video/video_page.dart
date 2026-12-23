import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../core/format.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../profile/profile_widgets.dart';

const _shadow = [Shadow(blurRadius: 6, color: Colors.black54)];

/// Une page plein ecran : lecteur video + boutons (like, commentaires...).
class VideoPage extends StatefulWidget {
  final VideoItem item;
  final bool shouldLoad;
  final bool playing;
  final bool isMine;
  final double bottomPadding;
  final VoidCallback onLike;
  final VoidCallback onFollow;
  final VoidCallback onComments;
  final VoidCallback onShare;
  final VoidCallback onProfile;
  final VoidCallback onDelete;
  final VoidCallback onReport;
  final bool canModerate;
  final VoidCallback onModerate;

  const VideoPage({
    super.key,
    required this.item,
    required this.shouldLoad,
    required this.playing,
    required this.isMine,
    required this.bottomPadding,
    required this.onLike,
    required this.onFollow,
    required this.onComments,
    required this.onShare,
    required this.onProfile,
    required this.onDelete,
    required this.onReport,
    required this.canModerate,
    required this.onModerate,
  });

  @override
  State<VideoPage> createState() => _VideoPageState();
}

class _VideoPageState extends State<VideoPage> {
  VideoPlayerController? _c;
  bool _ready = false;
  bool _failed = false;
  bool _userPaused = false;

  @override
  void initState() {
    super.initState();
    if (widget.shouldLoad) _init();
  }

  @override
  void didUpdateWidget(VideoPage old) {
    super.didUpdateWidget(old);
    if (widget.shouldLoad && _c == null && !_failed) _init();
    if (!widget.shouldLoad && _c != null) _disposeController();
    if (!widget.playing) _userPaused = false;
    _applyPlayState();
  }

  @override
  void dispose() {
    _disposeController();
    super.dispose();
  }

  Future<void> _init() async {
    final c = VideoPlayerController.networkUrl(Uri.parse(widget.item.videoUrl));
    _c = c;
    try {
      await c.initialize();
      if (!mounted || _c != c) return;
      await c.setLooping(true);
      if (!mounted || _c != c) return;
      setState(() => _ready = true);
      _applyPlayState();
    } catch (_) {
      if (mounted && _c == c) setState(() => _failed = true);
    }
  }

  void _disposeController() {
    final c = _c;
    _c = null;
    _ready = false;
    c?.dispose();
  }

  void _applyPlayState() {
    final c = _c;
    if (c == null || !_ready) return;
    final shouldPlay = widget.playing && !_userPaused;
    if (shouldPlay && !c.value.isPlaying) c.play();
    if (!shouldPlay && c.value.isPlaying) c.pause();
  }

  Widget _buildVideo() {
    final v = widget.item;
    final c = _c;
    if (_failed) {
      return const Center(
        child: Text('Lecture impossible',
            style: TextStyle(color: Colors.white70)),
      );
    }
    if (!_ready || c == null) {
      if (v.coverUrl != null) {
        return Image.network(
          v.coverUrl!,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
        );
      }
      return const SizedBox.shrink();
    }
    final size = c.value.size;
    final portrait = size.height >= size.width;
    return SizedBox.expand(
      child: FittedBox(
        fit: portrait ? BoxFit.cover : BoxFit.contain,
        child: SizedBox(
          width: size.width,
          height: size.height,
          child: VideoPlayer(c),
        ),
      ),
    );
  }

  Widget _avatar(VideoItem v) {
    return SizedBox(
      width: 54,
      height: 62,
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          GestureDetector(
            onTap: widget.onProfile,
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration:
                  const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
              child: UserAvatar(url: v.avatarUrl, name: v.fullName, radius: 22),
            ),
          ),
          if (!widget.isMine && !v.isFollowing)
            Positioned(
              bottom: 0,
              child: GestureDetector(
                onTap: widget.onFollow,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: const BoxDecoration(
                    gradient: AppTheme.gradient,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.add, size: 16, color: Colors.white),
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.item;
    final c = _c;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        setState(() => _userPaused = !_userPaused);
        _applyPlayState();
      },
      child: Container(
        color: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: [
            _buildVideo(),
            const Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0x00000000),
                        Color(0x00000000),
                        Color(0x99000000),
                      ],
                      stops: [0.0, 0.55, 1.0],
                    ),
                  ),
                ),
              ),
            ),
            if (_ready && _userPaused)
              const Center(
                child: Icon(Icons.play_arrow_rounded,
                    size: 84, color: Colors.white70),
              ),
            if (!_ready && !_failed)
              const Center(child: CircularProgressIndicator(color: Colors.white)),
            Positioned(
              left: 14,
              right: 84,
              bottom: widget.bottomPadding + 8,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  GestureDetector(
                    onTap: widget.onProfile,
                    child: Text('@${v.username}',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            shadows: _shadow)),
                  ),
                  if (v.description.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(v.description,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white, fontSize: 14, shadows: _shadow)),
                  ],
                  const SizedBox(height: 6),
                  Text('${compact(v.views)} vues',
                      style: const TextStyle(
                          color: Colors.white70, fontSize: 12, shadows: _shadow)),
                ],
              ),
            ),
            Positioned(
              right: 8,
              bottom: widget.bottomPadding + 8,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _avatar(v),
                  const SizedBox(height: 6),
                  _Action(
                    icon: v.likedByMe ? Icons.favorite : Icons.favorite_border,
                    color: v.likedByMe ? Colors.redAccent : Colors.white,
                    label: compact(v.likes),
                    onTap: widget.onLike,
                  ),
                  _Action(
                    icon: Icons.chat_bubble_outline,
                    label: compact(v.comments),
                    onTap: widget.onComments,
                  ),
                  _Action(
                    icon: Icons.reply,
                    label: compact(v.shares),
                    onTap: widget.onShare,
                  ),
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.more_vert,
                        color: Colors.white, size: 30, shadows: _shadow),
                    onSelected: (v) {
                      if (v == 'delete') {
                        widget.onDelete();
                      } else if (v == 'moderate') {
                        widget.onModerate();
                      } else {
                        widget.onReport();
                      }
                    },
                    itemBuilder: (_) => [
                      if (widget.isMine)
                        const PopupMenuItem(
                          value: 'delete',
                          child: Text('Supprimer la vidéo'),
                        )
                      else
                        const PopupMenuItem(
                          value: 'report',
                          child: Text('Signaler la vidéo'),
                        ),
                      if (!widget.isMine && widget.canModerate)
                        const PopupMenuItem(
                          value: 'moderate',
                          child: Text('Supprimer (administrateur)'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (_ready && c != null)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: VideoProgressIndicator(
                  c,
                  allowScrubbing: false,
                  padding: EdgeInsets.zero,
                  colors: const VideoProgressColors(
                    playedColor: Colors.white,
                    bufferedColor: Colors.white24,
                    backgroundColor: Colors.white10,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Action extends StatelessWidget {
  final IconData icon;
  final String? label;
  final VoidCallback onTap;
  final Color color;

  const _Action({
    required this.icon,
    required this.onTap,
    this.label,
    this.color = Colors.white,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(30),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 34, color: color, shadows: _shadow),
            if (label != null)
              Text(label!,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      shadows: _shadow)),
          ],
        ),
      ),
    );
  }
}
