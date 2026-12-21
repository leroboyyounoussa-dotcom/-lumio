import 'package:flutter/material.dart';

import '../../core/theme.dart';
import 'coming_soon_page.dart';
import 'profile_page.dart';

/// Coque principale : barre de navigation a 5 boutons.
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;

  void _openPublish() {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => const Scaffold(
        body: ComingSoonPage(
            icon: Icons.add_circle_outline,
            title: 'Publier une vidéo',
            step: 'Étape 5'),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: const [
          ComingSoonPage(
              icon: Icons.home_rounded, title: 'Accueil vidéos', step: 'Étape 5'),
          ComingSoonPage(
              icon: Icons.chat_bubble_rounded, title: 'Messages', step: 'Étape 6'),
          SizedBox.shrink(),
          ComingSoonPage(
              icon: Icons.people_rounded, title: 'Abonnements', step: 'Étape 4'),
          ProfilePage(),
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
