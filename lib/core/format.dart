String _two(int n) => n.toString().padLeft(2, '0');

String hhmm(DateTime d) => '${_two(d.hour)}:${_two(d.minute)}';

bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

bool _isYesterday(DateTime d) =>
    sameDay(d, DateTime.now().subtract(const Duration(days: 1)));

/// Heure pour aujourd'hui, "Hier", sinon jj/mm.
String shortStamp(DateTime d) {
  if (sameDay(d, DateTime.now())) return hhmm(d);
  if (_isYesterday(d)) return 'Hier';
  return '${_two(d.day)}/${_two(d.month)}';
}

String dayLabel(DateTime d) {
  if (sameDay(d, DateTime.now())) return "Aujourd'hui";
  if (_isYesterday(d)) return 'Hier';
  return '${_two(d.day)}/${_two(d.month)}/${d.year}';
}

/// "En ligne" si l'utilisateur a donne signe de vie il y a moins de 75 s.
String presenceLabel(DateTime? lastSeen) {
  if (lastSeen == null) return '';
  final diff = DateTime.now().difference(lastSeen);
  if (diff.inSeconds < 75) return 'En ligne';
  if (sameDay(lastSeen, DateTime.now())) return 'Vu à ${hhmm(lastSeen)}';
  if (_isYesterday(lastSeen)) return 'Vu hier à ${hhmm(lastSeen)}';
  return 'Vu le ${_two(lastSeen.day)}/${_two(lastSeen.month)}';
}

/// 1200 -> 1.2k, 3400000 -> 3.4M
String compact(int n) {
  String s;
  if (n >= 1000000) {
    s = '${(n / 1000000).toStringAsFixed(n >= 10000000 ? 0 : 1)}M';
  } else if (n >= 1000) {
    s = '${(n / 1000).toStringAsFixed(n >= 10000 ? 0 : 1)}k';
  } else {
    s = '$n';
  }
  return s.replaceFirst(RegExp(r'\.0(?=[kM])'), '');
}

String timeAgo(DateTime d) {
  final diff = DateTime.now().difference(d);
  if (diff.inMinutes < 1) return "à l'instant";
  if (diff.inMinutes < 60) return 'il y a ${diff.inMinutes} min';
  if (diff.inHours < 24) return 'il y a ${diff.inHours} h';
  if (diff.inDays < 7) return 'il y a ${diff.inDays} j';
  return '${_two(d.day)}/${_two(d.month)}/${d.year}';
}

String mmss(int seconds) {
  final m = seconds ~/ 60;
  final s = seconds % 60;
  return '$m:${_two(s)}';
}

String fileSize(int bytes) {
  if (bytes >= 1048576) return '${(bytes / 1048576).toStringAsFixed(1)} Mo';
  if (bytes >= 1024) return '${(bytes / 1024).toStringAsFixed(0)} Ko';
  return '$bytes o';
}

String dateTimeLabel(DateTime d) =>
    '${_two(d.day)}/${_two(d.month)}/${d.year} ${hhmm(d)}';
