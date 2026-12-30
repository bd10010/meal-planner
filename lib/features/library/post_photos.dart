import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/providers.dart';
import '../../domain/photos/photo_details.dart';
import '../common/sheets.dart';
import '../recipe_edit/editor_parts.dart' show PhotoChoice, PhotoChoiceSheet;
import 'social_parts.dart';
import 'social_providers.dart';

/// Photos in posts, on Home (D-360) and on boards (D-370): the row while
/// writing, the ones in a post, and one of them full screen.

/// Gets a photo from the camera, or up to [max] from the gallery; empty when
/// nothing was picked. Replaced in tests, which have neither.
final postPhotoPickerProvider =
    Provider<Future<List<PostPhoto>> Function(ImageSource, {required int max})>(
      (ref) => (source, {required max}) async {
        // The editor's limits.
        const width = 1600.0, quality = 85;
        final picker = ImagePicker();
        final picked = source == ImageSource.camera
            ? [
                ?await picker.pickImage(
                  source: source,
                  maxWidth: width,
                  imageQuality: quality,
                ),
              ]
            : await picker.pickMultiImage(
                maxWidth: width,
                imageQuality: quality,
                limit: max,
              );
        return [
          for (final p in picked)
            (
              // The picker keeps where it was taken (L-370).
              bytes: withoutPhotoDetails(await p.readAsBytes()),
              extension: _extension(p.name),
            ),
        ];
      },
    );

/// [name]'s, when it's one the server takes.
String _extension(String name) {
  final dot = name.lastIndexOf('.');
  final ext = dot < 0 ? '' : name.substring(dot).toLowerCase();
  return const {'.jpg', '.jpeg', '.png', '.webp', '.gif'}.contains(ext)
      ? ext
      : '.jpg';
}

/// Asks "camera or gallery?" and gets the photos: [max] at most, though not
/// every phone's gallery keeps to it. Empty when nothing was picked.
Future<List<PostPhoto>> choosePhotos(
  BuildContext context,
  WidgetRef ref, {
  required int max,
}) async {
  final pick = ref.read(postPhotoPickerProvider);
  final choice = await showAppSheet<PhotoChoice>(
    context,
    builder: (_) => const PhotoChoiceSheet(hasPhoto: false),
  );
  if (choice == null) return const [];
  return pick(
    choice == PhotoChoice.camera ? ImageSource.camera : ImageSource.gallery,
    max: max,
  );
}

const _tile = 120.0;

/// The photos of a post being written, each with ×, then a button for
/// more while there's room for them.
class PhotoStrip extends StatelessWidget {
  const PhotoStrip({
    super.key,
    required this.photos,
    required this.max,
    required this.onAdd,
    required this.onRemove,
  });

  /// Each with a key of its own, so the others stay as they are when one
  /// goes.
  final List<({Object key, Widget image})> photos;
  final int max;

  /// Null while it's being sent.
  final VoidCallback? onAdd;
  final ValueChanged<int>? onRemove;

  @override
  Widget build(BuildContext context) {
    if (photos.isEmpty) {
      return OutlinedButton.icon(
        icon: const Icon(Icons.add_a_photo_outlined),
        label: const Text('Add photos'),
        onPressed: onAdd,
      );
    }
    final remove = onRemove;
    return SizedBox(
      height: _tile,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final (i, photo) in photos.indexed)
                  Padding(
                    key: ObjectKey(photo.key),
                    padding: const EdgeInsets.only(right: 8),
                    child: _PhotoTile(
                      image: photo.image,
                      number: i + 1,
                      onRemove: remove == null ? null : () => remove(i),
                    ),
                  ),
              ],
            ),
          ),
          // Beside the photos, not after them: always in sight.
          if (photos.length < max)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: SizedBox(
                width: 56,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    padding: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: onAdd,
                  child: const Icon(
                    Icons.add_a_photo_outlined,
                    semanticLabel: 'Add more photos',
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A photo picked just now, for [PhotoStrip].
class PickedPhoto extends StatelessWidget {
  const PickedPhoto(this.photo, {super.key});

  final PostPhoto photo;

  @override
  Widget build(BuildContext context) => Image.memory(
    photo.bytes,
    fit: BoxFit.cover,
    cacheWidth: 600,
    gaplessPlayback: true,
    errorBuilder: (_, _, _) =>
        const Center(child: Icon(Icons.image_outlined, size: 48)),
  );
}

/// One photo in the row, with × to take it out.
class _PhotoTile extends StatelessWidget {
  const _PhotoTile({
    required this.image,
    required this.number,
    required this.onRemove,
  });

  final Widget image;
  final int number;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: _tile,
    child: Stack(
      fit: StackFit.expand,
      children: [
        Semantics(
          image: true,
          label: 'Photo $number',
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: image,
          ),
        ),
        Align(
          alignment: Alignment.topRight,
          child: IconButton(
            tooltip: 'Remove photo $number',
            // White on dark in both themes: it lies on a photo.
            icon: const DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.black54,
                shape: BoxShape.circle,
              ),
              child: Padding(
                padding: EdgeInsets.all(4),
                child: Icon(Icons.close, size: 18, color: Colors.white),
              ),
            ),
            onPressed: onRemove,
          ),
        ),
      ],
    ),
  );
}

/// "2/4", on a photo.
class PhotoCount extends StatelessWidget {
  const PhotoCount(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          child: Text(
            text,
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(color: Colors.white),
          ),
        ),
      ),
    ),
  );
}

