import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/photos/photo_details.dart';

/// Photos in posts don't say where they were taken (L-370).
void main() {
  Future<(int, int)> size(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    final image = (await codec.getNextFrame()).image;
    return (image.width, image.height);
  }

  /// The file as text, to look for words in.
  String text(Uint8List bytes) => latin1.decode(bytes);

  test('a JPEG loses its place, date, maker and comment, and stays the '
      'right way up', () async {
    expect(text(_jpeg), contains('SecretMaker'));
    expect(text(_jpeg), contains('2026:12:29'));
    expect(text(_jpeg), contains('SecretComment'));
    // Lying on its side: 16×8 in the file.
    expect(await size(_jpeg), (8, 16));

    final out = withoutPhotoDetails(_jpeg);
    expect(text(out), isNot(contains('Secret')));
    expect(text(out), isNot(contains('2026')));
    expect(await size(out), (8, 16));
    // Nothing left to take out.
    expect(withoutPhotoDetails(out), out);
  });

  test('a PNG loses its text and its place', () async {
    expect(text(_png), contains('Secret'));
    final out = withoutPhotoDetails(_png);
    expect(text(out), isNot(contains('Secret')));
    expect(text(out), isNot(contains('eXIf')));
    expect(await size(out), (16, 8));
  });

  test('cut off or something else: no crash', () {
    for (var n = 0; n < _jpeg.length; n++) {
      withoutPhotoDetails(Uint8List.sublistView(_jpeg, 0, n));
    }
    for (var n = 0; n < _png.length; n++) {
      withoutPhotoDetails(Uint8List.sublistView(_png, 0, n));
    }
    final other = Uint8List.fromList(utf8.encode('GIF89a and so on'));
    expect(withoutPhotoDetails(other), other);
  });
}

/// 16×8, turned a quarter (6), with a place and a date.
final _jpeg = base64Decode(
  '/9j/4AAQSkZJRgABAQAAAQABAAD/4QDERXhpZgAATU0AKgAAAAgAAwEPAAIAAAAMAAAAMgES'
  'AAMAAAABAAYAAIglAAQAAAABAAAAPgAAAABTZWNyZXRNYWtlcgAABQABAAIAAAACTgAAAAAC'
  'AAUAAAADAAAAgAADAAIAAAACRQAAAAAEAAUAAAADAAAAmAAdAAIAAAALAAAAsAAAAAAAAAA0'
  'AAAAAQAAABYAAAABAAAAGQAAAAIAAAAEAAAAAQAAADUAAAABAAAAVQAAAAIyMDI2OjEyOjI5'
  'AAD//gAPU2VjcmV0Q29tbWVudP/bAEMADQkKCwoIDQsKCw4ODQ8TIBUTEhITJxweFyAuKTEw'
  'LiktLDM6Sj4zNkY3LC1AV0FGTE5SU1IyPlphWlBgSlFST//bAEMBDg4OExETJhUVJk81LTVP'
  'T09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT//AABEI'
  'AAgAEAMBIgACEQEDEQH/xAAVAAEBAAAAAAAAAAAAAAAAAAAABP/EABQQAQAAAAAAAAAAAAAA'
  'AAAAAAD/xAAVAQEBAAAAAAAAAAAAAAAAAAAFBv/EABQRAQAAAAAAAAAAAAAAAAAAAAD/2gAM'
  'AwEAAhEDEQA/AIwASlf/2Q==',
);

/// 16×8, with a comment and a place.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAABAAAAAICAIAAAB/FOjAAAAAFXRFWHRDb21tZW50AFNlY3Jl'
  'dENvbW1lbnR9ZDQuAAAAvGVYSWZNTQAqAAAACAADAQ8AAgAAAAwAAAAyARIAAwAAAAEABgAA'
  'iCUABAAAAAEAAAA+AAAAAFNlY3JldE1ha2VyAAAFAAEAAgAAAAJOAAAAAAIABQAAAAMAAACA'
  'AAMAAgAAAAJFAAAAAAQABQAAAAMAAACYAB0AAgAAAAsAAACwAAAAAAAAADQAAAABAAAAFgAA'
  'AAEAAAAZAAAAAgAAAAQAAAABAAAANQAAAAEAAABVAAAAAjIwMjY6MTI6MjkAAFd0E70AAAAY'
  'SURBVHicYzwRIMJACmAiSTXDqAYGogAA15MBPKA1euEAAAAASUVORK5CYII=',
);
