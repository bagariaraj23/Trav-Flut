import 'package:flutter/material.dart';
import 'package:tripthread/utils/cloudinary_utils.dart';

/// Shows a feed photo at its own aspect ratio so the top and bottom stay visible.
class FeedPhoto extends StatefulWidget {
  final String url;
  final double minHeight;
  final double maxHeight;
  final BorderRadius? borderRadius;

  const FeedPhoto({
    super.key,
    required this.url,
    this.minHeight = 180,
    this.maxHeight = 520,
    this.borderRadius,
  });

  @override
  State<FeedPhoto> createState() => _FeedPhotoState();
}

class _FeedPhotoState extends State<FeedPhoto> {
  ImageStream? _stream;
  ImageStreamListener? _listener;
  double? _aspectRatio;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(covariant FeedPhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _aspectRatio = null;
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
    final provider = NetworkImage(buildOptimizedImageUrl(widget.url, width: 1200));
    final stream = provider.resolve(createLocalImageConfiguration(context));
    _listener = ImageStreamListener((info, _) {
      final width = info.image.width.toDouble();
      final height = info.image.height.toDouble();
      if (width <= 0 || height <= 0 || !mounted) return;
      setState(() => _aspectRatio = width / height);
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
        final ratio = _aspectRatio ?? (4 / 5);
        final height = (width / ratio).clamp(widget.minHeight, widget.maxHeight);
        final image = Image.network(
          buildOptimizedImageUrl(widget.url, width: 1200),
          width: width,
          height: height,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => Container(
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
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    if (widget.media.isEmpty) {
      return const SizedBox.shrink();
    }
    final safeIndex = _index.clamp(0, widget.media.length - 1);
    return Stack(
      children: [
        FeedPhoto(url: widget.media[safeIndex]),
        Positioned.fill(
          child: PageView.builder(
            itemCount: widget.media.length,
            onPageChanged: (i) {
              setState(() => _index = i);
              widget.onPageChanged?.call(i);
            },
            itemBuilder: (context, index) =>
                FeedPhoto(url: widget.media[index]),
          ),
        ),
        ...widget.overlays,
      ],
    );
  }
}
