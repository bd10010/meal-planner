/// "45 min", "1 h", "1 h 15 min", "2 days".
String formatMinutes(int minutes) {
  if (minutes < 60) return '$minutes min';
  if (minutes < 48 * 60) {
    final h = minutes ~/ 60, m = minutes % 60;
    return m == 0 ? '$h h' : '$h h $m min';
  }
  final days = minutes ~/ (24 * 60);
  final h = (minutes % (24 * 60)) ~/ 60;
  return h == 0 ? '$days days' : '$days days $h h';
}

/// Timer length: "45 s", "5 min", "1 h 5 min", "12 min 30 s".
String formatSeconds(int seconds) {
  if (seconds < 60) return '$seconds s';
  final m = seconds ~/ 60, s = seconds % 60;
  if (s == 0) return formatMinutes(m);
  return m < 60 ? '$m min $s s' : formatMinutes(m);
}
