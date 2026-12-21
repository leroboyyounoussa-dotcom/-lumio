import 'package:flutter/material.dart';

import '../../core/errors.dart';
import '../../core/widgets.dart';
import '../profile/profile_widgets.dart';
import '../profile/user_profile_screen.dart';
import 'friends_repository.dart';

class FriendRequestsScreen extends StatefulWidget {
  const FriendRequestsScreen({super.key});

  @override
  State<FriendRequestsScreen> createState() => _FriendRequestsScreenState();
}

class _FriendRequestsScreenState extends State<FriendRequestsScreen> {
  final _repo = FriendsRepository();
  List<FriendRequest> _items = [];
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
      final r = await _repo.requests();
      if (!mounted) return;
      setState(() {
        _items = r;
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

  Future<void> _act(Future<void> Function() action, String done) async {
    try {
      await action();
      if (mounted) showInfo(context, done);
      await _load(silent: true);
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    }
  }

  Widget _header(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
        child: Text(text,
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.w800)),
      );

  Widget _tile(FriendRequest r) {
    final p = r.profile;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      onTap: () => Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => UserProfileScreen(userId: p.id))),
      leading: UserAvatar(url: p.avatarUrl, name: p.fullName),
      title: Text(p.fullName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text('@${p.username}'),
      trailing: r.incoming
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                FilledButton(
                  onPressed: () => _act(
                      () => _repo.respond(r.id, true), 'Vous êtes amis !'),
                  style: FilledButton.styleFrom(
                      minimumSize: const Size(88, 38),
                      textStyle: const TextStyle(fontSize: 14)),
                  child: const Text('Accepter'),
                ),
                IconButton(
                  tooltip: 'Refuser',
                  onPressed: () => _act(
                      () => _repo.respond(r.id, false), 'Demande refusée.'),
                  icon: const Icon(Icons.close),
                ),
              ],
            )
          : OutlinedButton(
              onPressed: () =>
                  _act(() => _repo.remove(r.id), 'Demande annulée.'),
              style: OutlinedButton.styleFrom(minimumSize: const Size(88, 38)),
              child: const Text('Annuler'),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final incoming = _items.where((r) => r.incoming).toList();
    final outgoing = _items.where((r) => !r.incoming).toList();
    return Scaffold(
      appBar: AppBar(title: const Text("Demandes d'amis")),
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
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        _header('Reçues'),
                        if (incoming.isEmpty)
                          Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text('Aucune demande reçue.',
                                style: TextStyle(color: cs.onSurfaceVariant)),
                          )
                        else
                          ...incoming.map(_tile),
                        _header('Envoyées'),
                        if (outgoing.isEmpty)
                          Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text('Aucune demande en attente.',
                                style: TextStyle(color: cs.onSurfaceVariant)),
                          )
                        else
                          ...outgoing.map(_tile),
                      ],
                    ),
                  ),
      ),
    );
  }
}
