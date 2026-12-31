import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:tripthread/utils/cloudinary_utils.dart';

/// Remembers each photo's aspect ratio so a swipe does not collapse the card
/// back to a placeholder height while the next image is decoded.
class FeedPhotoAspectCache {
  FeedPhotoAspectCache._();

  static final Map<String, double> _ratios = {};

  static double? ratioFor(String url) => _ratios[url];

  static void remember(String url, double ratio) {
    if (ratio <= 0) return;
    _ratios[url] = ratio;
  }
}

int feedPhotoRequestWidth(BuildContext context) {
  final width = MediaQuery.sizeOf(context).width;
  final dpr = MediaQuery.devicePixelRatioOf(context);
  return (width * dpr).round().clamp(480, 1080);
}

String feedPhotoUrl(BuildContext context, String url) {
  return buildOptimizedImageUrl(url, width: feedPhotoRequestWidth(context));
}

/// Shows a feed photo at its own aspect ratio so the top and bottom stay visible.
class FeedPhoto extends StatefulWidget {
  final String url;
  final double minHeight;
  final double maxHeight;
  final BorderRadius? borderRadius;
  final double? lockedHeight;
  final ValueChanged<double>? onRatio;

  const FeedPhoto({
    super.key,
    required this.url,
    this.minHeight = 180,
    this.maxHeight = 560,
    this.borderRadius,
    this.lockedHeight,
    this.onRatio,
  });

  @override
  State<FeedPhoto> createState() => _FeedPhotoState();
}

class _FeedPhotoState extends State<FeedPhoto> {
  ImageStream? _stream;
  ImageStreamListener? _listener;
  double? _aspectRatio;

  @override
  void initState() {
    super.initState();
    _aspectRatio = FeedPhotoAspectCache.ratioFor(widget.url);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(covariant FeedPhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _aspectRatio = FeedPhotoAspectCache.ratioFor(widget.url);
      _resolve();
    }
  }

  @override
  void dispose() {
    _stopListening();
    super.dispose();
  }

  void _stopListening() {
    if (_stream != null && _listener != null) {
      _stream!.removeListener(_listener!);
    }
    _stream = null;
    _listener = null;
  }

  void _resolve() {
    _stopListening();
    final provider = CachedNetworkImageProvider(feedPhotoUrl(context, widget.url));
    final stream = provider.resolve(createLocalImageConfiguration(context));
    _listener = ImageStreamListener((info, _) {
      final width = info.image.width.toDouble();
      final height = info.image.height.toDouble();
      if (width <= 0 || height <= 0 || !mounted) return;
      final ratio = width / height;
      FeedPhotoAspectCache.remember(widget.url, ratio);
      widget.onRatio?.call(ratio);
      if (_aspectRatio == ratio) return;
      setState(() => _aspectRatio = ratio);
    });
    stream.addListener(_listener!);
    _stream = stream;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final ratio = _aspectRatio ?? FeedPhotoAspectCache.ratioFor(widget.url);
        final height = widget.lockedHeight ??
            (ratio == null
                ? widget.minHeight
                : (width / ratio).clamp(widget.minHeight, widget.maxHeight));
        final image = CachedNetworkImage(
          imageUrl: feedPhotoUrl(context, widget.url),
          width: width,
          height: height,
          fit: BoxFit.contain,
          fadeInDuration: const Duration(milliseconds: 120),
          placeholder: (_, _) => ColoredBox(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
          ),
          errorWidget: (_, _, _) => Container(
            width: width,
            height: height,
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            alignment: Alignment.center,
            child: const Icon(Icons.broken_image_outlined),
          ),
        );

        final photo = ColoredBox(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          child: SizedBox(
            width: width,
            height: height,
            child: image,
          ),
        );
        if (widget.borderRadius == null) return photo;
        return ClipRRect(borderRadius: widget.borderRadius!, child: photo);
      },
    );
  }
}

/// Swipeable feed photos that keep each image fully visible.
class FeedPhotoPager extends StatefulWidget {
  final List<String> media;
  final ValueChanged<int>? onPageChanged;
  final List<Widget> overlays;

  const FeedPhotoPager({
    super.key,
    required this.media,
    this.onPageChanged,
    this.overlays = const [],
  });

  @override
  State<FeedPhotoPager> createState() => _FeedPhotoPagerState();
}

class _FeedPhotoPagerState extends State<FeedPhotoPager> {
  late final PageController _controller;
  int _index = 0;
  double? _heldHeight;

  @override
  void initState() {
    super.initState();
    _controller = PageController();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _prefetchAround(_index);
  }

  @override
  void didUpdateWidget(covariant FeedPhotoPager oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.media != widget.media) {
      _index = _index.clamp(0, widget.media.isEmpty ? 0 : widget.media.length - 1);
      _prefetchAround(_index);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _prefetchAround(int index) {
    if (!mounted || widget.media.isEmpty) return;
    for (final i in [index - 1, index, index + 1]) {
      if (i < 0 || i >= widget.media.length) continue;
      final url = feedPhotoUrl(context, widget.media[i]);
      precacheImage(CachedNetworkImageProvider(url), context);
    }
  }

  double _heightFor(double width, String url) {
    final ratio = FeedPhotoAspectCache.ratioFor(url);
    if (ratio == null) {
      return _heldHeight ?? 180;
    }
    return (width / ratio).clamp(180.0, 560.0);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.media.isEmpty) {
      return const SizedBox.shrink();
    }
    final safeIndex = _index.clamp(0, widget.media.length - 1);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final height = _heightFor(width, widget.media[safeIndex]);
        _heldHeight = height;
        return SizedBox(
          height: height,
          child: Stack(
            children: [
              PageView.builder(
                controller: _controller,
                itemCount: widget.media.length,
                onPageChanged: (i) {
                  setState(() => _index = i);
                  _prefetchAround(i);
                  widget.onPageChanged?.call(i);
                },
                itemBuilder: (context, index) => FeedPhoto(
                  url: widget.media[index],
                  lockedHeight: height,
                  onRatio: (_) {
                    if (mounted && index == safeIndex) setState(() {});
                  },
                ),
              ),
              ...widget.overlays,
            ],
          ),
        );
      },
    );
  }
}
