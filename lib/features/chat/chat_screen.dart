import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/errors.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../profile/profile_repository.dart';
import '../profile/profile_widgets.dart';
import 'chat_repository.dart';

class ChatScreen extends StatefulWidget {
  final String conversationId;
  final String title;
  final String? avatarUrl;
  final String? otherUserId;
  final bool isGroup;

  const ChatScreen({
    super.key,
    required this.conversationId,
    required this.title,
    this.avatarUrl,
    this.otherUserId,
    this.isGroup = false,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _repo = ChatRepository();
  final _profiles = ProfileRepository();
  final _input = TextEditingController();
  late final Stream<List<Map<String, dynamic>>> _messages;
  late final Stream<List<Map<String, dynamic>>> _members;
  Timer? _presenceTimer;
  DateTime? _otherLastSeen;
  String? _lastMarkedId;

  @override
  void initState() {
    super.initState();
    _messages = _repo.messages(widget.conversationId);
    _members = _repo.members(widget.conversationId);
    _markRead();
    if (!widget.isGroup && widget.otherUserId != null) {
      _refreshPresence();
      _presenceTimer =
          Timer.periodic(const Duration(seconds: 20), (_) => _refreshPresence());
    }
  }

  @override
  void dispose() {
    _presenceTimer?.cancel();
    _input.dispose();
    super.dispose();
  }

  Future<void> _refreshPresence() async {
    try {
      final p = await _profiles.getProfile(widget.otherUserId!);
      if (mounted) setState(() => _otherLastSeen = p.lastSeen);
    } catch (_) {}
  }

  Future<void> _markRead() async {
    try {
      await _repo.markRead(widget.conversationId);
    } catch (_) {}
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    _input.clear();
    try {
      await _repo.sendText(widget.conversationId, text);
    } catch (e) {
      if (!mounted) return;
      _input.text = text;
      showError(context, friendlyError(e));
    }
  }

  void _maybeMarkRead(List<Map<String, dynamic>> msgs) {
    if (msgs.isEmpty) return;
    final newest = msgs.first;
    final id = newest['id'] as String;
    if (newest['sender_id'] != _repo.myId && id != _lastMarkedId) {
      _lastMarkedId = id;
      WidgetsBinding.instance.addPostFrameCallback((_) => _markRead());
    }
  }

  DateTime? _otherReadAt(List<Map<String, dynamic>>? members) {
    if (members == null || widget.isGroup) return null;
    for (final r in members) {
      if (r['user_id'] != _repo.myId) {
        final s = r['last_read_at'] as String?;
        return s == null ? null : DateTime.tryParse(s);
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final presence = presenceLabel(_otherLastSeen);
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        centerTitle: false,
        title: Row(
          children: [
            UserAvatar(url: widget.avatarUrl, name: widget.title, radius: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w700)),
                  if (!widget.isGroup && presence.isNotEmpty)
                    Text(presence,
                        style: TextStyle(
                            fontSize: 12,
                            color: presence == 'En ligne'
                                ? Colors.green
                                : cs.onSurfaceVariant)),
                ],
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: StreamBuilder<List<Map<String, dynamic>>>(
                stream: _members,
                builder: (context, memberSnap) {
                  final otherRead = _otherReadAt(memberSnap.data);
                  return StreamBuilder<List<Map<String, dynamic>>>(
                    stream: _messages,
                    builder: (context, snap) {
                      if (snap.hasError) {
                        return Center(
                          child: Text('Messages indisponibles.',
                              style: TextStyle(color: cs.error)),
                        );
                      }
                      if (!snap.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      final msgs = snap.data!;
                      _maybeMarkRead(msgs);
                      if (msgs.isEmpty) {
                        return Center(
                          child: Text('Dites bonjour 👋',
                              style: TextStyle(color: cs.onSurfaceVariant)),
                        );
                      }
                      return ListView.builder(
                        reverse: true,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        itemCount: msgs.length,
                        itemBuilder: (context, i) {
                          final m = msgs[i];
                          final created =
                              DateTime.parse(m['created_at'] as String)
                                  .toLocal();
                          final showDate = i == msgs.length - 1 ||
                              !sameDay(
                                  DateTime.parse(
                                          msgs[i + 1]['created_at'] as String)
                                      .toLocal(),
                                  created);
                          final mine = m['sender_id'] == _repo.myId;
                          final read = otherRead != null &&
                              !DateTime.parse(m['created_at'] as String)
                                  .isAfter(otherRead);
                          return Column(
                            children: [
                              if (showDate) _DayChip(dayLabel(created)),
                              _Bubble(
                                message: m,
                                mine: mine,
                                time: hhmm(created),
                                showTicks: mine && !widget.isGroup,
                                read: read,
                              ),
                            ],
                          );
                        },
                      );
                    },
                  );
                },
              ),
            ),
            _InputBar(controller: _input, onSend: _send),
          ],
        ),
      ),
    );
  }
}

class _DayChip extends StatelessWidget {
  final String label;
  const _DayChip(this.label);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: cs.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(label,
            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  final Map<String, dynamic> message;
  final bool mine;
  final String time;
  final bool showTicks;
  final bool read;

  const _Bubble({
    required this.message,
    required this.mine,
    required this.time,
    required this.showTicks,
    required this.read,
  });

  String _text() {
    if (message['deleted_at'] != null) return 'Message supprimé';
    switch (message['type']) {
      case 'text':
        return (message['content'] as String?) ?? '';
      case 'image':
        return '📷 Photo';
      case 'video':
        return '🎥 Vidéo';
      case 'audio':
        return '🎤 Message vocal';
      case 'document':
        return '📄 ${(message['file_name'] as String?) ?? 'Document'}';
      default:
        return (message['content'] as String?) ?? '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final deleted = message['deleted_at'] != null;
    final bg = mine ? cs.primaryContainer : cs.surfaceContainerHighest;
    final fg = mine ? cs.onPrimaryContainer : cs.onSurface;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints:
            BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 2),
          padding: const EdgeInsets.fromLTRB(12, 8, 10, 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(16),
              topRight: const Radius.circular(16),
              bottomLeft: Radius.circular(mine ? 16 : 4),
              bottomRight: Radius.circular(mine ? 4 : 16),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _text(),
                  style: TextStyle(
                    color: fg,
                    fontSize: 15.5,
                    fontStyle: deleted ? FontStyle.italic : FontStyle.normal,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(time,
                      style: TextStyle(
                          fontSize: 11, color: fg.withValues(alpha: 0.65))),
                  if (showTicks) ...[
                    const SizedBox(width: 4),
                    Icon(
                      read ? Icons.done_all : Icons.done,
                      size: 15,
                      color: read
                          ? Colors.lightBlueAccent
                          : fg.withValues(alpha: 0.65),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InputBar extends StatelessWidget {
  final TextEditingController controller;
  final VoidCallback onSend;

  const _InputBar({required this.controller, required this.onSend});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              minLines: 1,
              maxLines: 5,
              maxLength: 4000,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                hintText: 'Message',
                counterText: '',
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: onSend,
            child: Container(
              width: 48,
              height: 48,
              decoration: const BoxDecoration(
                gradient: AppTheme.gradient,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.send_rounded, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}
