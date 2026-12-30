import '../../domain/sharing/social.dart';
import '../plan/shared/shared_format.dart' show firstName;

/// Who likes it, next to a heart (D-310): "You, Sam and 3 others", "Sam",
/// "4 people"; empty when nobody does. Two friends at most by name.
String likesText(RecipeLikes likes) {
  if (likes.count <= 0) return '';
  final names = [
    if (likes.mine) 'You',
    for (final f in likes.friends.take(2)) firstName(f),
  ];
  final others = likes.count - names.length;
  if (names.isEmpty) return others == 1 ? '1 person' : '$others people';
  final parts = [
    ...names,
    if (others == 1) '1 other' else if (others > 1) '$others others',
  ];
  return parts.length == 1
      ? parts.single
      : '${parts.sublist(0, parts.length - 1).join(', ')} and ${parts.last}';
}

/// How long ago, short: "now", "5 min", "3 h", "2 d", then "Jan 5"
/// ([date] writes that).
String agoText(DateTime at, DateTime now, String Function(DateTime) date) {
  final gone = now.difference(at);
  if (gone.inMinutes < 1) return 'now';
  if (gone.inHours < 1) return '${gone.inMinutes} min';
  if (gone.inDays < 1) return '${gone.inHours} h';
  if (gone.inDays < 7) return '${gone.inDays} d';
  return date(at.toLocal());
}

/// "1,240" as "1.2k": a tile has no room for more.
String shortCount(int n) => n < 1000
    ? '$n'
    : '${(n / 1000).toStringAsFixed(n < 10000 ? 1 : 0).replaceFirst('.0', '')}k';
