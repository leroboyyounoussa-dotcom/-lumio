import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/errors.dart';
import '../profile/profile_widgets.dart';
import 'admin_repository.dart';
import 'admin_user_screen.dart';

class AdminUsersScreen extends StatefulWidget {
  const AdminUsersScreen({super.key});

  @override
  State<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<AdminUsersScreen> {
  final _repo = AdminRepository();
  final _search = TextEditingController();
  Timer? _debounce;
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  bool _more = false;
  String? _error;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool append = false}) async {
    if (!append) setState(() => _loading = true);
    try {
      final r = await _repo.users(
        search: _query.isEmpty ? null : _query,
        offset: append ? _items.length : 0,
      );
      if (!mounted) return;
      setState(() {
        _items = append ? [..._items, ...r] : r;
        _more = r.length >= 30;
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

  void _onChanged(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      _query = v.trim();
      _load();
    });
  }

  Future<void> _open(String id) async {
    await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => AdminUserScreen(userId: id)));
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Utilisateurs')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: TextField(
                controller: _search,
                onChanged: _onChanged,
                decoration: const InputDecoration(
                  hintText: 'Nom, identifiant, e-mail ou téléphone',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(_error!, style: TextStyle(color: cs.error)),
                              TextButton(
                                  onPressed: _load,
                                  child: const Text('Réessayer')),
                            ],
                          ),
                        )
                      : _items.isEmpty
                          ? Center(
                              child: Text('Aucun utilisateur trouvé.',
                                  style: TextStyle(color: cs.onSurfaceVariant)))
                          : ListView(
                              children: [
                                for (final u in _items)
                                  ListTile(
                                    onTap: () => _open(u['id'] as String),
                                    leading: UserAvatar(
                                        url: u['avatar_url'] as String?,
                                        name: (u['full_name'] as String?) ?? '?'),
                                    title: Text((u['full_name'] as String?) ?? '',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w700)),
                                    subtitle: Text(
                                        '@${u['username']} · ${u['email'] ?? ''}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis),
                                    trailing: u['is_banned'] == true
                                        ? Text('Suspendu',
                                            style: TextStyle(
                                                color: cs.error,
                                                fontWeight: FontWeight.w700))
                                        : (u['is_admin'] == true
                                            ? Text('Admin',
                                                style: TextStyle(
                                                    color: cs.primary,
                                                    fontWeight: FontWeight.w700))
                                            : null),
                                  ),
                                if (_more)
                                  Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: OutlinedButton(
                                      onPressed: () => _load(append: true),
                                      child: const Text('Charger plus'),
                                    ),
                                  ),
                              ],
                            ),
            ),
          ],
        ),
      ),
    );
  }
}
