import 'package:flutter/material.dart';

import '../../core/errors.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../../core/widgets.dart';
import '../friends/friend_requests_screen.dart';
import '../profile/profile_widgets.dart';
import '../profile/user_profile_screen.dart';
import '../video/video_viewer_screen.dart';
import 'notifications_repository.dart';

String notificationText(String type) {
  switch (type) {
    case 'follow':
      return 'a commencé à vous suivre';
    case 'like':
      return 'a aimé votre vidéo';
    case 'comment':
      return 'a commenté votre vidéo';
    case 'reply':
      return 'a répondu à votre commentaire';
    case 'following_post':
      return 'a publié une nouvelle vidéo';
    case 'friend_request':
      return "vous a envoyé une demande d'ami";
    case 'friend_accepted':
      return "a accepté votre demande d'ami";
    default:
      return 'a une nouvelle activité';
  }
}

IconData notificationIcon(String type) {
  switch (type) {
    case 'follow':
      return Icons.person_add_alt_1;
    case 'like':
      return Icons.favorite;
    case 'comment':
    case 'reply':
      return Icons.chat_bubble;
    case 'following_post':
      return Icons.play_circle_fill;
    case 'friend_request':
    case 'friend_accepted':
      return Icons.group;
    default:
      return Icons.notifications;
  }
}

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final _repo = NotificationsRepository();
  List<Map<String, dynamic>> _items = [];
  Map<String, Profile> _actors = {};
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      final r = await _repo.load();
      if (!mounted) return;
      setState(() {
        _items = r.items;
        _actors = r.actors;
        _error = null;
        _loading = false;
      });
      // les non lues restent en surbrillance ici, mais le badge repart a zero
      if (_items.any((n) => n['is_read'] != true)) {
        _repo.markAllRead().catchError((_) {});
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyError(e);
        _loading = false;
      });
    }
  }

  Future<void> _open(Map<String, dynamic> n) async {
    final type = n['type'] as String;
    final actorId = n['actor_id'] as String?;
    final videoId = n['video_id'] as String?;
    try {
      if (type == 'friend_request') {
        await Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const FriendRequestsScreen()));
      } else if (videoId != null) {
        final v = await _repo.videoById(videoId);
        if (!mounted) return;
        if (v == null) {
          showInfo(context, "Cette vidéo n'existe plus.");
          return;
        }
        await Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => VideoViewerScreen(items: [v], initialIndex: 0),
        ));
      } else if (actorId != null) {
        await Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => UserProfileScreen(userId: actorId),
        ));
      }
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!, style: TextStyle(color: cs.error)),
                        TextButton(
                            onPressed: _load, child: const Text('Réessayer')),
                      ],
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: () => _load(silent: true),
                    child: _items.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: [
                              const SizedBox(height: 100),
                              Icon(Icons.notifications_none,
                                  size: 56, color: cs.primary),
                              const SizedBox(height: 12),
                              Center(
                                child: Text('Aucune notification pour le moment.',
                                    style: TextStyle(color: cs.onSurfaceVariant)),
                              ),
                            ],
                          )
                        : ListView.builder(
                            physics: const AlwaysScrollableScrollPhysics(),
                            itemCount: _items.length,
                            itemBuilder: (context, i) {
                              final n = _items[i];
                              final type = n['type'] as String;
                              final actor = _actors[n['actor_id']];
                              final unread = n['is_read'] != true;
                              final when =
                                  DateTime.parse(n['created_at'] as String)
                                      .toLocal();
                              return Container(
                                color: unread
                                    ? cs.primaryContainer.withValues(alpha: 0.3)
                                    : null,
                                child: ListTile(
                                  onTap: () => _open(n),
                                  leading: Stack(
                                    clipBehavior: Clip.none,
                                    children: [
                                      UserAvatar(
                                          url: actor?.avatarUrl,
                                          name: actor?.fullName ?? '?',
                                          radius: 24),
                                      Positioned(
                                        right: -4,
                                        bottom: -4,
                                        child: Container(
                                          padding: const EdgeInsets.all(3),
                                          decoration: BoxDecoration(
                                            color: cs.primary,
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                                color: Theme.of(context)
                                                    .scaffoldBackgroundColor,
                                                width: 2),
                                          ),
                                          child: Icon(notificationIcon(type),
                                              size: 11, color: cs.onPrimary),
                                        ),
                                      ),
                                    ],
                                  ),
                                  title: Text.rich(
                                    TextSpan(
                                      children: [
                                        TextSpan(
                                          text: actor?.fullName ?? 'Quelqu\'un',
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w800),
                                        ),
                                        TextSpan(
                                            text: ' ${notificationText(type)}'),
                                      ],
                                    ),
                                  ),
                                  subtitle: Text(timeAgo(when)),
                                ),
                              );
                            },
                          ),
                  ),
      ),
    );
  }
}
