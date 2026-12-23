import 'package:flutter/material.dart';

import '../auth/auth_repository.dart';

/// Affiche quand l'administrateur a suspendu le compte.
class BannedScreen extends StatelessWidget {
  const BannedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.block, size: 72, color: cs.error),
                const SizedBox(height: 20),
                const Text('Compte suspendu',
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                Text(
                  "Votre compte a été suspendu car il ne respecte pas les règles de l'application. "
                  "Contactez l'administrateur si vous pensez qu'il s'agit d'une erreur.",
                  textAlign: TextAlign.center,
                  style: TextStyle(color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 28),
                OutlinedButton.icon(
                  onPressed: () => AuthRepository().signOut(),
                  icon: const Icon(Icons.logout),
                  label: const Text('Se déconnecter'),
                  style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(50)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
