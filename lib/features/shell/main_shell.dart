import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'banned_screen.dart';

import '../../core/push_service.dart';
import '../../core/session_info.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../calls/call_repository.dart';
import '../calls/call_screen.dart';
import '../calls/incoming_call_screen.dart';
import '../chat/messages_page.dart';
import '../following/following_page.dart';
import '../profile/profile_page.dart';
import '../profile/profile_repository.dart';
import '../video/home_page.dart';
import '../video/publish_screen.dart';

/// Coque principale : barre de navigation a 5 boutons.
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  int _index = 0;
  bool _publishOpen = false;
  Timer? _heartbeat;
  Timer? _sessionTimer;
  RealtimeChannel? _callChannel;
  bool _showingCall = false;

  @override
  void initState() {
    super.initState();
    _touch();
    PushService.init();
    SessionInfo.load();
    WidgetsBinding.instance.addObserver(this);
    _listenCalls();
    _checkRinging();
    _heartbeat = Timer.periodic(const Duration(seconds: 30), (_) => _touch());
    _sessionTimer =
        Timer.periodic(const Duration(minutes: 2), (_) => SessionInfo.load());
  }

  @override
  void dispose() {
    _heartbeat?.cancel();
    _sessionTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    final ch = _callChannel;
    if (ch != null) Supabase.instance.client.removeChannel(ch);
    super.dispose();
  }

  // --- appels entrants ------------------------------------------------

  void _listenCalls() {
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) return;
    _callChannel = Supabase.instance.client
        .channel('calls-in-$uid')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'calls',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'callee_id',
            value: uid,
          ),
          callback: (payload) => _showIncoming(payload.newRecord),
        )
        .subscribe();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkRinging();
  }

  Future<void> _checkRinging() async {
    try {
      final row = await CallRepository().ringingForMe();
      if (row != null) _showIncoming(row);
    } catch (_) {}
  }

  Future<void> _showIncoming(Map<String, dynamic> call) async {
    if (_showingCall || !mounted || call['status'] != 'ringing') return;
    final created = DateTime.tryParse((call['created_at'] as String?) ?? '');
    if (created == null ||
        DateTime.now().difference(created.toLocal()).inSeconds.abs() > 90) {
      return;
    }
    _showingCall = true;
    try {
      final caller =
          await ProfileRepository().getProfile(call['caller_id'] as String);
      if (!mounted) return;
      final answered = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => IncomingCallScreen(call: call, caller: caller),
        ),
      );
      if (answered == true && mounted) {
        await Navigator.of(context).push(MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => CallScreen(
            call: {...call, 'status': 'accepted'},
            peer: caller,
            isCaller: false,
          ),
        ));
      }
    } catch (_) {
    } finally {
      _showingCall = false;
    }
  }

  /// Signale que l'utilisateur est en ligne (statut "En ligne" / "Vu à").
  Future<void> _touch() async {
    try {
      await Supabase.instance.client.rpc('touch_last_seen');
    } catch (_) {}
  }

  Future<void> _openPublish() async {
    setState(() => _publishOpen = true);
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const PublishScreen()),
    );
    if (!mounted) return;
    setState(() {
      _publishOpen = false;
      if (ok == true) _index = 4;
    });
    if (ok == true) showInfo(context, 'Vidéo publiée !');
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: SessionInfo.banned,
      builder: (context, banned, _) =>
          banned ? const BannedScreen() : _buildShell(context),
    );
  }

  Widget _buildShell(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          HomePage(active: _index == 0 && !_publishOpen),
          const MessagesPage(),
          const SizedBox.shrink(),
          const FollowingPage(),
          const ProfilePage(),
        ],
      ),
      bottomNavigationBar: _BottomBar(
        index: _index,
        onTap: (i) => setState(() => _index = i),
        onPublish: _openPublish,
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  final int index;
  final ValueChanged<int> onTap;
  final VoidCallback onPublish;

  const _BottomBar({
    required this.index,
    required this.onTap,
    required this.onPublish,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        border: Border(top: BorderSide(color: cs.outlineVariant, width: 0.5)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 64,
          child: Row(
            children: [
              _Item(Icons.home_rounded, 'Accueil', index == 0, () => onTap(0)),
              _Item(Icons.chat_bubble_rounded, 'Messages', index == 1,
                  () => onTap(1)),
              Expanded(
                child: Center(
                  child: GestureDetector(
                    onTap: onPublish,
                    child: Container(
                      width: 52,
                      height: 36,
                      decoration: BoxDecoration(
                        gradient: AppTheme.gradient,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.add, color: Colors.white, size: 26),
                    ),
                  ),
                ),
              ),
              _Item(Icons.people_rounded, 'Abonnements', index == 3,
                  () => onTap(3)),
              _Item(Icons.person_rounded, 'Profil', index == 4, () => onTap(4)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Item extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _Item(this.icon, this.label, this.selected, this.onTap);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = selected ? cs.primary : cs.onSurfaceVariant;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedScale(
              scale: selected ? 1.15 : 1.0,
              duration: const Duration(milliseconds: 180),
              child: Icon(icon, color: color, size: 24),
            ),
            const SizedBox(height: 2),
            Text(label,
                style: TextStyle(
                    fontSize: 10.5,
                    color: color,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500)),
          ],
        ),
      ),
    );
  }
}
