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
