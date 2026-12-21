import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/errors.dart';
import '../../core/models.dart';
import '../../core/widgets.dart';
import '../profile/profile_repository.dart';
import '../profile/profile_widgets.dart';
import '../profile/user_profile_screen.dart';

/// Onglet Abonnements : recherche d'utilisateurs, createurs suivis, suggestions.
class FollowingPage extends StatefulWidget {
  const FollowingPage({super.key});

  @override
  State<FollowingPage> createState() => _FollowingPageState();
}

class _FollowingPageState extends State<FollowingPage> {
  final _repo = ProfileRepository();
  final _searchCtrl = TextEditingController();
  Timer? _debounce;

  bool _loading = true;
  bool _searching = false;
  String? _error;
  String _query = '';
  Set<String> _ids = {};
  List<Profile> _following = [];
  List<Profile> _suggestions = [];
  List<Profile> _results = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final ids = await _repo.followingIds();
      final following = await _repo.profilesByIds(ids.toList());
      final suggestions = await _repo.suggestions();
      if (!mounted) return;
      setState(() {
        _ids = ids;
        _following = following;
        _suggestions = suggestions.where((p) => !ids.contains(p.id)).toList();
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

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    final q = value.trim();
    if (q.isEmpty) {
      setState(() {
        _query = '';
        _results = [];
        _searching = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () => _runSearch(q));
  }

  Future<void> _runSearch(String q) async {
    setState(() {
      _query = q;
      _searching = true;
    });
    try {
      final r = await _repo.search(q);
      if (!mounted || _query != q) return;
      setState(() {
        _results = r;
        _searching = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _searching = false);
      showError(context, friendlyError(e));
    }
  }

  Future<void> _toggle(Profile p) async {
    try {
      if (_ids.contains(p.id)) {
        await _repo.unfollow(p.id);
      } else {
        await _repo.follow(p.id);
      }
      await _load(silent: true);
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    }
  }

  Future<void> _open(Profile p) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => UserProfileScreen(userId: p.id),
    ));
    if (mounted) _load(silent: true);
  }

  Widget _tile(Profile p) => UserTile(
        profile: p,
        isFollowing: _ids.contains(p.id),
        onTap: () => _open(p),
        onToggleFollow: () => _toggle(p),
      );

  Widget _header(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
        child: Text(text,
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.w800)),
      );

  Widget _hint(String text) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Text(text,
            style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant)),
      );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: TextField(
              controller: _searchCtrl,
              onChanged: _onQueryChanged,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Rechercher un utilisateur',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _query.isEmpty && _searchCtrl.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _searchCtrl.clear();
                          _onQueryChanged('');
                        },
                      ),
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
                    : RefreshIndicator(
                        onRefresh: () => _load(silent: true),
                        child: ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: _query.isNotEmpty
                              ? [
                                  _header('Résultats'),
                                  if (_searching)
                                    const Padding(
                                      padding: EdgeInsets.all(24),
                                      child: Center(
                                          child: CircularProgressIndicator()),
                                    )
                                  else if (_results.isEmpty)
                                    _hint('Aucun utilisateur trouvé.')
                                  else
                                    ..._results.map(_tile),
                                ]
                              : [
                                  _header('Vos abonnements'),
                                  if (_following.isEmpty)
                                    _hint('Vous ne suivez encore personne.')
                                  else
                                    ..._following.map(_tile),
                                  _header('Suggestions'),
                                  if (_suggestions.isEmpty)
                                    _hint('Aucune suggestion pour le moment.')
                                  else
                                    ..._suggestions.map(_tile),
                                ],
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}
