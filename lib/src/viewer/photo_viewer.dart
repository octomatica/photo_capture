import 'package:easy_image_viewer/easy_image_viewer.dart';
import 'package:photo_capture/src/test_id.dart';
import 'package:flutter/material.dart';

/// Shows [images] full screen, starting at the provider's initial index.
Future<void> showPhotoViewer(BuildContext context, EasyImageProvider images) => showDialog<void>(
  context: context,
  useSafeArea: true,
  barrierColor: Colors.black,
  builder: (context) => PhotoViewer(images: images),
);

/// Full-screen photo pager with a thumbnail strip, built on the `easy_image_viewer` pager.
///
/// The package's own dialog hides the status bar and pins its close button to the screen edge, and
/// it can't host other widgets. Here the viewer stays inside the safe area with the close button at
/// the height of an app bar's buttons, a swipe up or down closes it while the photo isn't zoomed
/// in, and with more than one photo a strip of thumbnails shows and picks the current one.
class PhotoViewer extends StatefulWidget {
  final EasyImageProvider images;

  const PhotoViewer({super.key, required this.images});

  @override
  State<PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<PhotoViewer> {
  late final PageController _pages = PageController(initialPage: widget.images.initialIndex);
  late int _current = widget.images.initialIndex;
  bool _isZoomed = false;

  @override
  void initState() {
    super.initState();
    _pages.addListener(_onPageScrolled);
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _onPageScrolled() {
    final page = _pages.page?.round() ?? _current;
    if (page != _current) setState(() => _current = page);
  }

  void _showPage(int index) => _pages.animateToPage(
    index,
    duration: const Duration(milliseconds: 250),
    curve: Curves.easeInOut,
  );

  @override
  Widget build(BuildContext context) {
    final close = Navigator.of(context).pop;
    return Dismissible(
      key: const ValueKey('photo_viewer'),
      direction: _isZoomed ? DismissDirection.none : DismissDirection.vertical,
      resizeDuration: null,
      onDismissed: (_) => close(),
      child: Dialog(
        backgroundColor: Colors.black,
        insetPadding: EdgeInsets.zero,
        shape: const RoundedRectangleBorder(),
        child: Column(
          children: [
            Expanded(
              child: Stack(
                children: [
                  EasyImageViewPager(
                    easyImageProvider: widget.images,
                    pageController: _pages,
                    onScaleChanged: (scale) => setState(() => _isZoomed = scale > 1),
                  ),
                  // An app bar is 56 high and centers its 48 high buttons.
                  Positioned(
                    top: 4,
                    right: 4,
                    child: TestId(
                      'photo_viewer_close_button',
                      child: IconButton(
                        key: const Key('photo_viewer_close_button'),
                        tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                        color: Colors.white,
                        icon: const Icon(Icons.close),
                        onPressed: close,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (widget.images.imageCount > 1)
              _ThumbnailStrip(images: widget.images, current: _current, onSelected: _showPage),
          ],
        ),
      ),
    );
  }
}

/// Thumbnails of all photos, keeping the current one in view.
class _ThumbnailStrip extends StatefulWidget {
  static const height = 88.0;
  static const _thumbnailWidth = 60.0;
  static const _gap = 6.0;
  static const _padding = 8.0;

  final EasyImageProvider images;
  final int current;
  final ValueChanged<int> onSelected;

  const _ThumbnailStrip({required this.images, required this.current, required this.onSelected});

  @override
  State<_ThumbnailStrip> createState() => _ThumbnailStripState();
}

class _ThumbnailStripState extends State<_ThumbnailStrip> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(animate: false));
  }

  @override
  void didUpdateWidget(_ThumbnailStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.current != widget.current) _reveal(animate: true);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Scrolls the strip so the current thumbnail is centered, as far as the strip can scroll.
  void _reveal({required bool animate}) {
    if (!_scroll.hasClients) return;
    const step = _ThumbnailStrip._thumbnailWidth + _ThumbnailStrip._gap;
    final center = _ThumbnailStrip._padding + widget.current * step + step / 2;
    final position = _scroll.position;
    final offset = (center - position.viewportDimension / 2).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (animate) {
      _scroll.animateTo(offset, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    } else {
      _scroll.jumpTo(offset);
    }
  }

  ImageProvider _thumbnailOf(int index) {
    final images = widget.images;
    // A multi-image provider's own builder may do extra work per call, such as reading the file
    // size for the full-screen caption, which a thumbnail doesn't need.
    final full = images is MultiImageProvider
        ? images.imageProviders[index]
        : images.imageBuilder(context, index);
    return ResizeImage(full, width: 180, policy: ResizeImagePolicy.fit);
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: _ThumbnailStrip.height,
      child: ListView.builder(
        controller: _scroll,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: _ThumbnailStrip._padding, vertical: 4),
        itemCount: widget.images.imageCount,
        itemBuilder: (context, index) => _Thumbnail(
          image: _thumbnailOf(index),
          index: index,
          isCurrent: index == widget.current,
          onTap: () => widget.onSelected(index),
        ),
      ),
    );
  }
}

class _Thumbnail extends StatelessWidget {
  final ImageProvider image;
  final int index;
  final bool isCurrent;
  final VoidCallback onTap;

  const _Thumbnail({
    required this.image,
    required this.index,
    required this.isCurrent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: _ThumbnailStrip._gap),
      child: Semantics(
        button: true,
        selected: isCurrent,
        label: '${index + 1}',
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedOpacity(
            opacity: isCurrent ? 1 : 0.5,
            duration: const Duration(milliseconds: 150),
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(6),
                border: isCurrent ? Border.all(color: Colors.white, width: 2) : null,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Image(
                  image: image,
                  width: _ThumbnailStrip._thumbnailWidth,
                  height: 80,
                  fit: BoxFit.cover,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
