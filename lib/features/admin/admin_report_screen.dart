import 'package:flutter/material.dart';

import '../../core/errors.dart';
import '../../core/format.dart';
import '../../core/widgets.dart';
import '../chat/media_viewers.dart';
import 'admin_repository.dart';
import 'admin_reports_screen.dart';
import 'admin_user_screen.dart';

/// Detail d'un signalement : contenu signale + actions de moderation.
class AdminReportScreen extends StatefulWidget {
  final Map<String, dynamic> report;
  const AdminReportScreen({super.key, required this.report});

  @override
  State<AdminReportScreen> createState() => _AdminReportScreenState();
}

class _AdminReportScreenState extends State<AdminReportScreen> {
  final _repo = AdminRepository();
  late Map<String, dynamic> _target;
  late String _status;
  bool _busy = false;

  String get _reportId => widget.report['id'] as String;
  String get _type => widget.report['target_type'] as String;
  bool get _missing => _target['missing'] == true;
  String? get _authorId => _target['author_id'] as String?;
  bool get _authorBanned => _target['author_banned'] == true;

  @override
  void initState() {
    super.initState();
    _target = Map<String, dynamic>.from(widget.report['target'] as Map);
    _status = widget.report['status'] as String;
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

  Future<void> _run(Future<void> Function() action, String done,
      {bool close = false}) async {
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      showInfo(context, done);
      if (close) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteContent() async {
    final ok = await _confirm(
      'Supprimer ce contenu ?',
      'Le contenu signalé sera supprimé définitivement.',
      'Supprimer',
    );
    if (!ok) return;
    await _run(() async {
      await _repo.deleteContent(_type, widget.report['target_id'] as String,
          reportId: _reportId);
      if (_type == 'video') {
        await _repo.removeVideoFiles(
            _target['video_url'] as String?, _target['cover_url'] as String?);
      }
    }, 'Contenu supprimé.', close: true);
  }

  Future<void> _toggleBan() async {
    final id = _authorId;
    if (id == null) return;
    final banned = _authorBanned;
    final ok = await _confirm(
      banned ? "Réactiver l'auteur ?" : "Suspendre l'auteur ?",
      banned
          ? "${_target['author']} pourra de nouveau utiliser l'application."
          : "${_target['author']} ne pourra plus rien publier ni envoyer.",
      banned ? 'Réactiver' : 'Suspendre',
    );
    if (!ok) return;
    await _run(() async {
      await _repo.setBan(id, !banned);
      if (mounted) {
        setState(() => _target = {..._target, 'author_banned': !banned});
      }
    }, banned ? 'Compte réactivé.' : 'Compte suspendu.');
  }

  Future<void> _resolve(String status, String done) => _run(() async {
        await _repo.resolveReport(_reportId, status);
        if (mounted) setState(() => _status = status);
      }, done, close: true);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final r = widget.report;
    final created = DateTime.parse(r['created_at'] as String).toLocal();
    final text = (_target['text'] as String?) ?? '';
    final cover = _target['cover_url'] as String?;
    final videoUrl = _target['video_url'] as String?;
    final canDelete = !_missing && _type != 'user';
    return Scaffold(
      appBar: AppBar(title: const Text('Signalement')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(reportIcon(_type), color: cs.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(reportTypeLabels[_type] ?? _type,
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w800)),
                      ),
                      Text(reportStatusLabels[_status] ?? _status,
                          style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: _status == 'pending'
                                  ? cs.error
                                  : cs.onSurfaceVariant)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text('Motif : ${r['reason']}',
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Text(
                      'Signalé par ${r['reporter_name'] ?? '?'} (@${r['reporter_username'] ?? '?'})\n'
                      'le ${dateTimeLabel(created)}',
                      style: TextStyle(color: cs.onSurfaceVariant)),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Text(
                _type == 'user'
                    ? 'Profil signalé'
                    : 'Contenu signalé',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            if (_missing)
              Text('Ce contenu a déjà été supprimé.',
                  style: TextStyle(color: cs.onSurfaceVariant))
            else ...[
              Text(
                  'Auteur : ${_target['author'] ?? '?'} (@${_target['username'] ?? '?'})'
                  '${_authorBanned ? ' — SUSPENDU' : ''}',
                  style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: _authorBanned ? cs.error : null)),
              const SizedBox(height: 8),
              if (cover != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.network(cover,
                      height: 220,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                ),
              if (text.isNotEmpty)
                Container(
                  margin: const EdgeInsets.only(top: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    border: Border.all(color: cs.outlineVariant),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(text),
                ),
              if (_type == 'message')
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                      'Seul le message signalé est visible, pas le reste de la discussion.',
                      style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                ),
              if (videoUrl != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => ChatVideoScreen(url: videoUrl))),
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Regarder la vidéo'),
                    style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48)),
                  ),
                ),
            ],
            const SizedBox(height: 20),
            const Text('Actions',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            if (canDelete)
              FilledButton.icon(
                onPressed: _busy ? null : _deleteContent,
                icon: const Icon(Icons.delete_outline),
                label: const Text('Supprimer le contenu'),
                style: FilledButton.styleFrom(
                    backgroundColor: cs.error, foregroundColor: cs.onError),
              ),
            if (_authorId != null) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _busy ? null : _toggleBan,
                icon: Icon(_authorBanned ? Icons.lock_open : Icons.block),
                label: Text(_authorBanned
                    ? "Réactiver l'auteur"
                    : "Suspendre l'auteur"),
                style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(50)),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => AdminUserScreen(userId: _authorId!))),
                icon: const Icon(Icons.person_search_outlined),
                label: const Text("Voir la fiche de l'auteur"),
                style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(50)),
              ),
            ],
            if (_status == 'pending') ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _busy
                    ? null
                    : () => _resolve('reviewed', 'Marqué comme examiné.'),
                icon: const Icon(Icons.check),
                label: const Text('Marquer comme examiné'),
                style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(50)),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _busy
                    ? null
                    : () => _resolve('dismissed', 'Signalement ignoré.'),
                icon: const Icon(Icons.visibility_off_outlined),
                label: const Text('Ignorer (aucune infraction)'),
                style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(50)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
