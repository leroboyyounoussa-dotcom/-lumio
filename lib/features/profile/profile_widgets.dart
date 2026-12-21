import 'package:flutter/material.dart';

import '../../core/models.dart';

class UserAvatar extends StatelessWidget {
  final String? url;
  final String name;
  final double radius;

  const UserAvatar({
    super.key,
    required this.url,
    required this.name,
    this.radius = 24,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final trimmed = name.trim();
    final initial = trimmed.isNotEmpty ? trimmed[0].toUpperCase() : '?';
    final hasImage = url != null && url!.isNotEmpty;
    return CircleAvatar(
      radius: radius,
      backgroundColor: cs.primaryContainer,
      foregroundImage: hasImage ? NetworkImage(url!) : null,
      child: Text(
        initial,
        style: TextStyle(
          fontSize: radius * 0.8,
          fontWeight: FontWeight.w800,
          color: cs.onPrimaryContainer,
        ),
      ),
    );
  }
}

class StatsRow extends StatelessWidget {
  final Profile profile;
  const StatsRow({super.key, required this.profile});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _Stat('${profile.followers}', 'Followers'),
        _Stat('${profile.following}', 'Abonnements'),
        _Stat('${profile.videos}', 'Vidéos'),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  final String value;
  final String label;
  const _Stat(this.value, this.label);

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(value,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        Text(label,
            style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ],
    );
  }
}

class UserTile extends StatelessWidget {
  final Profile profile;
  final bool isFollowing;
  final VoidCallback onTap;
  final VoidCallback onToggleFollow;

  const UserTile({
    super.key,
    required this.profile,
    required this.isFollowing,
    required this.onTap,
    required this.onToggleFollow,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const size = Size(96, 38);
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      leading: UserAvatar(url: profile.avatarUrl, name: profile.fullName),
      title: Text(profile.fullName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text('@${profile.username} · ${profile.followers} followers',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: cs.onSurfaceVariant)),
      trailing: isFollowing
          ? OutlinedButton(
              onPressed: onToggleFollow,
              style: OutlinedButton.styleFrom(minimumSize: size),
              child: const Text('Suivi'),
            )
          : FilledButton(
              onPressed: onToggleFollow,
              style: FilledButton.styleFrom(
                  minimumSize: size, textStyle: const TextStyle(fontSize: 14)),
              child: const Text('Suivre'),
            ),
    );
  }
}
