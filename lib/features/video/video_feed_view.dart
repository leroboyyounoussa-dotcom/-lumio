import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/errors.dart';
import '../../core/events.dart';
import '../../core/models.dart';
import '../../core/session_info.dart';
import '../../core/widgets.dart';
import '../profile/profile_repository.dart';
import '../profile/user_profile_screen.dart';
import '../safety/report_sheet.dart';
import '../admin/admin_repository.dart';
import 'comments_sheet.dart';
import 'video_page.dart';
import 'video_repository.dart';

/// Fil vertical plein ecran (accueil et visionneuse des profils).
class VideoFeedView extends StatefulWidget {
  final List<VideoItem> items;
  final int initialIndex;
  final bool playing;
  final double bottomPadding;
  final Future<List<VideoItem>> Function()? loadMore;
  final VoidCallback? onEmpty;

  const VideoFeedView({
    super.key,
    required this.items,
    required this.playing,
    this.initialIndex = 0,
    this.bottomPadding = 12,
    this.loadMore,
    this.onEmpty,
  });

  @override
  State<VideoFeedView> createState() => _VideoFeedViewState();
}

class _VideoFeedViewState extends State<VideoFeedView> {
  final _repo = VideoRepository();
  final _profiles = ProfileRepository();
  late final PageController _page;
  late List<VideoItem> _items;
  late int _current;
  final Set<String> _viewed = {};
  bool _loadingMore = false;
  bool _endReached = false;
  bool _covered = false;

  @override
  void initState() {
    super.initState();
    _items = List.of(widget.items);
    _current = _items.isEmpty
        ? 0
        : widget.initialIndex.clamp(0, _items.length - 1).toInt();
    _page = PageController(initialPage: _current);
    _markViewed(_current);
  }

  @override
  void didUpdateWidget(VideoFeedView old) {
    super.didUpdateWidget(old);
    if (!old.playing && widget.playing) _markViewed(_current);
  }

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  int _index(String id) => _items.indexWhere((e) => e.id == id);

  void _markViewed(int i) {
    if (!widget.playing || i < 0 || i >= _items.length) return;
    final id = _items[i].id;
    if (_viewed.add(id)) {
      _repo.registerView(id).catchError((_) {});
    }
  }

  Future<void> _maybeLoadMore(int i) async {
    final fn = widget.loadMore;
    if (fn == null || _loadingMore || _endReached || i < _items.length - 3) {
      return;
    }
    _loadingMore = true;
    try {
      final more = await fn();
      if (!mounted) return;
      if (more.isEmpty) {
        _endReached = true;
      } else {
        final known = _items.map((e) => e.id).toSet();
        final fresh = more.where((v) => !known.contains(v.id)).toList();
        if (fresh.isEmpty) {
          _endReached = true;
        } else {
          setState(() => _items.addAll(fresh));
        }
      }
    } catch (_) {
    } finally {
      _loadingMore = false;
    }
  }

  Future<void> _toggleLike(String id) async {
    final i = _index(id);
    if (i < 0) return;
    final v = _items[i];
    final liked = !v.likedByMe;
    setState(() => _items[i] =
        v.copyWith(likedByMe: liked, likes: v.likes + (liked ? 1 : -1)));
    try {
      if (liked) {
        await _repo.like(id);
      } else {
        await _repo.unlike(id);
      }
    } catch (e) {
      if (!mounted) return;
      final j = _index(id);
      if (j >= 0) setState(() => _items[j] = v);
      showError(context, friendlyError(e));
    }
  }

  Future<void> _toggleFollow(String id) async {
    final i = _index(id);
    if (i < 0) return;
    final userId = _items[i].userId;
    final follow = !_items[i].isFollowing;
    void apply(bool value) {
      setState(() {
        for (var k = 0; k < _items.length; k++) {
          if (_items[k].userId == userId) {
            _items[k] = _items[k].copyWith(isFollowing: value);
          }
        }
      });
    }

    apply(follow);
    try {
      if (follow) {
        await _profiles.follow(userId);
      } else {
        await _profiles.unfollow(userId);
      }
    } catch (e) {
      if (!mounted) return;
      apply(!follow);
      showError(context, friendlyError(e));
    }
  }

