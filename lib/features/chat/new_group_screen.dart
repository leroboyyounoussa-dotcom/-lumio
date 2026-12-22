import 'package:flutter/material.dart';

import '../../core/errors.dart';
import '../../core/models.dart';
import '../../core/widgets.dart';
import '../friends/friends_repository.dart';
import '../profile/profile_widgets.dart';
import 'chat_repository.dart';
import 'chat_screen.dart';

/// Creer un groupe de discussion avec ses amis.
class NewGroupScreen extends StatefulWidget {
  const NewGroupScreen({super.key});

  @override
  State<NewGroupScreen> createState() => _NewGroupScreenState();
}

class _NewGroupScreenState extends State<NewGroupScreen> {
  final _friends = FriendsRepository();
  final _chat = ChatRepository();
  final _name = TextEditingController();
  List<Profile> _all = [];
  final Set<String> _selected = {};
  bool _loading = true;
  bool _creating = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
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

  bool get _canCreate =>
      !_creating && _name.text.trim().isNotEmpty && _selected.isNotEmpty;

  Future<void> _create() async {
    final name = _name.text.trim();
    setState(() => _creating = true);
    try {
      final cid = await _chat.createGroup(name, _selected.toList());
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(MaterialPageRoute(
        builder: (_) =>
            ChatScreen(conversationId: cid, title: name, isGroup: true),
      ));
    } catch (e) {
      if (mounted) {
        setState(() => _creating = false);
        showError(context, friendlyError(e));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Nouveau groupe')),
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
                          controller: _name,
                          maxLength: 80,
                          onChanged: (_) => setState(() {}),
                          textCapitalization: TextCapitalization.sentences,
                          decoration: const InputDecoration(
                            hintText: 'Nom du groupe',
                            counterText: '',
                            prefixIcon: Icon(Icons.group_outlined),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                              'Choisissez des amis (${_selected.length} sélectionné${_selected.length > 1 ? 's' : ''})',
                              style: TextStyle(color: cs.onSurfaceVariant)),
                        ),
                      ),
                      Expanded(
                        child: _all.isEmpty
                            ? Padding(
                                padding: const EdgeInsets.all(32),
                                child: Center(
                                  child: Text(
                                    "Vous n'avez pas encore d'amis à ajouter.",
                                    textAlign: TextAlign.center,
                                    style:
                                        TextStyle(color: cs.onSurfaceVariant),
                                  ),
                                ),
                              )
                            : ListView.builder(
                                itemCount: _all.length,
                                itemBuilder: (context, i) {
                                  final p = _all[i];
                                  return CheckboxListTile(
                                    value: _selected.contains(p.id),
                                    onChanged: (v) => setState(() {
                                      if (v == true) {
                                        _selected.add(p.id);
                                      } else {
                                        _selected.remove(p.id);
                                      }
                                    }),
                                    secondary: UserAvatar(
                                        url: p.avatarUrl, name: p.fullName),
                                    title: Text(p.fullName,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w700)),
                                    subtitle: Text('@${p.username}'),
                                  );
                                },
                              ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                        child: FilledButton(
                          onPressed: _canCreate ? _create : null,
                          child: _creating
                              ? const SizedBox(
                                  height: 22,
                                  width: 22,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2.5))
                              : const Text('Créer le groupe'),
                        ),
                      ),
                    ],
                  ),
      ),
    );
  }
}
