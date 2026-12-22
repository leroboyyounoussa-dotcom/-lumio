import 'package:flutter/material.dart';

import '../../core/errors.dart';
import '../../core/events.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import 'video_repository.dart';
import 'video_viewer_screen.dart';

/// Grille des videos d'un utilisateur (profil).
class VideoGrid extends StatefulWidget {
  final String userId;
  const VideoGrid({super.key, required this.userId});

  @override
  State<VideoGrid> createState() => _VideoGridState();
}

class _VideoGridState extends State<VideoGrid> {
  final _repo = VideoRepository();
  List<VideoItem> _items = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    videosChanged.addListener(_onChanged);
    _load();
  }

  @override
  void dispose() {
    videosChanged.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) _load(silent: true);
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      final items = await _repo.userVideos(widget.userId);
      if (!mounted) return;
      setState(() {
        _items = items;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyError(e);
        _loading = false;
      });
    }
  }

  Future<void> _open(int i) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => VideoViewerScreen(items: _items, initialIndex: i),
    ));
    if (mounted) _load(silent: true);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Center(
            child: Text(_error!, style: TextStyle(color: cs.error))),
      );
    }
    if (_items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: Text('Aucune vidéo publiée.',
              style: TextStyle(color: cs.onSurfaceVariant)),
        ),
      );
    }
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: _items.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 2,
        crossAxisSpacing: 2,
        childAspectRatio: 0.62,
      ),
      itemBuilder: (context, i) {
        final v = _items[i];
        final placeholder = Container(
          color: cs.surfaceContainerHighest,
          child: Icon(Icons.play_circle_outline, color: cs.onSurfaceVariant),
        );
        return InkWell(
          onTap: () => _open(i),
          child: Stack(
            fit: StackFit.expand,
            children: [
              v.coverUrl != null
                  ? Image.network(
                      v.coverUrl!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => placeholder,
                    )
                  : placeholder,
              Positioned(
                left: 6,
                bottom: 6,
                child: Row(
                  children: [
                    const Icon(Icons.play_arrow,
                        size: 14,
                        color: Colors.white,
                        shadows: [Shadow(blurRadius: 4, color: Colors.black87)]),
                    const SizedBox(width: 2),
                    Text(compact(v.views),
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            shadows: [
                              Shadow(blurRadius: 4, color: Colors.black87)
                            ])),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
