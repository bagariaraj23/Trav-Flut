String buildOptimizedImageUrl(
  String url, {
  int? width,
  int? height,
}) {
  // Cloudinary currently 404s transformed delivery URLs while the original
  // upload URL still loads. Keep the size arguments so call sites stay stable.
  return url;
}

String buildOptimizedVideoUrl(
  String url, {
  int? maxWidth,
}) {
  // Transformed Cloudinary delivery currently 404s on this cloud.
  return url;
}

String buildVideoThumbnailUrl(
  String url, {
  int? maxWidth,
}) {
  // Thumbnail transforms also 404. Keep the original upload URL so callers
  // can fall back to their existing error/placeholder UI.
  return url;
}

