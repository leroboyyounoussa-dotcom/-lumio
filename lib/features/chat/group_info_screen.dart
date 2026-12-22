import 'package:flutter/material.dart';

import '../../core/errors.dart';
import '../../core/models.dart';
import '../../core/widgets.dart';
import '../friends/friends_repository.dart';
import '../profile/profile_repository.dart';
import '../profile/profile_widgets.dart';
import '../profile/user_profile_screen.dart';
import 'chat_repository.dart';

/// Infos du groupe : membres, ajout d'amis (admin), quitter le groupe.
class GroupInfoScreen extends StatefulWidget {
  final String conversationId;
  final String title;

  const GroupInfoScreen({
    super.key,
    required this.conversationId,
    required this.title,
  });

  @override
  State<GroupInfoScreen> createState() => _GroupInfoScreenState();
}

class _GroupInfoScreenState extends State<GroupInfoScreen> {
  final _chat = ChatRepository();
  final _profiles = ProfileRepository();
  final _friends = FriendsRepository();
  List<Profile> _members = [];
  Set<String> _admins = {};
  bool _loading = true;
  String? _error;

  bool get _iAmAdmin => _admins.contains(_chat.myId);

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
      final rows = await _chat.memberRows(widget.conversationId);
      final ids = rows.map<String>((r) => r['user_id'] as String).toList();
      final admins = rows
          .where((r) => r['role'] == 'admin')
          .map<String>((r) => r['user_id'] as String)
          .toSet();
      final list = await _profiles.profilesByIds(ids);
      if (!mounted) return;
      setState(() {
        _members = list;
        _admins = admins;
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

  Future<void> _addMembers() async {
    try {
      final friends = await _friends.friends();
      final current = _members.map((m) => m.id).toSet();
      final candidates = friends.where((f) => !current.contains(f.id)).toList();
      if (!mounted) return;
      if (candidates.isEmpty) {
        showInfo(context, 'Tous vos amis sont déjà dans ce groupe.');
        return;
      }
      final picked = await showModalBottomSheet<List<String>>(
        context: context,
        isScrollControlled: true,
        builder: (ctx) => _AddMembersSheet(candidates: candidates),
      );
      if (picked == null || picked.isEmpty) return;
      await _chat.addMembers(widget.conversationId, picked);
      if (mounted) showInfo(context, 'Membres ajoutés.');
      await _load();
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    }
  }

  Future<void> _leave() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Quitter le groupe ?'),
        content: const Text('Vous ne recevrez plus les messages de ce groupe.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(minimumSize: const Size(90, 40)),
            child: const Text('Quitter'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _chat.leaveGroup(widget.conversationId);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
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
                : ListView(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                        child: Text('${_members.length} membres',
                            style: const TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w800)),
                      ),
                      if (_iAmAdmin)
                        ListTile(
                          leading: CircleAvatar(
                            backgroundColor: cs.primaryContainer,
                            child: Icon(Icons.person_add_alt_1,
                                color: cs.onPrimaryContainer),
                          ),
                          title: const Text('Ajouter des membres'),
                          onTap: _addMembers,
                        ),
                      for (final p in _members)
                        ListTile(
                          onTap: p.id == _chat.myId
                              ? null
                              : () => Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          UserProfileScreen(userId: p.id),
                                    ),
                                  ),
                          leading:
                              UserAvatar(url: p.avatarUrl, name: p.fullName),
                          title: Text(
                              p.id == _chat.myId ? '${p.fullName} (vous)' : p.fullName,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text('@${p.username}'),
                          trailing: _admins.contains(p.id)
                              ? Text('Admin',
                                  style: TextStyle(
                                      color: cs.primary,
                                      fontWeight: FontWeight.w700))
                              : null,
                        ),
                      const Divider(height: 32),
                      ListTile(
                        leading: Icon(Icons.logout, color: cs.error),
                        title: Text('Quitter le groupe',
                            style: TextStyle(color: cs.error)),
                        onTap: _leave,
                      ),
                    ],
                  ),
      ),
    );
  }
}

class _AddMembersSheet extends StatefulWidget {
  final List<Profile> candidates;
  const _AddMembersSheet({required this.candidates});

  @override
  State<_AddMembersSheet> createState() => _AddMembersSheetState();
}

class _AddMembersSheetState extends State<_AddMembersSheet> {
  final Set<String> _selected = {};

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.6,
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter des amis',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ),
            Expanded(
              child: ListView(
                children: [
                  for (final p in widget.candidates)
                    CheckboxListTile(
                      value: _selected.contains(p.id),
                      onChanged: (v) => setState(() {
                        if (v == true) {
                          _selected.add(p.id);
                        } else {
                          _selected.remove(p.id);
                        }
                      }),
                      secondary:
                          UserAvatar(url: p.avatarUrl, name: p.fullName),
                      title: Text(p.fullName),
                      subtitle: Text('@${p.username}'),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: FilledButton(
                onPressed: _selected.isEmpty
                    ? null
                    : () => Navigator.of(context).pop(_selected.toList()),
                child: const Text('Ajouter'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
