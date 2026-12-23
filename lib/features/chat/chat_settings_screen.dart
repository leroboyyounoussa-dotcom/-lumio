import 'package:flutter/material.dart';

import '../../core/errors.dart';
import '../../core/widgets.dart';
import '../profile/profile_widgets.dart';
import '../profile/user_profile_screen.dart';
import '../safety/report_sheet.dart';
import '../safety/safety_repository.dart';
import 'chat_repository.dart';
import 'group_info_screen.dart';

/// Parametres d'une discussion : silence, profil, blocage, signalement, groupe.
/// Retourne true si la discussion doit etre fermee (utilisateur bloque, groupe quitte).
class ChatSettingsScreen extends StatefulWidget {
  final String conversationId;
  final String title;
  final String? avatarUrl;
  final String? otherUserId;
  final bool isGroup;

  const ChatSettingsScreen({
    super.key,
    required this.conversationId,
    required this.title,
    required this.avatarUrl,
    required this.otherUserId,
    required this.isGroup,
  });

  @override
  State<ChatSettingsScreen> createState() => _ChatSettingsScreenState();
}

class _ChatSettingsScreenState extends State<ChatSettingsScreen> {
  final _chat = ChatRepository();
  final _safety = SafetyRepository();
  bool _muted = false;
  bool _blocked = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final muted = await _chat.isMuted(widget.conversationId);
      var blocked = false;
      if (!widget.isGroup && widget.otherUserId != null) {
        blocked = await _safety.isBlocked(widget.otherUserId!);
      }
      if (!mounted) return;
      setState(() {
        _muted = muted;
        _blocked = blocked;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggleMute(bool value) async {
    setState(() => _muted = value);
    try {
      await _chat.setMuted(widget.conversationId, value);
    } catch (e) {
      if (!mounted) return;
      setState(() => _muted = !value);
      showError(context, friendlyError(e));
    }
  }

  Future<void> _toggleBlock() async {
    final other = widget.otherUserId;
    if (other == null) return;
    if (_blocked) {
      try {
        await _safety.unblock(other);
        if (!mounted) return;
        setState(() => _blocked = false);
        showInfo(context, 'Utilisateur débloqué.');
      } catch (e) {
        if (mounted) showError(context, friendlyError(e));
      }
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Bloquer ${widget.title} ?'),
        content: const Text(
            'Cette personne ne pourra plus vous écrire ni vous envoyer de demande. '
            'Vous ne serez plus amis ni abonnés.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(minimumSize: const Size(90, 40)),
            child: const Text('Bloquer'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _safety.block(other);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Paramètres de la discussion')),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                children: [
                  const SizedBox(height: 16),
                  Center(
                    child: UserAvatar(
                        url: widget.avatarUrl, name: widget.title, radius: 44),
                  ),
                  const SizedBox(height: 10),
                  Center(
                    child: Text(widget.title,
                        style: const TextStyle(
                            fontSize: 20, fontWeight: FontWeight.w800)),
                  ),
                  const SizedBox(height: 16),
                  SwitchListTile(
                    value: _muted,
                    onChanged: _toggleMute,
                    secondary: const Icon(Icons.notifications_off_outlined),
                    title: const Text('Mettre en sourdine'),
                    subtitle: const Text(
                        'Plus de notifications pour cette discussion.'),
                  ),
                  const Divider(),
                  if (widget.isGroup)
                    ListTile(
                      leading: const Icon(Icons.group_outlined),
                      title: const Text('Infos du groupe et membres'),
                      onTap: () async {
                        final left = await Navigator.of(context).push<bool>(
                          MaterialPageRoute(
                            builder: (_) => GroupInfoScreen(
                              conversationId: widget.conversationId,
                              title: widget.title,
                            ),
                          ),
                        );
                        if (left == true && context.mounted) {
                          Navigator.of(context).pop(true);
                        }
                      },
                    )
                  else if (widget.otherUserId != null) ...[
                    ListTile(
                      leading: const Icon(Icons.person_outline),
                      title: const Text('Voir le profil'),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              UserProfileScreen(userId: widget.otherUserId!),
                        ),
                      ),
                    ),
                    ListTile(
                      leading: Icon(Icons.flag_outlined, color: cs.error),
                      title: Text("Signaler l'utilisateur",
                          style: TextStyle(color: cs.error)),
                      onTap: () => showReportSheet(context,
                          targetType: 'user', targetId: widget.otherUserId!),
                    ),
                    ListTile(
                      leading: Icon(Icons.block, color: cs.error),
                      title: Text(_blocked ? 'Débloquer' : 'Bloquer',
                          style: TextStyle(color: cs.error)),
                      onTap: _toggleBlock,
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}
