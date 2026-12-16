import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:meal_planner/data/import/recipe_importer.dart';
import 'package:meal_planner/data/photos/photo_store.dart';
import 'package:meal_planner/data/providers.dart';

import '../helpers.dart';

/// The first bytes of a JPEG: enough for the importer's check.
final jpeg = [0xFF, 0xD8, 0xFF, 0xE0, 0, 0x10, 0x4A, 0x46, 0x49, 0x46];

/// A recipe page for [MockClient]s, with its photo at /photo.jpg.
String recipePage({String name = 'Weeknight Chili', String? image}) =>
    '<html><head><script type="application/ld+json">${jsonEncode({
      '@type': 'Recipe',
      'name': name,
      'image': image ?? 'https://site.example/photo.jpg',
      'recipeCuisine': 'Mexican',
      'recipeCategory': 'Dinner',
      'recipeYield': '4 servings',
      'recipeIngredient': ['1 lb ground beef', '2–3 tbsp chili powder'],
      'recipeInstructions': [
        {'@type': 'HowToStep', 'text': 'Brown the beef.'},
        {'@type': 'HowToStep', 'text': 'Simmer 30 minutes.'},
      ],
    })}</script></head><body></body></html>';

http.Response htmlResponse(String body, {int status = 200}) =>
    http.Response.bytes(
      utf8.encode(body),
      status,
      headers: {'content-type': 'text/html; charset=utf-8'},
    );

