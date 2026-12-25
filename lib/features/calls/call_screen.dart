import 'dart:async';

import 'package:flutter/material.dart';
import 'package:livekit_client/livekit_client.dart';

import '../../core/errors.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../../core/widgets.dart';
import '../profile/profile_widgets.dart';
import 'call_repository.dart';

/// Ecran d'appel (audio ou video), pour celui qui appelle et celui qui repond.
class CallScreen extends StatefulWidget {
  final Map<String, dynamic> call;
  final Profile peer;
  final bool isCaller;

  const CallScreen({
    super.key,
    required this.call,
    required this.peer,
    required this.isCaller,
  });

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  final _repo = CallRepository();
  Room? _room;
  StreamSubscription<List<Map<String, dynamic>>>? _sub;
  Timer? _ringTimeout;
  Timer? _ticker;
  String _status = 'ringing';
  bool _connecting = false;
  bool _connected = false;
  bool _closing = false;
  bool _micOn = true;
  late bool _camOn;
  late bool _speakerOn;
  int _seconds = 0;

  String get _id => widget.call['id'] as String;
  bool get _video => widget.call['kind'] == 'video';

  @override
  void initState() {
    super.initState();
    _camOn = _video;
    _speakerOn = _video;
    _status = (widget.call['status'] as String?) ?? 'ringing';
    _sub = _repo.watch(_id).listen(_onCallRows);
    if (widget.isCaller) {
      _ringTimeout = Timer(const Duration(seconds: 45), _onRingTimeout);
    }
    if (_status == 'accepted') _connect();
  }

  @override
  void dispose() {
    _ringTimeout?.cancel();
    _ticker?.cancel();
    _sub?.cancel();
    final room = _room;
    _room = null;
    if (room != null) {
      room.removeListener(_onRoomChanged);
      room.disconnect();
      room.dispose();
    }
    super.dispose();
  }

  void _onRoomChanged() {
    if (mounted) setState(() {});
  }

  void _onCallRows(List<Map<String, dynamic>> rows) {
    if (rows.isEmpty || _closing) return;
    final st = rows.first['status'] as String;
    if (st == _status) return;
    setState(() => _status = st);
    switch (st) {
      case 'accepted':
        _ringTimeout?.cancel();
        _connect();
        break;
      case 'declined':
        _finish('Appel refusé');
        break;
      case 'missed':
        _finish('Pas de réponse');
        break;
      case 'canceled':
        _finish('Appel annulé');
        break;
      case 'ended':
        _finish('Appel terminé');
        break;
    }
  }

  Future<void> _onRingTimeout() async {
    if (_status != 'ringing' || _closing) return;
    try {
      await _repo.cancel(_id, missed: true);
    } catch (_) {}
    // la mise a jour du statut arrive ensuite par _onCallRows
    Timer(const Duration(seconds: 3), () => _finish('Pas de réponse'));
  }

