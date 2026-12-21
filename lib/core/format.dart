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
