import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/errors.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../friends/friend_requests_screen.dart';
import '../notifications/notification_bell.dart';
import '../friends/friends_repository.dart';
import '../profile/profile_widgets.dart';
import 'chat_repository.dart';
import 'chat_screen.dart';
import 'new_chat_screen.dart';

/// Onglet Messages : liste des discussions, demandes d'amis, nouvelle discussion.
class MessagesPage extends StatefulWidget {
  const MessagesPage({super.key});

  @override
  State<MessagesPage> createState() => _MessagesPageState();
}

class _MessagesPageState extends State<MessagesPage> {
  final _chat = ChatRepository();
  final _friends = FriendsRepository();
  List<ConversationSummary> _items = [];
  int _requests = 0;
  bool _loading = true;
  String? _error;
  RealtimeChannel? _channel;

  @override
  void initState() {
    super.initState();
    _load();
    _channel = Supabase.instance.client
        .channel('inbox-${_chat.myId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'messages',
          callback: (_) {
            if (mounted) _load(silent: true);
          },
        )
        .subscribe();
  }

  @override
  void dispose() {
    final ch = _channel;
    if (ch != null) Supabase.instance.client.removeChannel(ch);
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
      final items = await _chat.conversations();
      final requests = await _friends.incomingCount();
      if (!mounted) return;
      setState(() {
        _items = items;
        _requests = requests;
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

  Future<void> _push(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    if (mounted) _load(silent: true);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 8, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text('Messages',
                      style: Theme.of(context)
                          .textTheme
                          .headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w800)),
                ),
                const NotificationBell(),
                IconButton(
                  tooltip: "Demandes d'amis",
                  onPressed: () => _push(const FriendRequestsScreen()),
                  icon: Badge(
                    label: Text('$_requests'),
                    isLabelVisible: _requests > 0,
                    child: const Icon(Icons.person_add_alt_1_outlined),
                  ),
                ),
                IconButton(
                  tooltip: 'Nouvelle discussion',
                  onPressed: () => _push(const NewChatScreen()),
                  icon: const Icon(Icons.edit_square),
                ),
              ],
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
                        child: _items.isEmpty
                            ? ListView(
                                physics: const AlwaysScrollableScrollPhysics(),
                                children: [
                                  const SizedBox(height: 80),
                                  Icon(Icons.chat_bubble_outline,
                                      size: 56, color: cs.primary),
                                  const SizedBox(height: 12),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 32),
                                    child: Text(
                                      "Aucune discussion pour l'instant.\nAjoutez des amis, puis touchez ✎ pour leur écrire.",
                                      textAlign: TextAlign.center,
                                      style:
                                          TextStyle(color: cs.onSurfaceVariant),
                                    ),
                                  ),
                                ],
                              )
                            : ListView.builder(
                                physics: const AlwaysScrollableScrollPhysics(),
                                itemCount: _items.length,
                                itemBuilder: (context, i) {
                                  final c = _items[i];
                                  final unread = c.unread > 0;
                                  return ListTile(
                                    onTap: () => _push(ChatScreen(
                                      conversationId: c.id,
                                      title: c.title,
                                      avatarUrl: c.avatarUrl,
                                      otherUserId: c.otherUserId,
                                      isGroup: c.isGroup,
                                    )),
                                    contentPadding: const EdgeInsets.symmetric(
                                        horizontal: 16, vertical: 2),
                                    leading: UserAvatar(
                                        url: c.avatarUrl,
                                        name: c.title,
                                        radius: 26),
                                    title: Text(c.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w700)),
                                    subtitle: Text(
                                      c.preview,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: unread
                                            ? cs.onSurface
                                            : cs.onSurfaceVariant,
                                        fontWeight: unread
                                            ? FontWeight.w600
                                            : FontWeight.normal,
                                      ),
                                    ),
                                    trailing: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        Text(shortStamp(c.lastAt),
                                            style: TextStyle(
                                                fontSize: 12,
                                                color: unread
                                                    ? cs.primary
                                                    : cs.onSurfaceVariant)),
                                        const SizedBox(height: 4),
                                        if (unread)
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 7, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: cs.primary,
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                            child: Text('${c.unread}',
                                                style: TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w700,
                                                    color: cs.onPrimary)),
                                          ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                      ),
          ),
        ],
      ),
    );
  }
}
