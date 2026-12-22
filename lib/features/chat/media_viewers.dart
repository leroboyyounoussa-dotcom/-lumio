import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

/// Photo en plein ecran (zoom possible).
class ImageViewerScreen extends StatelessWidget {
  final String url;
  const ImageViewerScreen({super.key, required this.url});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
      ),
      body: Center(
        child: InteractiveViewer(
          child: Image.network(
            url,
            fit: BoxFit.contain,
            loadingBuilder: (c, child, p) => p == null
                ? child
                : const Center(
                    child: CircularProgressIndicator(color: Colors.white)),
            errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined,
                color: Colors.white54, size: 56),
          ),
        ),
      ),
    );
  }
}

/// Video recue dans une discussion.
class ChatVideoScreen extends StatefulWidget {
  final String url;
  const ChatVideoScreen({super.key, required this.url});

  @override
  State<ChatVideoScreen> createState() => _ChatVideoScreenState();
}

class _ChatVideoScreenState extends State<ChatVideoScreen> {
  VideoPlayerController? _c;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final c = VideoPlayerController.networkUrl(Uri.parse(widget.url));
    _c = c;
    try {
      await c.initialize();
      if (!mounted) return;
      await c.setLooping(true);
      await c.play();
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final ready = c != null && c.value.isInitialized;
    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
      ),
      body: Center(
        child: _failed
            ? const Text('Lecture impossible',
                style: TextStyle(color: Colors.white70))
            : !ready
                ? const CircularProgressIndicator(color: Colors.white)
                : GestureDetector(
                    onTap: () {
                      setState(() {
                        c.value.isPlaying ? c.pause() : c.play();
                      });
                    },
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        AspectRatio(
                          aspectRatio: c.value.aspectRatio,
                          child: VideoPlayer(c),
                        ),
                        if (!c.value.isPlaying)
                          const Icon(Icons.play_arrow_rounded,
                              size: 84, color: Colors.white70),
                      ],
                    ),
                  ),
      ),
      bottomNavigationBar: ready
          ? VideoProgressIndicator(
              c,
              allowScrubbing: true,
              padding: const EdgeInsets.all(12),
            )
          : null,
    );
  }
}
