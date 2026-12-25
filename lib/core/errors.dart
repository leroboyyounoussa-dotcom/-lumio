import 'package:supabase_flutter/supabase_flutter.dart';

class AuthFailure implements Exception {
  final String message;
  const AuthFailure(this.message);
  @override
  String toString() => message;
}

String friendlyError(Object e) {
  if (e is AuthFailure) return e.message;
  if (e is AuthException) {
    final m = e.message.toLowerCase();
    if (m.contains('invalid login')) return 'E-mail ou mot de passe incorrect.';
    if (m.contains('not confirmed')) return 'Adresse e-mail non vérifiée.';
    if (m.contains('already registered')) {
      return 'Cette adresse e-mail est déjà utilisée.';
    }
    if (m.contains('database error')) {
      return 'Inscription impossible : ce numéro est peut-être déjà utilisé ou les informations sont invalides.';
    }
    if (m.contains('rate limit') || m.contains('too many') || m.contains('seconds')) {
      return 'Trop de tentatives. Réessayez dans quelques instants.';
    }
    if (m.contains('expired') || m.contains('invalid')) {
      return 'Code invalide ou expiré.';
    }
    if (m.contains('password')) {
      return 'Mot de passe refusé (8 caractères minimum).';
    }
    return 'Erreur : ${e.message}';
  }
  if (e is FunctionException) {
    final d = e.details;
    if (d is Map && d['error'] is String) return d['error'] as String;
    return 'Service indisponible. Réessayez plus tard.';
  }
  if (e is PostgrestException) {
    if (e.code == 'P0001') return e.message;
    if (e.code == '23505') return 'Cet identifiant est déjà utilisé.';
    if (e.code == '42501') return 'Action non autorisée.';
    return 'Erreur serveur : ${e.message}';
  }
  final s = e.toString();
  if (s.contains('SocketException') || s.contains('ClientException')) {
    return 'Connexion impossible. Vérifiez votre accès Internet.';
  }
  return 'Une erreur est survenue. Réessayez.';
}