  Future<void> _openComments(String id) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: SizedBox(
          height: MediaQuery.of(ctx).size.height * 0.65,
          child: CommentsSheet(
            videoId: id,
            onDelta: (d) {
              final i = _index(id);
              if (i < 0 || !mounted) return;
              final n = _items[i].comments + d;
              setState(() => _items[i] = _items[i].copyWith(comments: n < 0 ? 0 : n));
            },
          ),
        ),
      ),
    );
  }

  Future<void> _share(String id) async {
    final i = _index(id);
    if (i < 0) return;
    await Clipboard.setData(ClipboardData(text: _items[i].videoUrl));
    if (!mounted) return;
    showInfo(context, 'Lien de la vidéo copié.');
    setState(() => _items[i] = _items[i].copyWith(shares: _items[i].shares + 1));
    try {
      await _repo.registerShare(id);
    } catch (_) {}
  }

  Future<void> _openProfile(String userId) async {
    setState(() => _covered = true);
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => UserProfileScreen(userId: userId),
    ));
    if (mounted) setState(() => _covered = false);
  }

  Future<void> _delete(String id) async {
    final i = _index(id);
    if (i < 0) return;
    final v = _items[i];
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer cette vidéo ?'),
        content: const Text('Cette action est définitive.'),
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
      await _repo.deleteVideo(v);
      if (!mounted) return;
      setState(() {
        _items.removeWhere((e) => e.id == id);
        if (_current >= _items.length) {
          _current = _items.isEmpty ? 0 : _items.length - 1;
        }
      });
      videosChanged.value++;
      if (_items.isEmpty) widget.onEmpty?.call();
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    }
  }

  /// Suppression par l'administrateur (video d'un autre utilisateur).
  Future<void> _moderate(String id) async {
    final i = _index(id);
    if (i < 0) return;
    final v = _items[i];
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer cette vidéo ?'),
        content: Text(
            'Vidéo de @${v.username}. Suppression définitive, enregistrée dans le journal.'),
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
      final admin = AdminRepository();
      await admin.deleteContent('video', id);
      await admin.removeVideoFiles(v.videoUrl, v.coverUrl);
      if (!mounted) return;
      setState(() {
        _items.removeWhere((e) => e.id == id);
        if (_current >= _items.length) {
          _current = _items.isEmpty ? 0 : _items.length - 1;
        }
      });
      videosChanged.value++;
      if (_items.isEmpty) widget.onEmpty?.call();
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_items.isEmpty) return const SizedBox.shrink();
    return PageView.builder(
      scrollDirection: Axis.vertical,
      controller: _page,
      itemCount: _items.length,
      onPageChanged: (i) {
        setState(() => _current = i);
        _markViewed(i);
        _maybeLoadMore(i);
      },
      itemBuilder: (context, i) {
        final v = _items[i];
        return VideoPage(
          key: ValueKey(v.id),
          item: v,
          shouldLoad: (i - _current).abs() <= 1,
          playing: widget.playing && !_covered && i == _current,
          isMine: v.userId == _repo.myId,
          bottomPadding: widget.bottomPadding,
          onLike: () => _toggleLike(v.id),
          onFollow: () => _toggleFollow(v.id),
          onComments: () => _openComments(v.id),
          onShare: () => _share(v.id),
          onProfile: () => _openProfile(v.userId),
          onDelete: () => _delete(v.id),
          onReport: () => showReportSheet(context,
              targetType: 'video', targetId: v.id),
          canModerate: SessionInfo.isAdmin.value,
          onModerate: () => _moderate(v.id),
        );
      },
    );
  }
}
