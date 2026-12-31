import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:tripthread/utils/cloudinary_utils.dart';

int displayImagePixels(
  BuildContext context,
  double logical, {
  int min = 48,
  int max = 1600,
}) {
  if (!logical.isFinite || logical <= 0) {
    logical = MediaQuery.sizeOf(context).width;
  }
  return (logical * MediaQuery.devicePixelRatioOf(context)).round().clamp(
    min,
    max,
  );
}

String displayImageUrl(
  BuildContext context,
  String url, {
  double? width,
  double? height,
  int max = 1600,
}) {
  final requestWidth = displayImagePixels(
    context,
    width ?? MediaQuery.sizeOf(context).width,
    max: max,
  );
  final requestHeight = height == null
      ? null
      : displayImagePixels(context, height, max: max);
  return buildOptimizedImageUrl(
    url,
    width: requestWidth,
    height: requestHeight,
  );
}

String avatarImageUrl(BuildContext context, String url, double logicalSize) {
  final px = displayImagePixels(context, logicalSize, min: 48, max: 256);
  return buildOptimizedImageUrl(url, width: px, height: px);
}

ImageProvider<Object>? avatarImageProvider(
  BuildContext context,
  String? url,
  double logicalSize,
) {
  if (url == null || url.trim().isEmpty) return null;
  return CachedNetworkImageProvider(avatarImageUrl(context, url, logicalSize));
}

/// Cached, display-sized network photo. Defaults to [BoxFit.contain] so the
/// full frame stays visible inside the reserved width and height.
class AppNetworkImage extends StatelessWidget {
  final String url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final int maxRequestWidth;
  final Widget? placeholder;
  final Widget? error;
  final bool alreadySizedUrl;
  final Duration fadeInDuration;

  const AppNetworkImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit = BoxFit.contain,
    this.maxRequestWidth = 1600,
    this.placeholder,
    this.error,
    this.alreadySizedUrl = false,
    this.fadeInDuration = const Duration(milliseconds: 120),
  });

  @override
  Widget build(BuildContext context) {
    final imageUrl = alreadySizedUrl
        ? url
        : displayImageUrl(
            context,
            url,
            width: width,
            height: height,
            max: maxRequestWidth,
          );
    final fallback = ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
    );
    return CachedNetworkImage(
      imageUrl: imageUrl,
      width: width,
      height: height,
      fit: fit,
      fadeInDuration: fadeInDuration,
      placeholder: (_, _) => placeholder ?? fallback,
      errorWidget: (_, _, _) =>
          error ??
          ColoredBox(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            child: const Center(child: Icon(Icons.broken_image_outlined)),
          ),
    );
  }
}
