import 'package:flutter/material.dart';

/// Page d'attente pour les modules construits dans les etapes suivantes.
class ComingSoonPage extends StatelessWidget {
  final IconData icon;
  final String title;
  final String step;

  const ComingSoonPage({
    super.key,
    required this.icon,
    required this.title,
    required this.step,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SafeArea(
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 64, color: cs.primary),
            const SizedBox(height: 16),
            Text(title,
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text('Module à venir ($step)',
                style: TextStyle(color: cs.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }
}
