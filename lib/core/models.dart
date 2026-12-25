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
      case 'call':
        return '📞 Appel';
      default:
        return '';
    }
  }
}

class VideoItem {
  final String id;
  final String userId;
  final String videoUrl;
  final String? coverUrl;
  final String description;
  final List<String> hashtags;
  final int views;
  final int likes;
  final int comments;
  final int shares;
  final DateTime createdAt;
  final String username;
  final String fullName;
  final String? avatarUrl;
  final bool likedByMe;
  final bool isFollowing;

  const VideoItem({
    required this.id,
    required this.userId,
    required this.videoUrl,
    required this.coverUrl,
    required this.description,
    required this.hashtags,
    required this.views,
    required this.likes,
    required this.comments,
    required this.shares,
    required this.createdAt,
    required this.username,
    required this.fullName,
    required this.avatarUrl,
    required this.likedByMe,
    required this.isFollowing,
  });

  factory VideoItem.fromMap(Map<String, dynamic> m) {
    return VideoItem(
      id: m['id'] as String,
      userId: m['user_id'] as String,
      videoUrl: m['video_url'] as String,
      coverUrl: m['cover_url'] as String?,
      description: (m['description'] as String?) ?? '',
      hashtags: ((m['hashtags'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      views: (m['views_count'] as num?)?.toInt() ?? 0,
      likes: (m['likes_count'] as num?)?.toInt() ?? 0,
      comments: (m['comments_count'] as num?)?.toInt() ?? 0,
      shares: (m['shares_count'] as num?)?.toInt() ?? 0,
      createdAt: DateTime.parse(m['created_at'] as String).toLocal(),
      username: (m['username'] as String?) ?? '',
      fullName: (m['full_name'] as String?) ?? '',
      avatarUrl: m['avatar_url'] as String?,
      likedByMe: (m['liked_by_me'] as bool?) ?? false,
      isFollowing: (m['is_following'] as bool?) ?? false,
    );
  }

  VideoItem copyWith({
    int? views,
    int? likes,
    int? comments,
    int? shares,
    bool? likedByMe,
    bool? isFollowing,
  }) {
    return VideoItem(
      id: id,
      userId: userId,
      videoUrl: videoUrl,
      coverUrl: coverUrl,
      description: description,
      hashtags: hashtags,
      views: views ?? this.views,
      likes: likes ?? this.likes,
      comments: comments ?? this.comments,
      shares: shares ?? this.shares,
      createdAt: createdAt,
      username: username,
      fullName: fullName,
      avatarUrl: avatarUrl,
      likedByMe: likedByMe ?? this.likedByMe,
      isFollowing: isFollowing ?? this.isFollowing,
    );
  }
}
