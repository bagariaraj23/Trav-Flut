import 'package:flutter/material.dart';
import 'package:tripthread/utils/cloudinary_utils.dart';
import 'package:tripthread/widgets/media/media_seek.dart';

/// Horizontal photo strip. Long-press a photo and drag it to change the order.
class PhotoReorderStrip extends StatelessWidget {
  final List<String> urls;
  final ValueChanged<List<String>> onReorder;
  final ValueChanged<int>? onRemove;
  final double size;

  const PhotoReorderStrip({
    super.key,
    required this.urls,
    required this.onReorder,
    this.onRemove,
    this.size = 110,
  });

  void _move(int from, int to) {
    if (from == to || from < 0 || to < 0 || from >= urls.length || to >= urls.length) {
      return;
    }
    final next = List<String>.from(urls);
    final item = next.removeAt(from);
    next.insert(to, item);
    onReorder(next);
  }

  @override
  Widget build(BuildContext context) {
    if (urls.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: size + 8,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: urls.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final url = urls[index];
          return DragTarget<int>(
            onWillAcceptWithDetails: (details) => details.data != index,
            onAcceptWithDetails: (details) => _move(details.data, index),
            builder: (context, candidate, rejected) {
              final highlighted = candidate.isNotEmpty;
              return LongPressDraggable<int>(
                data: index,
                delay: const Duration(milliseconds: 120),
                feedback: Material(
                  elevation: 6,
                  borderRadius: BorderRadius.circular(12),
                  child: _PhotoThumb(url: url, size: size, position: index + 1),
                ),
                childWhenDragging: Opacity(
                  opacity: 0.35,
                  child: _PhotoThumb(url: url, size: size, position: index + 1),
                ),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: highlighted
                        ? Border.all(
                            color: Theme.of(context).colorScheme.primary,
                            width: 2,
                          )
                        : null,
                  ),
                  child: _PhotoThumb(
                    url: url,
                    size: size,
                    position: index + 1,
                    onRemove: onRemove == null ? null : () => onRemove!(index),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _PhotoThumb extends StatelessWidget {
  final String url;
  final double size;
  final int position;
  final VoidCallback? onRemove;

  const _PhotoThumb({
    required this.url,
    required this.size,
    required this.position,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.network(
            buildOptimizedImageUrl(url, width: 400),
            width: size,
            height: size,
            fit: BoxFit.cover,
          ),
        ),
        Positioned(
          left: 6,
          bottom: 6,
          child: PhotoOrderBadge(position: position),
        ),
        if (onRemove != null)
          Positioned(
            top: 4,
            right: 4,
            child: IconButton(
              onPressed: onRemove,
              icon: const Icon(Icons.close, size: 18),
              style: IconButton.styleFrom(
                backgroundColor: Colors.black54,
                foregroundColor: Colors.white,
              ),
            ),
          ),
      ],
    );
  }
}
