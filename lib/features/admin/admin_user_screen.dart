import 'package:flutter/material.dart';

import '../../core/errors.dart';
import '../../core/format.dart';
import '../../core/widgets.dart';
import '../profile/profile_repository.dart';
import '../profile/profile_widgets.dart';
import '../video/video_grid.dart';
import 'admin_repository.dart';

/// Fiche d'un utilisateur vue par l'administrateur.
class AdminUserScreen extends StatefulWidget {
  final String userId;
  const AdminUserScreen({super.key, required this.userId});

  @override
  State<AdminUserScreen> createState() => _AdminUserScreenState();
}

class _AdminUserScreenState extends State<AdminUserScreen> {
  final _repo = AdminRepository();
  Map<String, dynamic>? _u;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final u = await _repo.user(widget.userId);
      if (!mounted) return;
      setState(() {
        _u = u;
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

  DateTime? _date(String key) {
    final s = _u?[key] as String?;
    return s == null ? null : DateTime.tryParse(s)?.toLocal();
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
            style: FilledButton.styleFrom(minimumSize: const Size(100, 40)),
            child: Text(yes),
          ),
        ],
      ),
    );
    return r == true;
  }

  Future<void> _toggleBan() async {
    final u = _u!;
    final banned = u['is_banned'] == true;
    final ok = await _confirm(
      banned ? 'Réactiver ce compte ?' : 'Suspendre ce compte ?',
      banned
          ? "${u['full_name']} pourra de nouveau utiliser l'application."
          : "${u['full_name']} ne pourra plus rien publier ni envoyer, et verra un écran « Compte suspendu ».",
      banned ? 'Réactiver' : 'Suspendre',
    );
    if (!ok) return;
    setState(() => _busy = true);
    try {
      await _repo.setBan(widget.userId, !banned);
      await _load();
      if (mounted) {
        showInfo(context, banned ? 'Compte réactivé.' : 'Compte suspendu.');
      }
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteAccount() async {
    final u = _u!;
    final controller = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Supprimer définitivement ?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                  "Le compte de ${u['full_name']} et toutes ses données (vidéos, messages, commentaires) seront effacés. Cette action est irréversible.\n\nTapez SUPPRIMER pour confirmer."),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                onChanged: (_) => setLocal(() {}),
                decoration: const InputDecoration(hintText: 'SUPPRIMER'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: controller.text.trim() == 'SUPPRIMER'
                  ? () => Navigator.pop(ctx, true)
                  : null,
              style: FilledButton.styleFrom(minimumSize: const Size(100, 40)),
              child: const Text('Supprimer'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await _repo.deleteUser(widget.userId);
      if (!mounted) return;
      showInfo(context, 'Compte supprimé.');
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        showError(context, friendlyError(e));
      }
    }
  }

  Widget _row(String label, String value) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(label, style: TextStyle(color: cs.onSurfaceVariant)),
          ),
          Expanded(
              child: Text(value,
                  style: const TextStyle(fontWeight: FontWeight.w600))),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final u = _u;
    final isAdmin = u?['is_admin'] == true;
    final banned = u?['is_banned'] == true;
    final isMe = widget.userId == ProfileRepository().myId;
    return Scaffold(
      appBar: AppBar(title: const Text("Fiche utilisateur")),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null || u == null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error ?? 'Introuvable',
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
                            url: u['avatar_url'] as String?,
                            name: (u['full_name'] as String?) ?? '?',
                            radius: 44),
                      ),
                      const SizedBox(height: 10),
                      Text((u['full_name'] as String?) ?? '',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              fontSize: 20, fontWeight: FontWeight.w800)),
                      Text('@${u['username']}',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: cs.onSurfaceVariant)),
                      if (banned || isAdmin)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            banned ? 'COMPTE SUSPENDU' : 'ADMINISTRATEUR',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: banned ? cs.error : cs.primary),
                          ),
                        ),
                      const SizedBox(height: 16),
                      _row('E-mail', (u['email'] as String?) ?? '—'),
                      _row('Téléphone', (u['phone'] as String?) ?? '—'),
                      _row('Inscrit le',
                          _date('created_at') == null
                              ? '—'
                              : dateTimeLabel(_date('created_at')!)),
                      _row('Dernière activité',
                          _date('last_seen') == null
                              ? '—'
                              : dateTimeLabel(_date('last_seen')!)),
                      _row('Vidéos', '${u['videos_count']}'),
                      _row('Abonnés', '${u['followers_count']}'),
                      _row('Abonnements', '${u['following_count']}'),
                      if (((u['bio'] as String?) ?? '').isNotEmpty)
                        _row('Bio', u['bio'] as String),
                      const SizedBox(height: 16),
                      if (!isAdmin && !isMe) ...[
                        FilledButton.icon(
                          onPressed: _busy ? null : _toggleBan,
                          icon: Icon(banned ? Icons.lock_open : Icons.block),
                          label: Text(banned
                              ? 'Réactiver le compte'
                              : 'Suspendre le compte'),
                          style: banned
                              ? null
                              : FilledButton.styleFrom(
                                  backgroundColor: cs.error,
                                  foregroundColor: cs.onError),
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: _busy ? null : _deleteAccount,
                          icon: Icon(Icons.delete_forever, color: cs.error),
                          label: Text('Supprimer le compte',
                              style: TextStyle(color: cs.error)),
                          style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(50),
                              side: BorderSide(color: cs.error)),
                        ),
                      ],
                      const SizedBox(height: 20),
                      const Text('Vidéos publiées',
                          style: TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 8),
                      VideoGrid(userId: widget.userId),
                    ],
                  ),
      ),
    );
  }
}
