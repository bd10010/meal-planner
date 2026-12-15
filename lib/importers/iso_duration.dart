/// Minutes in an ISO-8601 duration as recipe sites write them: "PT1H30M",
/// "P0DT0H20M", "PT90M", "PT0.5H", "PT45M30S" (seconds round to the nearest
/// minute). Null when it isn't one, or it comes to zero ("PT0M" is how many
/// sites say "unknown").
int? isoDurationMinutes(String? text) {
  if (text == null) return null;
  final m = _iso.firstMatch(text.trim().toUpperCase());
  if (m == null) return null;
  double part(int i) => double.tryParse(m.group(i) ?? '') ?? 0;
  final minutes =
      part(1) * 365 * 24 * 60 +
      part(2) * 30 * 24 * 60 +
      part(3) * 7 * 24 * 60 +
      part(4) * 24 * 60 +
      part(5) * 60 +
      part(6) +
      part(7) / 60;
  final rounded = minutes.round();
  return rounded > 0 ? rounded : null;
}

final _iso = RegExp(
  r'^P(?:([\d.]+)Y)?(?:([\d.]+)M)?(?:([\d.]+)W)?(?:([\d.]+)D)?'
  r'(?:T(?:([\d.]+)H)?(?:([\d.]+)M)?(?:([\d.]+)S)?)?$',
);

/// Minutes in a duration as recipes write it: ISO-8601 ("PT1H5M"), or text
/// ("1 hr 5 mins", "1 hour, 15 minutes", "10 minutes mins"). Null when
/// there's none, or it comes to zero.
int? durationMinutes(String? text) {
  if (text == null) return null;
  final iso = isoDurationMinutes(text);
  if (iso != null) return iso;
  final lower = text.toLowerCase();
  final h = RegExp(r'([\d.]+)\s*(?:h|hr|hrs|hour|hours)\b').firstMatch(lower);
  final m = RegExp(
    r'(\d+)\s*(?:m|min|mins|minute|minutes)\b',
  ).firstMatch(lower);
  if (h == null && m == null) return null;
  final minutes =
      (double.tryParse(h?.group(1) ?? '') ?? 0) * 60 +
      (int.tryParse(m?.group(1) ?? '') ?? 0);
  return minutes > 0 ? minutes.round() : null;
}
