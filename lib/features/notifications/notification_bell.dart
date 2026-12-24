import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'notifications_repository.dart';
import 'notifications_screen.dart';

/// Cloche avec le nombre de notifications non lues (mise a jour en direct).
class NotificationBell extends StatefulWidget {
  const NotificationBell({super.key});

  @override
  State<NotificationBell> createState() => _NotificationBellState();
}

class _NotificationBellState extends State<NotificationBell> {
  final _repo = NotificationsRepository();
  int _count = 0;
  RealtimeChannel? _channel;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _refresh();
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid != null) {
      _channel = Supabase.instance.client
          .channel('notif-$uid')
          .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'notifications',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'user_id',
              value: uid,
            ),
            callback: (_) => _refresh(),
          )
          .subscribe();
    }
    _timer = Timer.periodic(const Duration(seconds: 60), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    final ch = _channel;
    if (ch != null) Supabase.instance.client.removeChannel(ch);
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final n = await _repo.unreadCount();
      if (mounted) setState(() => _count = n);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Notifications',
      onPressed: () async {
        await Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const NotificationsScreen()));
        _refresh();
      },
      icon: Badge(
        label: Text(_count > 99 ? '99+' : '$_count'),
        isLabelVisible: _count > 0,
        child: const Icon(Icons.notifications_none),
      ),
    );
  }
}
