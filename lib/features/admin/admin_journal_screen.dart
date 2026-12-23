import 'package:flutter/material.dart';

import '../../core/errors.dart';
import '../../core/format.dart';
import 'admin_repository.dart';

const _actionLabels = {
  'ban_user': 'Compte suspendu',
  'unban_user': 'Compte réactivé',
  'delete_user': 'Compte supprimé',
  'delete_video': 'Vidéo supprimée',
  'delete_comment': 'Commentaire supprimé',
  'delete_message': 'Message supprimé',
  'report_reviewed': 'Signalement examiné',
  'report_dismissed': 'Signalement ignoré',
  'report_actioned': 'Signalement traité',
};

class AdminJournalScreen extends StatefulWidget {
  const AdminJournalScreen({super.key});

  @override
  State<AdminJournalScreen> createState() => _AdminJournalScreenState();
}

class _AdminJournalScreenState extends State<AdminJournalScreen> {
  final _repo = AdminRepository();
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final r = await _repo.actions();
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

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text("Journal d'activité")),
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
                        child: Text('Aucune action enregistrée.',
                            style: TextStyle(color: cs.onSurfaceVariant)))
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView.builder(
                          itemCount: _items.length,
                          itemBuilder: (context, i) {
                            final a = _items[i];
                            final when =
                                DateTime.parse(a['created_at'] as String)
                                    .toLocal();
                            final details = (a['details'] as String?) ?? '';
                            return ListTile(
                              leading: const Icon(Icons.history),
                              title: Text(
                                  _actionLabels[a['action']] ?? '${a['action']}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700)),
                              subtitle: Text(
                                  '${details.isEmpty ? '' : '$details · '}'
                                  'par ${a['admin_name'] ?? '?'} · ${dateTimeLabel(when)}'),
                            );
                          },
                        ),
                      ),
      ),
    );
  }
}