/// A post's photos, one at a time (D-360): swipe for the next, with "2/4"
/// in the corner. Without [onTap], a tap goes to what's around it.
class PostPhotos extends StatefulWidget {
  const PostPhotos({
    super.key,
    required this.photos,
    required this.title,
    this.colorKey,
    this.onTap,
  });

  /// One or more, in the bucket.
  final List<String> photos;
  final String title;
  final String? colorKey;

  /// With which photo was tapped.
  final ValueChanged<int>? onTap;

  @override
  State<PostPhotos> createState() => _PostPhotosState();
}

class _PostPhotosState extends State<PostPhotos> {
  // Scrolled far away and back, it starts at the first again, as `_at` does.
  final _controller = PageController(keepPage: false);
  int _at = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _photo(int i) {
    final photo = Semantics(
      image: true,
      button: widget.onTap != null,
      label: widget.photos.length == 1
          ? 'Photo'
          : 'Photo ${i + 1} of ${widget.photos.length}',
      child: RemotePhoto(
        remote: widget.photos[i],
        title: widget.title,
        colorKey: widget.colorKey,
      ),
    );
    final onTap = widget.onTap;
    return onTap == null
        ? photo
        : GestureDetector(onTap: () => onTap(i), child: photo);
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.photos.length;
    if (count == 1) return _photo(0);
    return Stack(
      fit: StackFit.expand,
      children: [
        PageView.builder(
          controller: _controller,
          // Fetches the next one too, so a swipe finds it there.
          allowImplicitScrolling: true,
          onPageChanged: (i) => setState(() => _at = i),
          itemCount: count,
          itemBuilder: (_, i) => _photo(i),
        ),
        Positioned(top: 8, right: 8, child: PhotoCount('${_at + 1}/$count')),
        Positioned(
          left: 0,
          right: 0,
          bottom: 8,
          child: IgnorePointer(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < count; i++)
                  Container(
                    width: 6,
                    height: 6,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i == _at ? Colors.white : Colors.white54,
                      boxShadow: const [
                        BoxShadow(color: Colors.black45, blurRadius: 3),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// All of a photo on a black page, from the [first] of [photos] on: swipe
/// for the others, pinch or double tap to look closer.
Future<void> showPhotos(
  BuildContext context,
  List<String> photos, {
  int first = 0,
}) => Navigator.of(context, rootNavigator: true).push(
  MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (_) => _PhotosPage(photos: photos, first: first),
  ),
);

class _PhotosPage extends StatefulWidget {
  const _PhotosPage({required this.photos, required this.first});

  final List<String> photos;
  final int first;

  @override
  State<_PhotosPage> createState() => _PhotosPageState();
}

class _PhotosPageState extends State<_PhotosPage> {
  late final _controller = PageController(initialPage: widget.first);
  late int _at = widget.first;

  /// Looking closer: a finger then moves the photo, not the pages.
  bool _close = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.photos.length;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: count == 1 ? null : Text('${_at + 1} of $count'),
      ),
      body: SafeArea(
        top: false,
        child: PageView.builder(
          controller: _controller,
          physics: _close ? const NeverScrollableScrollPhysics() : null,
          onPageChanged: (i) => setState(() => _at = i),
          itemCount: count,
          itemBuilder: (_, i) => _WholePhoto(
            key: ValueKey(widget.photos[i]),
            remote: widget.photos[i],
            label: count == 1 ? 'Photo' : 'Photo ${i + 1} of $count',
            onClose: (close) {
              if (close != _close) setState(() => _close = close);
            },
          ),
        ),
      ),
    );
  }
}

class _WholePhoto extends ConsumerStatefulWidget {
  const _WholePhoto({
    super.key,
    required this.remote,
    required this.label,
    required this.onClose,
  });

  final String remote;
  final String label;
  final ValueChanged<bool> onClose;

  @override
  ConsumerState<_WholePhoto> createState() => _WholePhotoState();
}

class _WholePhotoState extends ConsumerState<_WholePhoto> {
  late final _view = TransformationController()..addListener(_moved);
  Offset _finger = Offset.zero;

  bool get _close => _view.value.getMaxScaleOnAxis() > 1.01;

  void _moved() => widget.onClose(_close);

  void _doubleTap() {
    const scale = 2.5;
    _view.value = _close
        ? Matrix4.identity()
        // What's under the finger stays there.
        : (Matrix4.identity()
            ..translateByDouble(
              -_finger.dx * (scale - 1),
              -_finger.dy * (scale - 1),
              0,
              1,
            )
            ..scaleByDouble(scale, scale, 1, 1));
  }

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const gone = Center(
      child: Text(
        "Couldn't load this photo.",
        style: TextStyle(color: Colors.white),
      ),
    );
    final photo = ref.watch(remotePhotoProvider(widget.remote));
    final path = photo.value;
    if (path == null) {
      return photo.isLoading
          ? const Center(child: CircularProgressIndicator())
          : gone;
    }
    return GestureDetector(
      onDoubleTapDown: (d) => _finger = d.localPosition,
      onDoubleTap: _doubleTap,
      child: InteractiveViewer(
        transformationController: _view,
        maxScale: 5,
        child: SizedBox.expand(
          child: Image.file(
            ref.watch(photoStoreProvider).file(path),
            semanticLabel: widget.label,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => gone,
          ),
        ),
      ),
    );
  }
}
