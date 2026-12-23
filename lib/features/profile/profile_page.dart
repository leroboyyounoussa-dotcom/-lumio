import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models.dart';
import '../../core/theme.dart';
import '../../core/events.dart';
import '../../core/session_info.dart';
import '../admin/admin_dashboard_screen.dart';
import '../auth/auth_repository.dart';
import '../safety/blocked_users_screen.dart';
import '../video/video_grid.dart';
import 'edit_profile_screen.dart';
import 'profile_repository.dart';
import 'profile_widgets.dart';

/// Mon profil. Les videos publiees s'afficheront ici a l'etape 5.
class ProfilePage extends ConsumerStatefulWidget {
  const ProfilePage({super.key});

  @override
  ConsumerState<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends ConsumerState<ProfilePage> {
  final _repo = ProfileRepository();
  late Future<Profile> _future;

  @override
  void initState() {
    super.initState();
    _future = _repo.getProfile(_repo.myId);
    videosChanged.addListener(_reload);
  }

  @override
  void dispose() {
    videosChanged.removeListener(_reload);
    super.dispose();
  }

  void _reload() {
    if (!mounted) return;
    setState(() => _future = _repo.getProfile(_repo.myId));
  }

  Future<void> _edit(Profile p) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => EditProfileScreen(profile: p)),
    );
    if (changed == true) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final mode = ref.watch(themeModeProvider);
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: () async => _reload(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(20),
          children: [
            FutureBuilder<Profile>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (snap.hasError) {
                  return Column(
                    children: [
                      Text('Profil indisponible.',
                          style: TextStyle(color: cs.error)),
                      TextButton(
                          onPressed: _reload, child: const Text('Réessayer')),
                    ],
                  );
                }
                final p = snap.data!;
                return Column(
                  children: [
                    UserAvatar(url: p.avatarUrl, name: p.fullName, radius: 48),
                    const SizedBox(height: 12),
                    Text(p.fullName,
                        style: Theme.of(context)
                            .textTheme
                            .titleLarge
                            ?.copyWith(fontWeight: FontWeight.w800)),
                    Text('@${p.username}',
                        style: TextStyle(color: cs.onSurfaceVariant)),
                    if (p.bio.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(p.bio, textAlign: TextAlign.center),
                    ],
                    const SizedBox(height: 16),
                    StatsRow(profile: p),
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: () => _edit(p),
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('Modifier le profil'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(46),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                    const SizedBox(height: 20),
                    VideoGrid(userId: p.id),
                  ],
                );
              },
            ),
            const SizedBox(height: 24),
            Text('Apparence',
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment(
                    value: ThemeMode.system,
                    label: Text('Auto'),
                    icon: Icon(Icons.brightness_auto)),
                ButtonSegment(
                    value: ThemeMode.light,
                    label: Text('Clair'),
                    icon: Icon(Icons.light_mode)),
                ButtonSegment(
                    value: ThemeMode.dark,
                    label: Text('Sombre'),
                    icon: Icon(Icons.dark_mode)),
              ],
              selected: {mode},
              onSelectionChanged: (s) =>
                  ref.read(themeModeProvider.notifier).set(s.first),
            ),
            const SizedBox(height: 12),
            ValueListenableBuilder<bool>(
              valueListenable: SessionInfo.isAdmin,
              builder: (context, isAdmin, _) => isAdmin
                  ? ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.admin_panel_settings_outlined,
                          color: cs.primary),
                      title: const Text('Administration',
                          style: TextStyle(fontWeight: FontWeight.w700)),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => const AdminDashboardScreen())),
                    )
                  : const SizedBox.shrink(),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.block),
              title: const Text('Utilisateurs bloqués'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => const BlockedUsersScreen())),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => AuthRepository().signOut(),
              icon: const Icon(Icons.logout),
              label: const Text('Se déconnecter'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
