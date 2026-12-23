import 'package:flutter/material.dart';

import '../../core/errors.dart';
import '../../core/format.dart';
import '../../core/widgets.dart';
import '../profile/profile_widgets.dart';
import '../safety/report_sheet.dart';
import 'video_repository.dart';

class CommentsSheet extends StatefulWidget {
  final String videoId;
  final void Function(int delta) onDelta;

  const CommentsSheet({super.key, required this.videoId, required this.onDelta});

  @override
  State<CommentsSheet> createState() => _CommentsSheetState();
}

class _CommentsSheetState extends State<CommentsSheet> {
  final _repo = VideoRepository();
  final _input = TextEditingController();
  List<Map<String, dynamic>> _all = [];
  bool _loading = true;
  bool _sending = false;
  String? _error;
  String? _replyParentId;
  String? _replyName;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      final rows = await _repo.comments(widget.videoId);
      if (!mounted) return;
      setState(() {
        _all = rows;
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

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await _repo.addComment(widget.videoId, text, parentId: _replyParentId);
      _input.clear();
      widget.onDelta(1);
      if (mounted) {
        setState(() {
          _replyParentId = null;
          _replyName = null;
        });
      }
      await _load(silent: true);
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _delete(Map<String, dynamic> c) async {
    final id = c['id'] as String;
    final replies = _all.where((x) => x['parent_id'] == id).length;
    try {
      await _repo.deleteComment(id);
      widget.onDelta(-(1 + replies));
      await _load(silent: true);
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    }
  }

  Widget _tile(Map<String, dynamic> c,
      {required bool reply, required String parentId}) {
    final mine = c['user_id'] == _repo.myId;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: mine
          ? null
          : () => showReportSheet(context,
              targetType: 'comment', targetId: c['id'] as String),
      child: _tileBody(c, reply: reply, parentId: parentId),
    );
  }

  Widget _tileBody(Map<String, dynamic> c,
      {required bool reply, required String parentId}) {
    final cs = Theme.of(context).colorScheme;
    final p = (c['profiles'] as Map?) ?? const {};
    final name = (p['full_name'] as String?) ?? 'Utilisateur';
    final mine = c['user_id'] == _repo.myId;
    final created = DateTime.parse(c['created_at'] as String).toLocal();
    return Padding(
      padding: EdgeInsets.fromLTRB(reply ? 56 : 16, 6, 8, 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          UserAvatar(
              url: p['avatar_url'] as String?,
              name: name,
              radius: reply ? 13 : 17),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name,
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: cs.onSurfaceVariant)),
                const SizedBox(height: 2),
                Text(c['content'] as String),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Text(timeAgo(created),
                        style: TextStyle(
                            fontSize: 12, color: cs.onSurfaceVariant)),
                    const SizedBox(width: 16),
                    InkWell(
                      onTap: () => setState(() {
                        _replyParentId = parentId;
                        _replyName = name;
                      }),
                      child: Text('Répondre',
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: cs.onSurfaceVariant)),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (mine)
            IconButton(
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.delete_outline, size: 20),
              onPressed: () => _delete(c),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final top = _all.where((c) => c['parent_id'] == null).toList();
    final children = <Widget>[];
    for (final c in top) {
      final id = c['id'] as String;
      children.add(_tile(c, reply: false, parentId: id));
      for (final r in _all.where((x) => x['parent_id'] == id)) {
        children.add(_tile(r, reply: true, parentId: id));
      }
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 4, 0),
          child: Row(
            children: [
              Expanded(
                child: Text('${_all.length} commentaire${_all.length > 1 ? 's' : ''}',
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w800)),
              ),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? Center(
                      child: Text(_error!, style: TextStyle(color: cs.error)))
                  : children.isEmpty
                      ? Center(
                          child: Text('Soyez le premier à commenter.',
                              style: TextStyle(color: cs.onSurfaceVariant)))
                      : ListView(children: children),
        ),
        if (_replyName != null)
          Container(
            color: cs.surfaceContainerHighest,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: [
                Expanded(
                    child: Text('Réponse à $_replyName',
                        style: TextStyle(color: cs.onSurfaceVariant))),
                InkWell(
                  onTap: () => setState(() {
                    _replyParentId = null;
                    _replyName = null;
                  }),
                  child: const Icon(Icons.close, size: 18),
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 8, 10),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _input,
                  maxLength: 500,
                  minLines: 1,
                  maxLines: 3,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: 'Ajouter un commentaire…',
                    counterText: '',
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(22),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              IconButton(
                onPressed: _sending ? null : _send,
                icon: Icon(Icons.send_rounded, color: cs.primary),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