  Future<void> _connect() async {
    if (_connecting || _connected || _closing) return;
    setState(() => _connecting = true);
    try {
      final t = await _repo.token(_id);
      final room = Room(
        roomOptions: RoomOptions(adaptiveStream: true, dynacast: true),
      );
      room.addListener(_onRoomChanged);
      _room = room;
      await room.connect(t.url, t.token);
      await room.localParticipant?.setMicrophoneEnabled(true);
      if (_video) await room.localParticipant?.setCameraEnabled(true);
      try {
        await Hardware.instance.setSpeakerphoneOn(_speakerOn);
      } catch (_) {}
      if (!mounted || _closing) return;
      setState(() {
        _connected = true;
        _connecting = false;
      });
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _seconds++);
      });
    } catch (e) {
      final msg = friendlyError(e);
      try {
        await _repo.end(_id);
      } catch (_) {}
      await _finish(msg);
    }
  }

  Future<void> _leaveRoom() async {
    final room = _room;
    _room = null;
    if (room == null) return;
    room.removeListener(_onRoomChanged);
    try {
      await room.disconnect();
    } catch (_) {}
    try {
      await room.dispose();
    } catch (_) {}
  }

  Future<void> _finish(String message) async {
    if (_closing) return;
    _closing = true;
    _ringTimeout?.cancel();
    _ticker?.cancel();
    await _leaveRoom();
    if (!mounted) return;
    showInfo(context, message);
    Navigator.of(context).pop();
  }

  Future<void> _hangUp() async {
    if (_closing) return;
    try {
      await _repo.end(_id);
    } catch (_) {}
    await _finish('Appel terminé');
  }

  Future<void> _toggleMic() async {
    final next = !_micOn;
    setState(() => _micOn = next);
    try {
      await _room?.localParticipant?.setMicrophoneEnabled(next);
    } catch (_) {}
  }

  Future<void> _toggleCam() async {
    final next = !_camOn;
    setState(() => _camOn = next);
    try {
      await _room?.localParticipant?.setCameraEnabled(next);
    } catch (_) {}
  }

  Future<void> _toggleSpeaker() async {
    final next = !_speakerOn;
    setState(() => _speakerOn = next);
    try {
      await Hardware.instance.setSpeakerphoneOn(next);
    } catch (_) {}
  }

  VideoTrack? _remoteVideo() {
    final room = _room;
    if (room == null) return null;
    for (final p in room.remoteParticipants.values) {
      for (final pub in p.videoTrackPublications) {
        final t = pub.track;
        if (t is VideoTrack && pub.subscribed && !pub.muted) return t;
      }
    }
    return null;
  }

  VideoTrack? _localVideo() {
    final lp = _room?.localParticipant;
    if (lp == null) return null;
    for (final pub in lp.videoTrackPublications) {
      final t = pub.track;
      if (t is VideoTrack && !pub.muted) return t;
    }
    return null;
  }

  String get _statusText {
    if (_connected) return mmss(_seconds);
    if (_connecting || _status == 'accepted') return 'Connexion…';
    return widget.isCaller ? 'Appel en cours…' : 'Appel…';
  }

  Widget _control(IconData icon, VoidCallback onTap,
      {bool active = true, Color? color}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 62,
        height: 62,
        decoration: BoxDecoration(
          color: color ??
              (active
                  ? Colors.white.withValues(alpha: 0.18)
                  : Colors.white.withValues(alpha: 0.9)),
          shape: BoxShape.circle,
        ),
        child: Icon(icon,
            color: color != null
                ? Colors.white
                : (active ? Colors.white : Colors.black87),
            size: 28),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final remote = _remoteVideo();
    final local = _localVideo();
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _hangUp();
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF14121F),
        body: Stack(
          fit: StackFit.expand,
          children: [
            if (remote != null)
              VideoTrackRenderer(remote)
            else
              SafeArea(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      UserAvatar(
                          url: widget.peer.avatarUrl,
                          name: widget.peer.fullName,
                          radius: 64),
                      const SizedBox(height: 20),
                      Text(widget.peer.fullName,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 26,
                              fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
              ),
            SafeArea(
              child: Align(
                alignment: Alignment.topCenter,
                child: Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (remote != null)
                        Text(widget.peer.fullName,
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                shadows: [
                                  Shadow(blurRadius: 6, color: Colors.black54)
                                ])),
                      Text(_statusText,
                          style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 15,
                              shadows: [
                                Shadow(blurRadius: 6, color: Colors.black54)
                              ])),
                    ],
                  ),
                ),
              ),
            ),
            if (_video && local != null && _camOn)
              SafeArea(
                child: Align(
                  alignment: Alignment.topRight,
                  child: Container(
                    margin: const EdgeInsets.all(14),
                    width: 100,
                    height: 150,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.white24),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: VideoTrackRenderer(local),
                  ),
                ),
              ),
            SafeArea(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 36),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _control(_micOn ? Icons.mic : Icons.mic_off, _toggleMic,
                          active: _micOn),
                      if (_video)
                        _control(
                            _camOn ? Icons.videocam : Icons.videocam_off,
                            _toggleCam,
                            active: _camOn),
                      _control(
                          _speakerOn ? Icons.volume_up : Icons.volume_down,
                          _toggleSpeaker,
                          active: _speakerOn),
                      _control(Icons.call_end, _hangUp, color: Colors.red),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
