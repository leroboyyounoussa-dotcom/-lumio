import 'package:flutter/material.dart';

import '../../core/errors.dart';
import '../../core/models.dart';
import '../../core/widgets.dart';
import '../chat/chat_repository.dart';
import '../chat/chat_screen.dart';
import '../friends/friends_repository.dart';
import '../safety/report_sheet.dart';
import '../safety/safety_repository.dart';
import '../video/video_grid.dart';
import 'profile_repository.dart';
import 'profile_widgets.dart';

/// Profil d'un autre utilisateur : suivre, demande d'ami, message.
class UserProfileScreen extends StatefulWidget {
  final String userId;
  const UserProfileScreen({super.key, required this.userId});

  @override
  State<UserProfileScreen> createState() => _UserProfileScreenState();
}

class _UserProfileScreenState extends State<UserProfileScreen> {
  final _repo = ProfileRepository();
  final _friends = FriendsRepository();
  final _chat = ChatRepository();
  final _safety = SafetyRepository();
  Profile? _profile;
  bool _following = false;
  bool _blocked = false;
  FriendInfo _friend = const FriendInfo(FriendStatus.none, null);
  bool _loading = true;
  bool _busy = false;
  String? _error;

  bool get _isMe => widget.userId == _repo.myId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _fetch() async {
    final p = await _repo.getProfile(widget.userId);
    final f = _isMe ? false : await _repo.isFollowing(widget.userId);
    final fr = _isMe
        ? const FriendInfo(FriendStatus.none, null)
        : await _friends.status(widget.userId);
    final b = _isMe ? false : await _safety.isBlocked(widget.userId);
    if (!mounted) return;
    setState(() {
      _profile = p;
      _following = f;
      _friend = fr;
      _blocked = b;
    });
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await _fetch();
      if (mounted) setState(() => _loading = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyError(e);
        _loading = false;
      });
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
      await _fetch();
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirm(String title, String body, String yes) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(minimumSize: const Size(90, 40)),
            child: Text(yes),
          ),
        ],
      ),
    );
    return r == true;
  }

  Future<void> _toggleFollow() => _run(() async {
        if (_following) {
          await _repo.unfollow(widget.userId);
        } else {
          await _repo.follow(widget.userId);
        }
      });

  Future<void> _sendRequest() => _run(() async {
        final r = await _friends.sendRequest(widget.userId);
        if (mounted && r == 'accepted') {
          showInfo(context, 'Vous êtes maintenant amis !');
        } else if (mounted && r == 'sent') {
          showInfo(context, "Demande d'ami envoyée.");
        }
      });

  Future<void> _removeFriendship(String successMessage) => _run(() async {
        await _friends.remove(_friend.friendshipId!);
        if (mounted) showInfo(context, successMessage);
      });

  Future<void> _openChat() async {
    final p = _profile;
    if (p == null) return;
    setState(() => _busy = true);
    try {
      final cid = await _chat.openDm(p.id);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ChatScreen(
          conversationId: cid,
          title: p.fullName,
          avatarUrl: p.avatarUrl,
          otherUserId: p.id,
        ),
      ));
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _onMenu(String value) async {
    if (value == 'report') {
      await showReportSheet(context,
          targetType: 'user', targetId: widget.userId);
      return;
    }
    if (_blocked) {
      await _run(() async {
        await _safety.unblock(widget.userId);
        if (mounted) showInfo(context, 'Utilisateur débloqué.');
      });
      return;
    }
    final name = _profile?.fullName ?? 'cet utilisateur';
    final ok = await _confirm(
      'Bloquer $name ?',
      'Cette personne ne pourra plus vous écrire ni vous envoyer de demande. '
          'Vous ne serez plus amis ni abonnés.',
      'Bloquer',
    );
    if (!ok) return;
    await _run(() async {
      await _safety.block(widget.userId);
      if (mounted) showInfo(context, 'Utilisateur bloqué.');
    });
  }

  Widget _friendButton(Profile p) {
    final shape =
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
    final outlined = OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(50), shape: shape);
    switch (_friend.status) {
      case FriendStatus.none:
        return FilledButton.icon(
          onPressed: _busy ? null : _sendRequest,
          icon: const Icon(Icons.person_add_alt_1),
          label: const Text('Ajouter en ami'),
        );
      case FriendStatus.requestSent:
        return OutlinedButton(
          onPressed: _busy ? null : () => _removeFriendship('Demande annulée.'),
          style: outlined,
          child: const Text('Annuler la demande'),
        );
      case FriendStatus.requestReceived:
        return FilledButton.icon(
          onPressed: _busy
              ? null
              : () => _run(() async {
                    await _friends.respond(_friend.friendshipId!, true);
                    if (mounted) showInfo(context, 'Vous êtes amis !');
                  }),
          icon: const Icon(Icons.check),
          label: const Text('Accepter la demande'),
        );
      case FriendStatus.friends:
        return OutlinedButton.icon(
          onPressed: _busy
              ? null
              : () async {
                  final ok = await _confirm(
                    'Retirer cet ami ?',
                    '${p.fullName} ne pourra plus discuter avec vous.',
                    'Retirer',
                  );
                  if (ok) await _removeFriendship('Ami retiré.');
                },
          icon: const Icon(Icons.check_circle_outline),
          label: const Text('Amis'),
          style: outlined,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final p = _profile;
    final outlinedShape =
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
    return Scaffold(
      appBar: AppBar(
        title: Text(p != null ? '@${p.username}' : 'Profil'),
        actions: [
          if (!_isMe && p != null)
            PopupMenuButton<String>(
              onSelected: _onMenu,
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'report', child: Text('Signaler')),
                PopupMenuItem(
                  value: 'block',
                  child: Text(_blocked ? 'Débloquer' : 'Bloquer'),
                ),
              ],
            ),
        ],
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null || p == null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error ?? 'Profil introuvable',
                            style: TextStyle(color: cs.error)),
                        TextButton(
                            onPressed: _load, child: const Text('Réessayer')),
                      ],
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      Center(
                        child: UserAvatar(
                            url: p.avatarUrl, name: p.fullName, radius: 48),
                      ),
                      const SizedBox(height: 12),
                      Text(p.fullName,
                          textAlign: TextAlign.center,
                          style: Theme.of(context)
                              .textTheme
                              .titleLarge
                              ?.copyWith(fontWeight: FontWeight.w800)),
                      Text('@${p.username}',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: cs.onSurfaceVariant)),
                      if (p.bio.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text(p.bio, textAlign: TextAlign.center),
                      ],
                      const SizedBox(height: 18),
                      StatsRow(profile: p),
                      const SizedBox(height: 20),
                      if (!_isMe && _blocked) ...[
                        Text('Vous avez bloqué cet utilisateur.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: cs.onSurfaceVariant)),
                        const SizedBox(height: 10),
                        OutlinedButton(
                          onPressed: _busy ? null : () => _onMenu('block'),
                          style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(50),
                              shape: outlinedShape),
                          child: const Text('Débloquer'),
                        ),
                      ] else if (!_isMe) ...[
                        Row(
                          children: [
                            Expanded(
                              child: _following
                                  ? OutlinedButton(
                                      onPressed: _busy ? null : _toggleFollow,
                                      style: OutlinedButton.styleFrom(
                                          minimumSize:
                                              const Size.fromHeight(50),
                                          shape: outlinedShape),
                                      child: const Text('Suivi'),
                                    )
                                  : FilledButton(
                                      onPressed: _busy ? null : _toggleFollow,
                                      child: const Text('Suivre'),
                                    ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(child: _friendButton(p)),
                          ],
                        ),
                        if (_friend.status == FriendStatus.requestReceived) ...[
                          const SizedBox(height: 10),
                          OutlinedButton(
                            onPressed: _busy
                                ? null
                                : () => _removeFriendship('Demande refusée.'),
                            style: OutlinedButton.styleFrom(
                                minimumSize: const Size.fromHeight(46),
                                shape: outlinedShape),
                            child: const Text('Refuser'),
                          ),
                        ],
                        const SizedBox(height: 10),
                        if (_friend.status == FriendStatus.friends)
                          FilledButton.icon(
                            onPressed: _busy ? null : _openChat,
                            icon: const Icon(Icons.chat_bubble_outline),
                            label: const Text('Envoyer un message'),
                          )
                        else
                          Text(
                            'Devenez amis pour pouvoir discuter.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: cs.onSurfaceVariant),
                          ),
                      ],
                      const SizedBox(height: 24),
                      VideoGrid(userId: p.id),
                    ],
                  ),
      ),
    );
  }
}
