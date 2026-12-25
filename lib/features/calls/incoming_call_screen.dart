import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/errors.dart';
import '../../core/models.dart';
import '../../core/widgets.dart';
import '../profile/profile_widgets.dart';
import 'call_repository.dart';

/// Ecran d'appel entrant. Retourne true quand l'appel est accepte.
class IncomingCallScreen extends StatefulWidget {
  final Map<String, dynamic> call;
  final Profile caller;

  const IncomingCallScreen({super.key, required this.call, required this.caller});

  @override
  State<IncomingCallScreen> createState() => _IncomingCallScreenState();
}

class _IncomingCallScreenState extends State<IncomingCallScreen> {
  final _repo = CallRepository();
  StreamSubscription<List<Map<String, dynamic>>>? _sub;
  Timer? _ring;
  Timer? _timeout;
  bool _busy = false;
  bool _closing = false;

  String get _id => widget.call['id'] as String;
  bool get _video => widget.call['kind'] == 'video';

  @override
  void initState() {
    super.initState();
    _ringOnce();
    _ring = Timer.periodic(const Duration(seconds: 2), (_) => _ringOnce());
    _timeout = Timer(const Duration(seconds: 45), () => _close(false));
    _sub = _repo.watch(_id).listen((rows) {
      if (rows.isNotEmpty && rows.first['status'] != 'ringing' && !_busy) {
        _close(false);
      }
    });
  }

  @override
  void dispose() {
    _ring?.cancel();
    _timeout?.cancel();
    _sub?.cancel();
    super.dispose();
  }

  void _ringOnce() {
    HapticFeedback.vibrate();
    SystemSound.play(SystemSoundType.alert);
  }

  void _close(bool answered) {
    if (_closing || !mounted) return;
    _closing = true;
    _ring?.cancel();
    Navigator.of(context).pop(answered);
  }

  Future<void> _answer() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _repo.answer(_id);
      _close(true);
    } catch (e) {
      if (mounted) {
        showError(context, friendlyError(e));
        _close(false);
      }
    }
  }

  Future<void> _decline() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _repo.decline(_id);
    } catch (_) {}
    _close(false);
  }

  Widget _roundButton(IconData icon, Color color, String label, VoidCallback onTap) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: _busy ? null : onTap,
          child: Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            child: Icon(icon, color: Colors.white, size: 34),
          ),
        ),
        const SizedBox(height: 8),
        Text(label, style: const TextStyle(color: Colors.white70)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _decline();
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF14121F),
        body: SafeArea(
          child: Column(
            children: [
              const Spacer(flex: 2),
              UserAvatar(
                  url: widget.caller.avatarUrl,
                  name: widget.caller.fullName,
                  radius: 64),
              const SizedBox(height: 24),
              Text(widget.caller.fullName,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 28,
                      fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Text(_video ? 'Appel vidéo entrant…' : 'Appel vocal entrant…',
                  style: const TextStyle(color: Colors.white70, fontSize: 16)),
              const Spacer(flex: 3),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _roundButton(Icons.call_end, Colors.red, 'Refuser', _decline),
                  _roundButton(_video ? Icons.videocam : Icons.call,
                      Colors.green, 'Répondre', _answer),
                ],
              ),
              const SizedBox(height: 48),
            ],
          ),
        ),
      ),
    );
  }
}
