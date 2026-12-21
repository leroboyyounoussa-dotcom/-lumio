import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/errors.dart';
import '../../core/widgets.dart';
import 'auth_repository.dart';

class VerifyScreen extends StatefulWidget {
  final String email;
  const VerifyScreen({super.key, required this.email});

  @override
  State<VerifyScreen> createState() => _VerifyScreenState();
}

class _VerifyScreenState extends State<VerifyScreen> {
  static const _cooldown = 60;
  final _code = TextEditingController();
  final _repo = AuthRepository();
  Timer? _timer;
  int _left = _cooldown;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    _left = _cooldown;
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() {
        if (_left <= 1) {
          _left = 0;
          t.cancel();
        } else {
          _left--;
        }
      });
    });
  }

  Future<void> _verify() async {
    if (_code.text.length != 6) {
      showError(context, 'Entrez le code à 6 chiffres.');
      return;
    }
    setState(() => _loading = true);
    try {
      await _repo.verifySignup(widget.email, _code.text.trim());
      if (!mounted) return;
      // La session est creee : AuthGate affiche l'application.
      Navigator.of(context).popUntil((r) => r.isFirst);
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _resend() async {
    try {
      await _repo.resendCode(widget.email);
      if (!mounted) return;
      _startTimer();
      showInfo(context, 'Un nouveau code a été envoyé.');
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthShell(
      showBack: true,
      title: 'Vérifiez votre e-mail',
      subtitle: 'Entrez le code à 6 chiffres envoyé à ${widget.email}.',
      child: Column(
        children: [
          TextField(
            controller: _code,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            maxLength: 6,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: const TextStyle(
                fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: 12),
            decoration: const InputDecoration(counterText: '', hintText: '------'),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _loading ? null : _verify,
            child: _loading
                ? const SizedBox(
                    height: 22,
                    width: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5))
                : const Text('Valider'),
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: _left == 0 ? _resend : null,
            child: Text(_left == 0
                ? 'Renvoyer le code'
                : 'Renvoyer le code dans ${_left}s'),
          ),
        ],
      ),
    );
  }
}
