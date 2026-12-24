const allowedMediaExtensions = <String>[
  'jpg',
  'jpeg',
  'png',
  'gif',
  'webp',
  'heic',
  'heif',
  'mp4',
  'mov',
  'm4v',
  'avi',
];

const heicLikeExtensions = <String>{'heic', 'heif'};

const imageMediaExtensions = <String>{
  'jpg',
  'jpeg',
  'png',
  'gif',
  'webp',
  'heic',
  'heif',
};

const videoMediaExtensions = <String>{'mp4', 'mov', 'm4v', 'avi'};

String mediaFileExtension(String filename) {
  final trimmed = filename.trim();
  final dot = trimmed.lastIndexOf('.');
  if (dot < 0 || dot == trimmed.length - 1) return '';
  return trimmed.substring(dot + 1).toLowerCase();
}

bool isHeicLikeName(String filename) =>
    heicLikeExtensions.contains(mediaFileExtension(filename));

bool isHeicLikeHeader(List<int>? headerBytes) {
  if (headerBytes == null || headerBytes.length < 12) return false;
  final brand = String.fromCharCodes(headerBytes.sublist(4, 8));
  if (brand != 'ftyp') return false;
  final major = String.fromCharCodes(headerBytes.sublist(8, 12)).toLowerCase();
  const heicBrands = {
    'heic',
    'heix',
    'heif',
    'hevc',
    'hevx',
    'heim',
    'heis',
    'hevm',
    'hevs',
    'mif1',
    'msf1',
  };
  return heicBrands.contains(major);
}

bool looksLikeHeic({required String filename, List<int>? headerBytes}) {
  return isHeicLikeName(filename) || isHeicLikeHeader(headerBytes);
}

String jpegFilenameFor(String filename) {
  final trimmed = filename.trim();
  final dot = trimmed.lastIndexOf('.');
  final base = dot <= 0 ? (trimmed.isEmpty ? 'photo' : trimmed) : trimmed.substring(0, dot);
  return '$base.jpg';
}

/// Cloudinary/API filenames must match `^[a-zA-Z0-9._-]+$`.
String sanitizeUploadFilename(String filename) {
  final extension = mediaFileExtension(filename);
  var base = filename.trim();
  final dot = base.lastIndexOf('.');
  if (dot > 0) {
    base = base.substring(0, dot);
  }
  base = base.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
  base = base.replaceAll(RegExp(r'_+'), '_');
  base = base.replaceAll(RegExp(r'^_+|_+$'), '');
  if (base.isEmpty) {
    base = 'upload';
  }
  if (base.length > 60) {
    base = base.substring(0, 60);
  }
  final safeExt = extension.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
  if (safeExt.isEmpty) {
    return base;
  }
  return '$base.$safeExt';
}
