import 'package:flutter/material.dart';

import '../../core/models.dart';
import 'video_feed_view.dart';

/// Visionneuse plein ecran ouverte depuis la grille d'un profil.
class VideoViewerScreen extends StatelessWidget {
  final List<VideoItem> items;
  final int initialIndex;

  const VideoViewerScreen({
    super.key,
    required this.items,
    required this.initialIndex,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(
            child: VideoFeedView(
              items: items,
              initialIndex: initialIndex,
              playing: true,
              bottomPadding: MediaQuery.of(context).padding.bottom + 12,
              onEmpty: () => Navigator.of(context).maybePop(),
            ),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.topLeft,
              child: IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
