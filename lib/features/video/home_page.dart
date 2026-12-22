import 'package:flutter/material.dart';

import '../../core/errors.dart';
import '../../core/events.dart';
import '../../core/models.dart';
import 'video_feed_view.dart';
import 'video_repository.dart';

/// Accueil : fil vertical avec 4 onglets (Pour toi, Recents, Populaires, Suivis).
class HomePage extends StatefulWidget {
  final bool active;
  const HomePage({super.key, required this.active});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  final _repo = VideoRepository();
  FeedKind _kind = FeedKind.forYou;
  List<VideoItem> _items = [];
  bool _loading = true;
  bool _resumed = true;
  bool _dirty = false;
  String? _error;
  int _epoch = 0;
  int _offset = 0;

  static const _tabs = {
    FeedKind.forYou: 'Pour toi',
    FeedKind.recent: 'Récents',
    FeedKind.popular: 'Populaires',
    FeedKind.following: 'Suivis',
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    videosChanged.addListener(_onVideosChanged);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    videosChanged.removeListener(_onVideosChanged);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final r = state == AppLifecycleState.resumed;
    if (r != _resumed && mounted) setState(() => _resumed = r);
  }

  @override
  void didUpdateWidget(HomePage old) {
    super.didUpdateWidget(old);
    if (!old.active && widget.active && _dirty) {
      _dirty = false;
      _load(silent: true);
    }
  }

  void _onVideosChanged() {
    if (!mounted) return;
    if (widget.active) return; // suppression depuis le fil lui-meme
    _dirty = true;
  }

  Future<void> _load({bool silent = false}) async {
    final kind = _kind;
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final items = await _repo.feed(kind);
      if (!mounted || kind != _kind) return;
      setState(() {
        _items = items;
        _offset = items.length;
        _epoch++;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyError(e);
        _loading = false;
      });
    }
  }

  Future<List<VideoItem>> _loadMore(FeedKind kind, int epoch) async {
    final more = await _repo.feed(kind, offset: _offset);
    if (kind == _kind && epoch == _epoch) _offset += more.length;
    return more;
  }

  void _selectTab(FeedKind k) {
    if (k == _kind) {
      _load();
      return;
    }
    setState(() => _kind = k);
    _load();
  }

  Widget _tabsBar() {
    const shadow = [Shadow(blurRadius: 6, color: Colors.black54)];
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (final e in _tabs.entries)
            GestureDetector(
              onTap: () => _selectTab(e.key),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      e.value,
                      style: TextStyle(
                        color: e.key == _kind ? Colors.white : Colors.white60,
                        fontSize: 15,
                        fontWeight:
                            e.key == _kind ? FontWeight.w800 : FontWeight.w500,
                        shadows: shadow,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Container(
                      height: 2.5,
                      width: 22,
                      color: e.key == _kind ? Colors.white : Colors.transparent,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _message(String text, {bool retry = false}) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(text,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 15)),
            if (retry)
              TextButton(
                onPressed: _load,
                child: const Text('Réessayer'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: Colors.white));
    }
    if (_error != null) return _message(_error!, retry: true);
    if (_items.isEmpty) {
      return _message(_kind == FeedKind.following
          ? 'Suivez des créateurs pour voir leurs vidéos ici.'
          : "Aucune vidéo pour l'instant.\nTouchez + pour publier la première !");
    }
    final kind = _kind;
    final epoch = _epoch;
    return VideoFeedView(
      key: ValueKey('${kind.name}-$epoch'),
      items: _items,
      playing: widget.active && _resumed,
      loadMore: () => _loadMore(kind, epoch),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.black,
      child: Stack(
        children: [
          Positioned.fill(child: _body()),
          SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: _tabsBar(),
            ),
          ),
        ],
      ),
    );
  }
}