void main() {
  late AppDatabase db;
  late Directory docs;
  late List<Tag> tags;

  setUp(() async {
    db = testDatabase();
    docs = Directory.systemTemp.createTempSync('importer_test_');
    tags = await TagRepository(db).watchTags().first;
  });

  tearDown(() async {
    await db.close();
    docs.deleteSync(recursive: true);
  });

  RecipeImporter importer(MockClientHandler handler) =>
      RecipeImporter(client: MockClient(handler), photos: PhotoStore(docs));

  final link = Uri.parse('https://site.example/chili');

  test('imports a recipe with its photo and tags', () async {
    final asked = <Uri>[];
    final result = await importer((req) async {
      asked.add(req.url);
      expect(req.headers['User-Agent'], startsWith('MealPlanner/'));
      return req.url.path == '/photo.jpg'
          ? http.Response.bytes(jpeg, 200)
          : htmlResponse(recipePage());
    }).importFrom(link, tags: tags);

    final d = result.draft;
    expect(result.complete, isTrue);
    expect(result.photoMissed, isFalse);
    expect(d.title, 'Weeknight Chili');
    expect(d.servings, 4);
    expect(d.ingredients[1].rawText, '2–3 tbsp chili powder');
    expect(d.steps.map((s) => s.text), [
      'Brown the beef.',
      'Simmer 30 minutes.',
    ]);
    expect(d.sourceUrl, 'https://site.example/chili');
    expect(asked.map((u) => u.path), ['/chili', '/photo.jpg']);

    // The photo is in the app's folder, ready for the editor.
    expect(d.coverPhoto, matches(RegExp(r'^photos/.+\.jpg$')));
    expect(PhotoStore(docs).file(d.coverPhoto!).readAsBytesSync(), jpeg);

    final names = {for (final t in tags) t.id: t.name};
    expect(d.tagIds.map((id) => names[id]).toSet(), {'Mexican', 'Dinner'});
  });

  test('UTF-8 pages without a declared charset keep their ½ and –', () async {
    final result = await importer(
      (req) async => req.url.path == '/photo.jpg'
          ? http.Response('', 404)
          : http.Response.bytes(
              utf8.encode(recipePage(name: 'Chili – ½ batch')),
              200,
              headers: {'content-type': 'text/html'},
            ),
    ).importFrom(link, tags: tags);
    expect(result.draft.title, 'Chili – ½ batch');
  });

  test('a photo that is not an image the app can show is skipped', () async {
    final result = await importer(
      (req) async => req.url.path == '/photo.jpg'
          ? http.Response('<svg></svg>', 200)
          : htmlResponse(recipePage()),
    ).importFrom(link, tags: tags);
    expect(result.draft.coverPhoto, isNull);
    expect(result.photoMissed, isTrue);
    expect(Directory('${docs.path}/photos').existsSync(), isFalse);
  });

  test('http links are fetched over https', () async {
    final asked = <Uri>[];
    await importer((req) async {
      asked.add(req.url);
      return htmlResponse(recipePage(image: 'http://site.example/photo.jpg'));
    }).importFrom(Uri.parse('http://site.example/chili'), tags: tags);
    expect(asked.map((u) => u.scheme), ['https', 'https']);
  });

  test('a site that refuses apps gets a clear message', () async {
    final failure = importer(
      (req) async => htmlResponse('<title>Access Denied</title>', status: 403),
    ).importFrom(Uri.parse('https://www.allrecipes.com/recipe/1'), tags: tags);
    await expectLater(
      failure,
      throwsA(
        isA<ImportFailure>().having(
          (e) => e.message,
          'message',
          allOf(contains('allrecipes.com'), contains('403')),
        ),
      ),
    );
  });

  test('a missing page and no connection', () async {
    await expectLater(
      importer(
        (req) async => htmlResponse('', status: 404),
      ).importFrom(link, tags: tags),
      throwsA(
        isA<ImportFailure>().having(
          (e) => e.message,
          'message',
          contains("doesn't exist"),
        ),
      ),
    );
    await expectLater(
      importer(
        (req) async => throw http.ClientException('Failed host lookup'),
      ).importFrom(link, tags: tags),
      throwsA(
        isA<ImportFailure>().having(
          (e) => e.message,
          'message',
          contains("Couldn't reach site.example"),
        ),
      ),
    );
  });

  test('a page with nothing to import fails', () async {
    await expectLater(
      importer(
        (req) async => htmlResponse('<html><body>Hello</body></html>'),
      ).importFrom(link, tags: tags),
      throwsA(isA<ImportFailure>()),
    );
  });

  test('importFromPage reads HTML from the in-app browser, photo and tags '
      'included; a page without ingredients or steps gives null', () async {
    final asked = <Uri>[];
    final reader = importer((req) async {
      asked.add(req.url);
      return http.Response.bytes(jpeg, 200);
    });
    final result = await reader.importFromPage(recipePage(), link, tags: tags);
    expect(result!.draft.title, 'Weeknight Chili');
    expect(result.draft.sourceUrl, '$link');
    expect(result.draft.tagIds, hasLength(2));
    expect(result.draft.coverPhoto, isNotNull);
    // Only the photo was fetched: the page came from the browser.
    expect(asked, [Uri.parse('https://site.example/photo.jpg')]);

    const titleOnly =
        '<html><head><meta property="og:title" content="Chili ideas">'
        '</head><body></body></html>';
    expect(await reader.importFromPage(titleOnly, link, tags: tags), isNull);
    expect(
      await reader.importFromPage('<p>Hello</p>', link, tags: tags),
      isNull,
    );
    expect(asked, hasLength(1));
  });

  test('failures say whether the in-app browser might help', () async {
    Future<bool> browsable(MockClientHandler handler) async {
      try {
        await importer(handler).importFrom(link, tags: tags);
      } on ImportFailure catch (e) {
        return e.browsable;
      }
      fail('no failure');
    }

    expect(
      await browsable((req) async => htmlResponse('', status: 403)),
      isTrue,
    );
    expect(
      await browsable((req) async => htmlResponse('', status: 500)),
      isTrue,
    );
    expect(await browsable((req) async => htmlResponse('<p>Hi</p>')), isTrue);
    expect(
      await browsable((req) async => htmlResponse('', status: 404)),
      isFalse,
    );
    expect(
      await browsable(
        (req) async => throw http.ClientException('Failed host lookup'),
      ),
      isFalse,
    );
  });

  test("a photo server that doesn't answer is given up on soon, and the "
      'recipe comes without the photo', () async {
    final never = Completer<http.Response>();
    final result = await RecipeImporter(
      client: MockClient(
        (req) => req.url.path == '/photo.jpg'
            ? never.future
            : Future.value(htmlResponse(recipePage())),
      ),
      photos: PhotoStore(docs),
      photoAnswerTimeout: const Duration(milliseconds: 50),
    ).importFrom(link, tags: tags);
    expect(result.draft.title, 'Weeknight Chili');
    expect(result.draft.coverPhoto, isNull);
    expect(result.photoMissed, isTrue);
  });

  test('imageExtension knows the formats the app can show', () {
    expect(imageExtension(jpeg), '.jpg');
    expect(imageExtension([0x89, 0x50, 0x4E, 0x47, 0x0D]), '.png');
    expect(imageExtension(ascii.encode('GIF89a')), '.gif');
    expect(
      imageExtension(ascii.encode('RIFF\x00\x00\x00\x00WEBPVP8 ')),
      '.webp',
    );
    expect(imageExtension(ascii.encode('<svg')), isNull);
    expect(imageExtension([]), isNull);
  });
}
