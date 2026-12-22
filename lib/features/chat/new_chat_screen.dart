import 'package:flutter/material.dart';

import '../../core/errors.dart';
import '../../core/models.dart';
import '../../core/widgets.dart';
import '../friends/friends_repository.dart';
import '../profile/profile_widgets.dart';
import 'chat_repository.dart';
import 'chat_screen.dart';
import 'new_group_screen.dart';

/// Choisir un ami pour demarrer une discussion.
class NewChatScreen extends StatefulWidget {
  const NewChatScreen({super.key});

  @override
  State<NewChatScreen> createState() => _NewChatScreenState();
}

class _NewChatScreenState extends State<NewChatScreen> {
  final _friends = FriendsRepository();
  final _chat = ChatRepository();
  List<Profile> _all = [];
  String _filter = '';
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final f = await _friends.friends();
      if (!mounted) return;
      setState(() {
        _all = f;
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

  Future<void> _open(Profile p) async {
    try {
      final cid = await _chat.openDm(p.id);
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(MaterialPageRoute(
        builder: (_) => ChatScreen(
          conversationId: cid,
          title: p.fullName,
          avatarUrl: p.avatarUrl,
          otherUserId: p.id,
        ),
      ));
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final q = _filter.trim().toLowerCase();
    final shown = q.isEmpty
        ? _all
        : _all
            .where((p) =>
                p.fullName.toLowerCase().contains(q) ||
                p.username.toLowerCase().contains(q))
            .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Nouvelle discussion')),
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
                : Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                        child: TextField(
                          onChanged: (v) => setState(() => _filter = v),
                          decoration: const InputDecoration(
                            hintText: 'Rechercher un ami',
                            prefixIcon: Icon(Icons.search),
                          ),
                        ),
                      ),
                      ListTile(
                        leading: CircleAvatar(
                          backgroundColor: cs.primaryContainer,
                          child: Icon(Icons.group_add,
                              color: cs.onPrimaryContainer),
                        ),
                        title: const Text('Nouveau groupe',
                            style: TextStyle(fontWeight: FontWeight.w700)),
                        onTap: () => Navigator.of(context).pushReplacement(
                          MaterialPageRoute(
                              builder: (_) => const NewGroupScreen()),
                        ),
                      ),
                      Expanded(
                        child: shown.isEmpty
                            ? Padding(
                                padding: const EdgeInsets.all(32),
                                child: Center(
                                  child: Text(
                                    _all.isEmpty
                                        ? "Vous n'avez pas encore d'amis.\nCherchez des utilisateurs dans l'onglet Abonnements et envoyez-leur une demande."
                                        : 'Aucun ami trouvé.',
                                    textAlign: TextAlign.center,
                                    style:
                                        TextStyle(color: cs.onSurfaceVariant),
                                  ),
                                ),
                              )
                            : ListView.builder(
                                itemCount: shown.length,
                                itemBuilder: (context, i) {
                                  final p = shown[i];
                                  return ListTile(
                                    onTap: () => _open(p),
                                    leading: UserAvatar(
                                        url: p.avatarUrl, name: p.fullName),
                                    title: Text(p.fullName,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w700)),
                                    subtitle: Text('@${p.username}'),
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
      ),
    );
  }
}
