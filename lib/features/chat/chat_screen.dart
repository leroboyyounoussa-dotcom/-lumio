import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:record/record.dart';

import '../../core/errors.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../profile/profile_repository.dart';
import '../profile/profile_widgets.dart';
import '../profile/user_profile_screen.dart';
import '../calls/call_repository.dart';
import '../calls/call_screen.dart';
import '../safety/report_sheet.dart';
import 'chat_repository.dart';
import 'chat_settings_screen.dart';
import 'emoji_panel.dart';
import 'group_info_screen.dart';
import 'message_bubble.dart';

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
  final _focus = FocusNode();
  final _rec = AudioRecorder();
  final _picker = ImagePicker();
  final _calls = CallRepository();
  late final Stream<List<Map<String, dynamic>>> _messages;
  late final Stream<List<Map<String, dynamic>>> _members;
  Timer? _presenceTimer;
  Timer? _recTimer;
  DateTime? _otherLastSeen;
  String? _lastMarkedId;
  Map<String, Profile> _people = {};
  Map<String, dynamic>? _replyTo;
  bool _showEmoji = false;
  bool _recording = false;
  int _recSec = 0;
  int _uploading = 0;

  @override
  void initState() {
    super.initState();
    _messages = _repo.messages(widget.conversationId);
    _members = _repo.members(widget.conversationId);
    _markRead();
    if (widget.isGroup) {
      _loadPeople();
    } else if (widget.otherUserId != null) {
      _refreshPresence();
      _presenceTimer =
          Timer.periodic(const Duration(seconds: 20), (_) => _refreshPresence());
    }
  }

  @override
  void dispose() {
    _presenceTimer?.cancel();
    _recTimer?.cancel();
    _input.dispose();
    _focus.dispose();
    _rec.dispose();
    super.dispose();
  }

  Future<void> _refreshPresence() async {
    try {
      final p = await _profiles.getProfile(widget.otherUserId!);
      if (mounted) setState(() => _otherLastSeen = p.lastSeen);
    } catch (_) {}
  }

  Future<void> _loadPeople() async {
    try {
      final rows = await _repo.memberRows(widget.conversationId);
      final ids = rows.map<String>((r) => r['user_id'] as String).toList();
      final list = await _profiles.profilesByIds(ids);
      if (mounted) setState(() => _people = {for (final p in list) p.id: p});
    } catch (_) {}
  }

  Future<void> _markRead() async {
    try {
      await _repo.markRead(widget.conversationId);
    } catch (_) {}
  }

  // --- reponse ----------------------------------------------------------

  String _nameOf(Map<String, dynamic> m) {
    if (m['sender_id'] == _repo.myId) return 'Vous';
    if (widget.isGroup) return _people[m['sender_id']]?.fullName ?? 'Membre';
    return widget.title;
  }

  void _startReply(Map<String, dynamic> m) {
    if (m['deleted_at'] != null) return;
    setState(() => _replyTo = m);
    _focus.requestFocus();
  }

  String? get _replyId => _replyTo?['id'] as String?;

  Widget _replyBanner() {
    final m = _replyTo;
    if (m == null) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 6, 10, 0),
      padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        border: Border(left: BorderSide(color: cs.primary, width: 4)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Réponse à ${_nameOf(m)}',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: cs.primary)),
                Text(messagePreview(m),
                    maxLines: 1, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 20),
            onPressed: () => setState(() => _replyTo = null),
          ),
        ],
      ),
    );
  }

  // --- envoi ------------------------------------------------------------

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    final reply = _replyId;
    _input.clear();
    setState(() => _replyTo = null);
    try {
      await _repo.sendText(widget.conversationId, text, replyTo: reply);
    } catch (e) {
      if (!mounted) return;
      _input.text = text;
      setState(() {});
      showError(context, friendlyError(e));
    }
  }

  Future<void> _sendSticker(String s) async {
    final reply = _replyId;
    setState(() => _replyTo = null);
    try {
      await _repo.sendSticker(widget.conversationId, s, replyTo: reply);
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    }
  }

  Future<void> _sendStickerImage(String url) async {
    final reply = _replyId;
    setState(() => _replyTo = null);
    try {
      await _repo.sendStickerImage(widget.conversationId, url, replyTo: reply);
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    }
  }

  Future<void> _sendFile(File file, String type, String name,
      {int? seconds}) async {
    final reply = _replyId;
    setState(() {
      _uploading++;
      _replyTo = null;
    });
    try {
      await _repo.sendFile(
        conversationId: widget.conversationId,
        file: file,
        type: type,
        fileName: name,
        durationSeconds: seconds,
        replyTo: reply,
      );
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _uploading--);
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final x = await _picker.pickImage(
          source: source, maxWidth: 1600, imageQuality: 85);
      if (x == null) return;
      await _sendFile(File(x.path), 'image', x.name);
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    }
  }

  Future<void> _pickVideo(ImageSource source) async {
    try {
      final x = await _picker.pickVideo(
          source: source, maxDuration: const Duration(seconds: 90));
      if (x == null) return;
      await _sendFile(File(x.path), 'video', x.name);
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    }
  }

  Future<void> _pickDocument() async {
    try {
      final r = await FilePicker.platform.pickFiles();
      final f = r?.files.single;
      if (f == null || f.path == null) return;
      await _sendFile(File(f.path!), 'document', f.name);
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    }
  }

  Future<void> _openAttach() async {
    FocusManager.instance.primaryFocus?.unfocus();
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.photo_outlined),
              title: const Text('Photo (galerie)'),
              onTap: () {
                Navigator.pop(ctx);
                _pickImage(ImageSource.gallery);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Photo (caméra)'),
              onTap: () {
                Navigator.pop(ctx);
                _pickImage(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.video_library_outlined),
              title: const Text('Vidéo (galerie)'),
              onTap: () {
                Navigator.pop(ctx);
                _pickVideo(ImageSource.gallery);
              },
            ),
            ListTile(
              leading: const Icon(Icons.videocam_outlined),
              title: const Text('Vidéo (caméra)'),
              onTap: () {
                Navigator.pop(ctx);
                _pickVideo(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.insert_drive_file_outlined),
              title: const Text('Document'),
              onTap: () {
                Navigator.pop(ctx);
                _pickDocument();
              },
            ),
          ],
        ),
      ),
    );
  }

  // --- vocal ------------------------------------------------------------

  Future<void> _startRecording() async {
    try {
      if (!await _rec.hasPermission()) {
        if (mounted) {
          showError(context, 'Autorisez le micro pour envoyer des messages vocaux.');
        }
        return;
      }
      final path =
          '${Directory.systemTemp.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _rec.start(const RecordConfig(encoder: AudioEncoder.aacLc), path: path);
      _recSec = 0;
      _recTimer?.cancel();
      _recTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _recSec++);
      });
      setState(() {
        _recording = true;
        _showEmoji = false;
      });
    } catch (e) {
      if (mounted) showError(context, 'Enregistrement impossible.');
    }
  }

  Future<void> _stopRecording({required bool send}) async {
    _recTimer?.cancel();
    String? path;
    try {
      path = await _rec.stop();
    } catch (_) {}
    final seconds = _recSec;
    if (mounted) {
      setState(() {
        _recording = false;
        _recSec = 0;
      });
    }
    if (path == null) return;
    final file = File(path);
    if (!send) {
      try {
        file.deleteSync();
      } catch (_) {}
      return;
    }
    if (seconds < 1) {
      try {
        file.deleteSync();
      } catch (_) {}
      if (mounted) showInfo(context, 'Message vocal trop court.');
      return;
    }
    await _sendFile(
        file, 'audio', 'voice_${DateTime.now().millisecondsSinceEpoch}.m4a',
        seconds: seconds);
    try {
      file.deleteSync();
    } catch (_) {}
  }

  // --- emojis -----------------------------------------------------------

  void _toggleEmoji() {
    if (_showEmoji) {
      setState(() => _showEmoji = false);
    } else {
      FocusManager.instance.primaryFocus?.unfocus();
      setState(() => _showEmoji = true);
    }
  }

  void _insertEmoji(String e) {
    final sel = _input.selection;
    final text = _input.text;
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    _input.text = text.replaceRange(start, end, e);
    _input.selection = TextSelection.collapsed(offset: start + e.length);
    setState(() {});
  }

  // --- divers -----------------------------------------------------------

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

  Future<void> _messageMenu(Map<String, dynamic> m) async {
    if (m['deleted_at'] != null) return;
    final mine = m['sender_id'] == _repo.myId;
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.reply),
              title: const Text('Répondre'),
              onTap: () => Navigator.pop(ctx, 'reply'),
            ),
            if (mine)
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: const Text('Supprimer pour tous'),
                onTap: () => Navigator.pop(ctx, 'delete'),
              ),
            if (!mine)
              ListTile(
                leading: const Icon(Icons.flag_outlined),
                title: const Text('Signaler'),
                onTap: () => Navigator.pop(ctx, 'report'),
              ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'reply') {
      _startReply(m);
    } else if (action == 'delete') {
      await _confirmDelete(m);
    } else if (action == 'report') {
      await showReportSheet(context,
          targetType: 'message', targetId: m['id'] as String);
    }
  }

  Future<void> _confirmDelete(Map<String, dynamic> m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer ce message ?'),
        content: const Text('Il sera supprimé pour tout le monde.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(minimumSize: const Size(100, 40)),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _repo.deleteMessage(m['id'] as String);
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    }
  }

  Future<void> _openInfo() async {
    if (widget.isGroup) {
      final left = await Navigator.of(context).push<bool>(MaterialPageRoute(
        builder: (_) => GroupInfoScreen(
            conversationId: widget.conversationId, title: widget.title),
      ));
      if (!mounted) return;
      if (left == true) {
        Navigator.of(context).pop();
      } else {
        _loadPeople();
      }
    } else if (widget.otherUserId != null) {
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => UserProfileScreen(userId: widget.otherUserId!),
      ));
    }
  }

  Future<void> _startCall(String kind) async {
    final other = widget.otherUserId;
    if (other == null) return;
    try {
      await _calls.ensureConfigured();
      final call = await _calls.start(other, kind);
      final peer = await _profiles.getProfile(other);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => CallScreen(call: call, peer: peer, isCaller: true),
      ));
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    }
  }

  Future<void> _openSettings() async {
    final close = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => ChatSettingsScreen(
        conversationId: widget.conversationId,
        title: widget.title,
        avatarUrl: widget.avatarUrl,
        otherUserId: widget.otherUserId,
        isGroup: widget.isGroup,
      ),
    ));
    if (!mounted) return;
    if (close == true) {
      Navigator.of(context).pop();
    } else if (widget.isGroup) {
      _loadPeople();
    }
  }

  Widget _circle(IconData icon) {
    return Container(
      width: 48,
      height: 48,
      decoration: const BoxDecoration(
        gradient: AppTheme.gradient,
        shape: BoxShape.circle,
      ),
      child: Icon(icon, color: Colors.white),
    );
  }

  Widget _inputArea() {
    if (_recording) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(6, 6, 10, 8),
        child: Row(
          children: [
            IconButton(
              onPressed: () => _stopRecording(send: false),
              icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
            ),
            const Icon(Icons.fiber_manual_record, color: Colors.red, size: 14),
            const SizedBox(width: 8),
            Text(mmss(_recSec),
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w600)),
            const Spacer(),
            GestureDetector(
              onTap: () => _stopRecording(send: true),
              child: _circle(Icons.send_rounded),
            ),
          ],
        ),
      );
    }
    final hasText = _input.text.trim().isNotEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 6, 10, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          IconButton(
            onPressed: _openAttach,
            icon: const Icon(Icons.add_circle_outline),
          ),
          Expanded(
            child: TextField(
              controller: _input,
              focusNode: _focus,
              minLines: 1,
              maxLines: 5,
              maxLength: 4000,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() {}),
              onTap: () {
                if (_showEmoji) setState(() => _showEmoji = false);
              },
              decoration: InputDecoration(
                hintText: 'Message',
                counterText: '',
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                suffixIcon: IconButton(
                  onPressed: _toggleEmoji,
                  icon: Icon(_showEmoji
                      ? Icons.keyboard
                      : Icons.emoji_emotions_outlined),
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: hasText ? _send : _startRecording,
            child: _circle(hasText ? Icons.send_rounded : Icons.mic),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final presence = presenceLabel(_otherLastSeen);
    final subtitle = widget.isGroup
        ? (_people.isEmpty ? '' : '${_people.length} membres')
        : presence;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        centerTitle: false,
        title: InkWell(
          onTap: _openInfo,
          child: Row(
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
                    if (subtitle.isNotEmpty)
                      Text(subtitle,
                          style: TextStyle(
                              fontSize: 12,
                              color: subtitle == 'En ligne'
                                  ? Colors.green
                                  : cs.onSurfaceVariant)),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          if (!widget.isGroup && widget.otherUserId != null) ...[
            IconButton(
              tooltip: 'Appel vocal',
              icon: const Icon(Icons.call_outlined),
              onPressed: () => _startCall('audio'),
            ),
            IconButton(
              tooltip: 'Appel vidéo',
              icon: const Icon(Icons.videocam_outlined),
              onPressed: () => _startCall('video'),
            ),
          ],
          IconButton(
            tooltip: 'Paramètres',
            icon: const Icon(Icons.more_vert),
            onPressed: _openSettings,
          ),
        ],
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
                      final byId = {
                        for (final m in msgs) m['id'] as String: m,
                      };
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
                          final replyId = m['reply_to'] as String?;
                          final replied = replyId == null ? null : byId[replyId];
                          return Column(
                            children: [
                              if (showDate) _DayChip(dayLabel(created)),
                              MessageBubble(
                                message: m,
                                mine: mine,
                                time: hhmm(created),
                                showTicks: mine && !widget.isGroup,
                                read: read,
                                senderName: widget.isGroup
                                    ? _people[m['sender_id']]?.fullName
                                    : null,
                                replied: replied,
                                repliedName:
                                    replied == null ? null : _nameOf(replied),
                                repo: _repo,
                                onReply: () => _startReply(m),
                                onLongPress: () => _messageMenu(m),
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
            if (_uploading > 0) const LinearProgressIndicator(minHeight: 2),
            _replyBanner(),
            _inputArea(),
            if (_showEmoji)
              EmojiPanel(
                onEmoji: _insertEmoji,
                onSticker: _sendSticker,
                onStickerImage: _sendStickerImage,
              ),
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
