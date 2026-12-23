import 'package:flutter/material.dart';

import '../../core/errors.dart';
import '../../core/format.dart';
import 'admin_report_screen.dart';
import 'admin_repository.dart';

const reportTypeLabels = {
  'video': 'Vidéo',
  'comment': 'Commentaire',
  'user': 'Utilisateur',
  'message': 'Message',
};

const reportStatusLabels = {
  'pending': 'En attente',
  'reviewed': 'Examiné',
  'dismissed': 'Ignoré',
  'actioned': 'Traité',
};

IconData reportIcon(String type) {
  switch (type) {
    case 'video':
      return Icons.play_circle_outline;
    case 'comment':
      return Icons.chat_bubble_outline;
    case 'user':
      return Icons.person_outline;
    default:
      return Icons.forum_outlined;
  }
}

class AdminReportsScreen extends StatefulWidget {
  const AdminReportsScreen({super.key});

  @override
  State<AdminReportsScreen> createState() => _AdminReportsScreenState();
}

class _AdminReportsScreenState extends State<AdminReportsScreen> {
  final _repo = AdminRepository();
  List<Map<String, dynamic>> _all = [];
  String _filter = 'pending'; // pending, done, all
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
      final r = await _repo.reports();
      if (!mounted) return;
      setState(() {
        _all = r;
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

  List<Map<String, dynamic>> get _shown {
    switch (_filter) {
      case 'pending':
        return _all.where((r) => r['status'] == 'pending').toList();
      case 'done':
        return _all.where((r) => r['status'] != 'pending').toList();
      default:
        return _all;
    }
  }

  Future<void> _open(Map<String, dynamic> r) async {
    await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => AdminReportScreen(report: r)));
    if (mounted) _load(silent: true);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final shown = _shown;
    return Scaffold(
      appBar: AppBar(title: const Text('Signalements')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'pending', label: Text('En attente')),
                  ButtonSegment(value: 'done', label: Text('Traités')),
                  ButtonSegment(value: 'all', label: Text('Tous')),
                ],
                selected: {_filter},
                onSelectionChanged: (s) => setState(() => _filter = s.first),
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
                          child: shown.isEmpty
                              ? ListView(
                                  physics: const AlwaysScrollableScrollPhysics(),
                                  children: [
                                    const SizedBox(height: 80),
                                    Center(
                                      child: Text('Aucun signalement ici.',
                                          style: TextStyle(
                                              color: cs.onSurfaceVariant)),
                                    ),
                                  ],
                                )
                              : ListView.builder(
                                  physics: const AlwaysScrollableScrollPhysics(),
                                  itemCount: shown.length,
                                  itemBuilder: (context, i) {
                                    final r = shown[i];
                                    final type = r['target_type'] as String;
                                    final target =
                                        Map<String, dynamic>.from(r['target'] as Map);
                                    final created =
                                        DateTime.parse(r['created_at'] as String)
                                            .toLocal();
                                    final pending = r['status'] == 'pending';
                                    final text = (target['text'] as String?) ?? '';
                                    return ListTile(
                                      onTap: () => _open(r),
                                      leading: CircleAvatar(
                                        backgroundColor: pending
                                            ? cs.errorContainer
                                            : cs.surfaceContainerHighest,
                                        child: Icon(reportIcon(type),
                                            color: pending
                                                ? cs.onErrorContainer
                                                : cs.onSurfaceVariant),
                                      ),
                                      title: Text(
                                          '${reportTypeLabels[type] ?? type} · ${r['reason']}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w700)),
                                      subtitle: Text(
                                        '${target['missing'] == true ? 'Contenu déjà supprimé' : (text.isEmpty ? '@${target['username'] ?? ''}' : text)}\n'
                                        'Par ${r['reporter_name'] ?? '?'} · ${timeAgo(created)}',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      isThreeLine: true,
                                      trailing: Text(
                                        reportStatusLabels[r['status']] ?? '',
                                        style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: pending
                                                ? cs.error
                                                : cs.onSurfaceVariant),
                                      ),
                                    );
                                  },
                                ),
                        ),
            ),
          ],
        ),
      ),
    );
  }
}
