class Profile {
  final String id;
  final String username;
  final String fullName;
  final String? avatarUrl;
  final String bio;
  final int followers;
  final int following;
  final int videos;
  final DateTime? lastSeen;

  const Profile({
    required this.id,
    required this.username,
    required this.fullName,
    required this.avatarUrl,
    required this.bio,
    required this.followers,
    required this.following,
    required this.videos,
    this.lastSeen,
  });

  factory Profile.fromMap(Map<String, dynamic> m) {
    final ls = m['last_seen'] as String?;
    return Profile(
      id: m['id'] as String,
      username: m['username'] as String,
      fullName: m['full_name'] as String,
      avatarUrl: m['avatar_url'] as String?,
      bio: (m['bio'] as String?) ?? '',
      followers: (m['followers_count'] as num?)?.toInt() ?? 0,
      following: (m['following_count'] as num?)?.toInt() ?? 0,
      videos: (m['videos_count'] as num?)?.toInt() ?? 0,
      lastSeen: ls == null ? null : DateTime.tryParse(ls)?.toLocal(),
    );
  }
}

class ConversationSummary {
  final String id;
  final bool isGroup;
  final String title;
  final String? avatarUrl;
  final String? otherUserId;
  final String? lastContent;
  final String? lastType;
  final String? lastSenderId;
  final DateTime lastAt;
  final int unread;

  const ConversationSummary({
    required this.id,
    required this.isGroup,
    required this.title,
    required this.avatarUrl,
    required this.otherUserId,
    required this.lastContent,
    required this.lastType,
    required this.lastSenderId,
    required this.lastAt,
    required this.unread,
  });

  factory ConversationSummary.fromMap(Map<String, dynamic> m) {
    return ConversationSummary(
      id: m['conversation_id'] as String,
      isGroup: (m['is_group'] as bool?) ?? false,
      title: (m['title'] as String?) ?? 'Discussion',
      avatarUrl: m['avatar_url'] as String?,
      otherUserId: m['other_user_id'] as String?,
      lastContent: m['last_content'] as String?,
      lastType: m['last_type'] as String?,
      lastSenderId: m['last_sender_id'] as String?,
      lastAt: DateTime.parse(m['last_at'] as String).toLocal(),
      unread: (m['unread_count'] as num?)?.toInt() ?? 0,
    );
  }

  String get preview {
    switch (lastType) {
      case null:
        return 'Nouvelle discussion';
      case 'text':
        return lastContent ?? '';
      case 'image':
        return '📷 Photo';
      case 'video':
        return '🎥 Vidéo';
      case 'audio':
        return '🎤 Message vocal';
      case 'document':
        return '📄 Document';
      case 'sticker':
        return 'Autocollant';
      case 'deleted':
        return 'Message supprimé';
      default:
        return '';
    }
  }
}
