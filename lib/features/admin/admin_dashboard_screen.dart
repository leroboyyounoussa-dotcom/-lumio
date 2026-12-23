import 'package:flutter/material.dart';

import '../../core/errors.dart';
import 'admin_journal_screen.dart';
import 'admin_repository.dart';
import 'admin_reports_screen.dart';
import 'admin_users_screen.dart';

/// Tableau de bord reserve a l'administrateur.
class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  final _repo = AdminRepository();
  Map<String, dynamic>? _stats;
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
      final s = await _repo.stats();
      if (!mounted) return;
      setState(() {
        _stats = s;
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

  int _n(String key) => (_stats?[key] as num?)?.toInt() ?? 0;

  Future<void> _open(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    if (mounted) _load(silent: true);
  }

  Widget _chart() {
    final cs = Theme.of(context).colorScheme;
    final raw = (_stats?['signups_7d'] as List?) ?? const [];
    final values = raw.map((e) => (e as num).toInt()).toList();
    if (values.isEmpty) return const SizedBox.shrink();
    final maxV = values.reduce((a, b) => a > b ? a : b);
    const days = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];
    final now = DateTime.now();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Inscriptions des 7 derniers jours',
              style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var i = 0; i < values.length; i++)
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('${values[i]}',
                        style: TextStyle(
                            fontSize: 12, color: cs.onSurfaceVariant)),
                    const SizedBox(height: 4),
                    Container(
                      width: 24,
                      height: maxV == 0 ? 4 : 4 + 70 * values[i] / maxV,
                      decoration: BoxDecoration(
                        color: cs.primary,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      days[now
                              .subtract(Duration(days: values.length - 1 - i))
                              .weekday -
                          1],
                      style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final pending = _n('pending_reports');
    return Scaffold(
      appBar: AppBar(title: const Text('Administration')),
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
                      padding: const EdgeInsets.all(16),
                      children: [
                        GridView.count(
                          crossAxisCount: 2,
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          childAspectRatio: 1.9,
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 10,
                          children: [
                            _StatCard(Icons.people_alt_outlined, 'Utilisateurs',
                                _n('users')),
                            _StatCard(Icons.person_add_alt_1_outlined,
                                'Nouveaux (24 h)', _n('new_users_24h')),
                            _StatCard(Icons.bolt_outlined, 'Actifs (24 h)',
                                _n('active_24h')),
                            _StatCard(Icons.block, 'Suspendus', _n('banned_users')),
                            _StatCard(Icons.play_circle_outline, 'Vidéos',
                                _n('videos')),
                            _StatCard(Icons.movie_creation_outlined,
                                'Vidéos (24 h)', _n('videos_24h')),
                            _StatCard(Icons.chat_bubble_outline, 'Commentaires',
                                _n('comments')),
                            _StatCard(Icons.favorite_border, 'Likes', _n('likes')),
                            _StatCard(Icons.forum_outlined, 'Messages',
                                _n('messages')),
                            _StatCard(Icons.mark_chat_unread_outlined,
                                'Messages (24 h)', _n('messages_24h')),
                          ],
                        ),
                        const SizedBox(height: 14),
                        _chart(),
                        const SizedBox(height: 14),
                        ListTile(
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16)),
                          tileColor: pending > 0
                              ? cs.errorContainer
                              : cs.surfaceContainerHighest,
                          leading: Badge(
                            label: Text('$pending'),
                            isLabelVisible: pending > 0,
                            child: const Icon(Icons.flag_outlined),
                          ),
                          title: const Text('Signalements',
                              style: TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text(pending > 0
                              ? '$pending en attente de traitement'
                              : 'Aucun signalement en attente'),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => _open(const AdminReportsScreen()),
                        ),
                        const SizedBox(height: 10),
                        ListTile(
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16)),
                          tileColor: cs.surfaceContainerHighest,
                          leading: const Icon(Icons.people_outline),
                          title: const Text('Utilisateurs',
                              style: TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: const Text('Rechercher, suspendre, supprimer'),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => _open(const AdminUsersScreen()),
                        ),
                        const SizedBox(height: 10),
                        ListTile(
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16)),
                          tileColor: cs.surfaceContainerHighest,
                          leading: const Icon(Icons.history),
                          title: const Text("Journal d'activité",
                              style: TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: const Text('Actions des administrateurs'),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => _open(const AdminJournalScreen()),
                        ),
                      ],
                    ),
                  ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final int value;
  const _StatCard(this.icon, this.label, this.value);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: cs.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text('$value',
              style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}
