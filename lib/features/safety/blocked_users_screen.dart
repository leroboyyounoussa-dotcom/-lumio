import 'package:flutter/material.dart';

import '../../core/errors.dart';
import '../../core/models.dart';
import '../../core/widgets.dart';
import '../profile/profile_widgets.dart';
import 'safety_repository.dart';

class BlockedUsersScreen extends StatefulWidget {
  const BlockedUsersScreen({super.key});

  @override
  State<BlockedUsersScreen> createState() => _BlockedUsersScreenState();
}

class _BlockedUsersScreenState extends State<BlockedUsersScreen> {
  final _repo = SafetyRepository();
  List<Profile> _items = [];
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
      final list = await _repo.blockedUsers();
      if (!mounted) return;
      setState(() {
        _items = list;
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

  Future<void> _unblock(Profile p) async {
    try {
      await _repo.unblock(p.id);
      if (mounted) showInfo(context, '${p.fullName} est débloqué.');
      await _load();
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Utilisateurs bloqués')),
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
                : _items.isEmpty
                    ? Center(
                        child: Text("Vous n'avez bloqué personne.",
                            style: TextStyle(color: cs.onSurfaceVariant)),
                      )
                    : ListView(
                        children: [
                          for (final p in _items)
                            ListTile(
                              leading: UserAvatar(
                                  url: p.avatarUrl, name: p.fullName),
                              title: Text(p.fullName,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700)),
                              subtitle: Text('@${p.username}'),
                              trailing: OutlinedButton(
                                onPressed: () => _unblock(p),
                                style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(96, 38)),
                                child: const Text('Débloquer'),
                              ),
                            ),
                        ],
                      ),
      ),
    );
  }
}
