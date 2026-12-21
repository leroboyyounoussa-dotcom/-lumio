import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/errors.dart';
import '../../core/widgets.dart';
import 'auth_repository.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _repo = AuthRepository();
  bool _codeSent = false;
  bool _loading = false;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    if (!_email.text.contains('@')) {
      showError(context, 'Adresse e-mail invalide.');
      return;
    }
    setState(() => _loading = true);
    try {
      await _repo.sendRecoveryCode(_email.text);
      if (!mounted) return;
      setState(() => _codeSent = true);
      showInfo(context, 'Code envoyé. Vérifiez votre boîte mail.');
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _reset() async {
    if (_code.text.length != 6) {
      showError(context, 'Entrez le code à 6 chiffres.');
      return;
    }
    if (_password.text.length < 8) {
      showError(context, 'Mot de passe : 8 caractères minimum.');
      return;
    }
    setState(() => _loading = true);
    try {
      await _repo.resetPassword(
        email: _email.text,
        code: _code.text.trim(),
        newPassword: _password.text,
      );
      if (!mounted) return;
      Navigator.of(context).popUntil((r) => r.isFirst);
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthShell(
      showBack: true,
      title: 'Mot de passe oublié',
      subtitle: _codeSent
          ? 'Entrez le code reçu et choisissez un nouveau mot de passe.'
          : 'Nous vous enverrons un code de récupération par e-mail.',
      child: Column(
        children: [
          TextField(
            controller: _email,
            enabled: !_codeSent,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
                hintText: 'Adresse Gmail', prefixIcon: Icon(Icons.mail_outline)),
          ),
          if (_codeSent) ...[
            const SizedBox(height: 14),
            TextField(
              controller: _code,
              keyboardType: TextInputType.number,
              maxLength: 6,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                  counterText: '',
                  hintText: 'Code à 6 chiffres',
                  prefixIcon: Icon(Icons.pin_outlined)),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _password,
              obscureText: true,
              decoration: const InputDecoration(
                  hintText: 'Nouveau mot de passe',
                  prefixIcon: Icon(Icons.lock_outline)),
            ),
          ],
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _loading ? null : (_codeSent ? _reset : _sendCode),
            child: _loading
                ? const SizedBox(
                    height: 22,
                    width: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5))
                : Text(_codeSent ? 'Changer le mot de passe' : 'Envoyer le code'),
          ),
        ],
      ),
    );
  }
}
