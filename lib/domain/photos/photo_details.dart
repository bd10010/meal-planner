import 'dart:typed_data';

/// The picture in [bytes] without what a camera writes next to it: where
/// and when it was taken, and with what (L-370). Which way up it goes stays,
/// and its colors. A kind of file other than JPEG and PNG comes back as it
/// is; image_picker makes one of those two of everything it can read.
Uint8List withoutPhotoDetails(Uint8List bytes) {
  if (bytes.length > 4 && bytes[0] == 0xff && bytes[1] == 0xd8) {
    return _jpeg(bytes);
  }
  const png = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];
  if (_startsWith(bytes, 0, png)) return _png(bytes);
  return bytes;
}

bool _startsWith(Uint8List bytes, int at, List<int> what) {
  if (bytes.length < at + what.length) return false;
  for (var i = 0; i < what.length; i++) {
    if (bytes[at + i] != what[i]) return false;
  }
  return true;
}

final _exif = 'Exif\u0000\u0000'.codeUnits;
final _colors = 'ICC_PROFILE'.codeUnits;

Uint8List _jpeg(Uint8List bytes) {
  final kept = BytesBuilder(copy: false);
  var turned = 1;
  var at = 2;
  while (at + 4 <= bytes.length && bytes[at] == 0xff) {
    final marker = bytes[at + 1];
    // Any number of 0xff may come before a marker.
    if (marker == 0xff) {
      at++;
      continue;
    }
    // The picture itself, to the end.
    if (marker == 0xda) break;
    final end = at + 2 + (bytes[at + 2] << 8 | bytes[at + 3]);
    if (end > bytes.length) break;
    if (marker == 0xe1 && _startsWith(bytes, at + 4, _exif)) {
      turned = _orientation(Uint8List.sublistView(bytes, at + 10, end));
    }
    // 0xe0 to 0xef: what programs add; 0xfe: a comment. Of those the
    // decoder needs JFIF, the color profile and Adobe's.
    final extra = marker >= 0xe0 && marker <= 0xef || marker == 0xfe;
    final needed =
        marker == 0xe0 ||
        marker == 0xee ||
        (marker == 0xe2 && _startsWith(bytes, at + 4, _colors));
    if (!extra || needed) kept.add(Uint8List.sublistView(bytes, at, end));
    at = end;
  }
  return (BytesBuilder(copy: false)
        ..add(const [0xff, 0xd8])
        ..add(turned == 1 ? const [] : _onlyOrientation(turned))
        ..add(kept.takeBytes())
        ..add(Uint8List.sublistView(bytes, at)))
      .takeBytes();
}

/// Which way up, 1 to 8, from the Exif data in [tiff]; 1: as it is.
int _orientation(Uint8List tiff) {
  if (tiff.length < 8) return 1;
  final data = ByteData.sublistView(tiff);
  final endian = tiff[0] == 0x49 ? Endian.little : Endian.big;
  final start = data.getUint32(4, endian);
  if (start + 2 > tiff.length) return 1;
  final count = data.getUint16(start, endian);
  for (var i = 0; i < count; i++) {
    final entry = start + 2 + i * 12;
    if (entry + 12 > tiff.length) return 1;
    if (data.getUint16(entry, endian) != 0x0112) continue;
    final value = data.getUint16(entry + 8, endian);
    return value >= 1 && value <= 8 ? value : 1;
  }
  return 1;
}

/// Exif data that says nothing but which way up.
List<int> _onlyOrientation(int value) => [
  0xff, 0xe1, 0, 34, ..._exif, //
  0x4d, 0x4d, 0, 42, 0, 0, 0, 8, // big-endian, the list starts at 8
  0, 1, 0x01, 0x12, 0, 3, 0, 0, 0, 1, 0, value, 0, 0, // one entry
  0, 0, 0, 0, // no more lists
];

Uint8List _png(Uint8List bytes) {
  final out = BytesBuilder(copy: false)
    ..add(Uint8List.sublistView(bytes, 0, 8));
  final data = ByteData.sublistView(bytes);
  var at = 8;
  while (at + 12 <= bytes.length) {
    final end = at + 12 + data.getUint32(at);
    if (end > bytes.length) break;
    final kind = String.fromCharCodes(bytes, at + 4, at + 8);
    if (!const {'eXIf', 'tEXt', 'iTXt', 'zTXt', 'tIME'}.contains(kind)) {
      out.add(Uint8List.sublistView(bytes, at, end));
    }
    at = end;
  }
  out.add(Uint8List.sublistView(bytes, at));
  return out.takeBytes();
}
