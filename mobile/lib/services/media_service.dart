import 'dart:async';
import 'package:image_picker/image_picker.dart';
import 'package:dio/dio.dart';
import 'package:mime/mime.dart';
import 'package:tripthread/models/trip.dart';
import 'package:tripthread/services/api_service.dart';
import 'package:tripthread/utils/app_permissions.dart';
import 'package:tripthread/utils/heic_jpeg_converter.dart';
import 'package:tripthread/utils/local_file_header.dart';
import 'package:tripthread/utils/media_formats.dart';
import 'package:tripthread/utils/multipart_xfile.dart';
import 'package:tripthread/utils/validators.dart';
import 'package:flutter/foundation.dart';

class MediaService {
  final ImagePicker _imagePicker = ImagePicker();
  final ApiService _apiService;
  final Dio _uploadClient;
  Future<void> _uploadQueue = Future.value();

  MediaService(this._apiService, {Dio? uploadClient})
      : _uploadClient = uploadClient ?? Dio();

  Future<bool> _allow(AppPermissionKind kind) async {
    final outcome = await AppPermissions.ensure(kind);
    if (outcome == AppPermissionOutcome.granted) return true;
    if (outcome == AppPermissionOutcome.permanentlyDenied) {
      throw AppPermissionException(AppPermissions.deniedMessage(kind));
    }
    return false;
  }

  Future<bool> _allowAny(List<AppPermissionKind> kinds) async {
    var blocked = false;
    for (final kind in kinds) {
      final outcome = await AppPermissions.ensure(kind);
      if (outcome == AppPermissionOutcome.granted) return true;
      if (outcome == AppPermissionOutcome.permanentlyDenied) blocked = true;
    }
    if (blocked) {
      throw AppPermissionException(AppPermissions.deniedMessage(kinds.first));
    }
    return false;
  }

  Future<List<int>?> _headerBytes(XFile file) async {
    if (!kIsWeb) {
      return readLocalFileHeader(file.path);
    }
    try {
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) return null;
      return bytes.length > 32 ? bytes.sublist(0, 32) : bytes;
    } catch (e) {
      debugPrint('[MediaService] Could not read file header: $e');
      return null;
    }
  }

  XFile pendingMediaFile(String url, String? filename) {
    final resolvedName = filename?.trim() ?? '';
    final mimeType = resolvedName.isEmpty
        ? null
        : mimeTypeForFilename(resolvedName);
    return XFile(
      url,
      name: resolvedName,
      mimeType: mimeType == 'application/octet-stream' ? null : mimeType,
    );
  }

  Future<MediaType> detectMediaType(XFile file) async {
    return getMediaType(file, headerBytes: await _headerBytes(file));
  }

  Future<XFile> _preparePickedFile(XFile file) async {
    final normalized = await _convertHeicIfNeeded(file);
    final validation = Validators.validateFile(
      getFileName(normalized).isNotEmpty
          ? getFileName(normalized)
          : 'upload.jpg',
      await normalized.length(),
    );
    if (validation != null) {
      throw Exception(validation);
    }
    return normalized;
  }

  Future<XFile> _convertHeicIfNeeded(XFile file) async {
    final header = await _headerBytes(file);
    final filename = getFileName(file);
    final mimeType = file.mimeType ?? '';
    final isHeic = looksLikeHeic(filename: filename, headerBytes: header) ||
        mimeType == 'image/heic' ||
        mimeType == 'image/heif';
    if (!isHeic) {
      return file;
    }

    try {
      final converted = await convertHeicFileToJpeg(file);
      if (converted == null) {
        return file;
      }
      return converted;
    } catch (e) {
      debugPrint('[MediaService] HEIC conversion failed, uploading original: $e');
      return file;
    }
  }

  /// Pick an image from camera or gallery
  Future<XFile?> pickImage({bool fromCamera = false}) async {
    try {
      final allowed = await _allow(
        fromCamera ? AppPermissionKind.camera : AppPermissionKind.photos,
      );
      if (!allowed) return null;
      final XFile? pickedFile = await _imagePicker.pickImage(
        source: fromCamera ? ImageSource.camera : ImageSource.gallery,
        maxWidth: 1920,
        maxHeight: 1080,
        imageQuality: 85,
      );

      if (pickedFile != null) {
        return await _preparePickedFile(pickedFile);
      }
      return null;
    } catch (e) {
      rethrow;
    }
  }

  /// Pick a video file from gallery
  Future<XFile?> pickVideo() async {
    try {
      if (!await _allow(AppPermissionKind.videos)) return null;
      final XFile? pickedFile = await _imagePicker.pickVideo(
        source: ImageSource.gallery,
        maxDuration: const Duration(minutes: 10),
      );

      if (pickedFile != null) {
        return await _preparePickedFile(pickedFile);
      }
      return null;
    } catch (e) {
      rethrow;
    }
  }

  /// Pick any file type using image picker (limited to images and videos)
  Future<XFile?> pickFile({
    List<String>? allowedExtensions,
    bool allowMultiple = false,
  }) async {
    try {
      if (!await _allowAny([
        AppPermissionKind.photos,
        AppPermissionKind.videos,
      ])) {
        return null;
      }
      final XFile? pickedFile = await _imagePicker.pickMedia(
        imageQuality: 85,
      );

      if (pickedFile != null) {
        return await _preparePickedFile(pickedFile);
      }
      return null;
    } catch (e) {
      rethrow;
    }
  }

  Future<List<XFile>> pickMultipleImages({int limit = 12}) async {
    try {
      if (!await _allow(AppPermissionKind.photos)) {
        return [];
      }

      final capped = limit.clamp(1, 12);
      final pickedFiles = await _imagePicker.pickMultiImage(
        imageQuality: 85,
        maxWidth: 1920,
        maxHeight: 1920,
        limit: capped,
      );

      if (pickedFiles.isEmpty) {
        return [];
      }

      final files = <XFile>[];
      for (final pickedFile in pickedFiles.take(capped)) {
        files.add(await _preparePickedFile(pickedFile));
      }
      return files;
    } catch (e) {
      rethrow;
    }
  }

  Future<List<XFile>> pickMultipleMedia() async {
    try {
      if (!await _allowAny([
        AppPermissionKind.photos,
        AppPermissionKind.videos,
      ])) {
        return [];
      }

      const maxSelection = 10;
      final pickedFiles = await _imagePicker.pickMultipleMedia(
        imageQuality: 85,
        maxWidth: 1920,
        maxHeight: 1080,
        limit: maxSelection,
      );

      if (pickedFiles.isEmpty) {
        return [];
      }

      if (pickedFiles.length > maxSelection) {
        throw Exception('You can select at most $maxSelection files at once.');
      }

      final files = <XFile>[];
      for (final pickedFile in pickedFiles) {
        files.add(await _preparePickedFile(pickedFile));
      }
      return files;
    } catch (e) {
      rethrow;
    }
  }

  /// Uploads a file to Cloudinary using a server-signed request.
  /// Confirms the upload with the backend to create a Media record.
  Future<Media?> uploadMediaToCloudinary({
    required XFile file,
    String? tripId,
    String usage = 'general',
    void Function(double progress)? onProgress,
  }) {
    return _enqueueUpload(() => _performUpload(
          file: file,
          tripId: tripId,
          usage: usage,
          onProgress: onProgress,
        ));
  }

  int _activeUploads = 0;
  static const maxConcurrentUploads = 3;

  Future<T> _enqueueUpload<T>(Future<T> Function() task) {
    final completer = Completer<T>();
    _uploadQueue = _uploadQueue.then((_) async {
      while (_activeUploads >= maxConcurrentUploads) {
        await Future.delayed(Duration(milliseconds: 100));
      }

      _activeUploads++;
      try {
        final result = await task();
        if (!completer.isCompleted) completer.complete(result);
      } catch (error, stackTrace) {
        if (!completer.isCompleted) {
          completer.completeError(error, stackTrace);
        }
      } finally {
        _activeUploads--;
      }
    });
    return completer.future;
  }

  Future<Media?> _performUpload({
    required XFile file,
    String? tripId,
    String usage = 'general',
    void Function(double progress)? onProgress,
  }) async {
    String? uploadedPublicId;
    try {
      final prepared = await _convertHeicIfNeeded(file);
      debugPrint(
          '[MediaService] Starting Cloudinary upload for file: ${prepared.path}');

      final header = await _headerBytes(prepared);
      final mediaType = getMediaType(prepared, headerBytes: header);
      final contentType = _inferMimeType(
        prepared,
        mediaType,
        headerBytes: header,
      );
      final filename = _uploadFilename(prepared, contentType);

      onProgress?.call(0.0);

      // 1. Get Cloudinary signature from backend
      debugPrint('[MediaService] Getting Cloudinary signature...');
      final signatureResponse = await _apiService.getCloudinarySignature(
        filename: filename,
        contentType: contentType,
        tripId: tripId,
        usage: usage,
      );

      if (!signatureResponse.success || signatureResponse.data == null) {
        throw Exception(
            signatureResponse.error ?? 'Failed to get Cloudinary signature');
      }

      final uploadParams = Map<String, dynamic>.from(signatureResponse.data!);
      debugPrint('[MediaService] Got upload params: $uploadParams');

      // 2. Upload file directly to Cloudinary
      debugPrint('[MediaService] Uploading to Cloudinary...');
      final cloudinaryData = await _uploadToCloudinary(
        file: prepared,
        uploadParams: uploadParams,
        contentType: contentType,
        filename: filename,
        onProgress: (progress) {
          onProgress?.call(progress.clamp(0.0, 0.99));
        },
      );

      uploadedPublicId =
          (cloudinaryData['public_id'] as String?) ?? uploadParams['publicId'];

      final secureUrl = cloudinaryData['secure_url'] as String?;

      if (secureUrl == null || secureUrl.isEmpty) {
        if (uploadedPublicId != null) {
          await _cleanupFailedUpload(uploadedPublicId);
          uploadedPublicId = null;
        }
        throw Exception('Cloudinary upload did not return a secure URL');
      }

      debugPrint('[MediaService] Upload successful, secure URL: $secureUrl');

      // 3. Confirm upload with backend
      debugPrint('[MediaService] Confirming upload with backend...');
      final confirmResponse = await _apiService.confirmMediaUpload(
        url: (cloudinaryData['url'] as String?) ?? secureUrl,
        secureUrl: secureUrl,
        publicId: uploadedPublicId ?? uploadParams['publicId'],
        format: (cloudinaryData['format'] as String?) ??
            contentType.split('/').last,
        resourceType: (cloudinaryData['resource_type'] as String?) ??
            (mediaType == MediaType.image ? 'image' : 'video'),
        bytes: (cloudinaryData['bytes'] as int?) ?? await prepared.length(),
        originalFilename: filename,
        width: (cloudinaryData['width'] as num?)?.toInt(),
        height: (cloudinaryData['height'] as num?)?.toInt(),
        duration: cloudinaryData['duration'] as num?,
        tripId: tripId,
        usage: usage,
      );

      if (!confirmResponse.success || confirmResponse.data == null) {
        if (uploadedPublicId != null) {
          await _cleanupFailedUpload(uploadedPublicId);
          uploadedPublicId = null;
        }
        throw Exception(
            confirmResponse.error ?? 'Failed to confirm media upload');
      }

      debugPrint('[MediaService] Upload confirmation successful');
      onProgress?.call(1.0);
      return confirmResponse.data;
    } catch (e) {
      debugPrint('[MediaService] Error during media upload: $e');
      if (uploadedPublicId != null) {
        await _cleanupFailedUpload(uploadedPublicId);
        uploadedPublicId = null;
      }
      rethrow;
    }
  }

  /// Upload file directly to Cloudinary
  Future<Map<String, dynamic>> _uploadToCloudinary({
    required XFile file,
    required Map<String, dynamic> uploadParams,
    required String contentType,
    required String filename,
    void Function(double progress)? onProgress,
  }) async {
    try {
      debugPrint(
          '[MediaService] Uploading to Cloudinary with params: $uploadParams');

      // Check if this is a mock response
      if (uploadParams['cloudName'] == 'test_cloud' ||
          uploadParams['apiKey'] == 'test_key') {
        debugPrint(
            '[MediaService] Mock mode detected, returning placeholder image');
        final placeholderUrl =
            'https://via.placeholder.com/400x300/007bff/ffffff?text=Test+Image';
        return {
          'secure_url': placeholderUrl,
          'url': placeholderUrl,
          'public_id': uploadParams['publicId'],
          'format': 'jpg',
          'resource_type': 'image',
          'bytes': await file.length(),
          'original_filename': filename,
        };
      }

      final uploadUrl = (uploadParams['uploadUrl'] as String?) ??
          'https://api.cloudinary.com/v1_1/${uploadParams['cloudName']}/auto/upload';

      const maxRetries = 2;
      var attempt = 0;

      while (true) {
        try {
          final formData = FormData.fromMap({
            'file': await multipartFromXFile(
              file,
              filename: filename,
              contentType: contentType,
            ),
            'api_key': uploadParams['apiKey'],
            'timestamp': uploadParams['timestamp'].toString(),
            'signature': uploadParams['signature'],
            'folder': uploadParams['folder'],
            'public_id': uploadParams['publicId'],
            if (uploadParams['uploadPreset'] != null)
              'upload_preset': uploadParams['uploadPreset'],
          });

          final response = await _uploadClient.post(
            uploadUrl,
            data: formData,
            options: Options(contentType: 'multipart/form-data'),
            onSendProgress: (sent, total) {
              if (total > 0) {
                onProgress?.call(sent / total);
              }
            },
          );

          if (response.statusCode == 200 && response.data != null) {
            final cloudinaryData = Map<String, dynamic>.from(response.data);
            debugPrint('[MediaService] Cloudinary upload successful');
            return cloudinaryData;
          }

          throw Exception('Cloudinary upload failed: ${response.data}');
        } on DioException catch (e) {
          final responseData = e.response?.data;
          debugPrint(
              '[MediaService] Error uploading to Cloudinary: ${e.message} | Response data: $responseData');
          if (attempt >= maxRetries) rethrow;
          attempt++;
          await Future.delayed(Duration(milliseconds: 500 * attempt));
        }
      }
    } catch (e) {
      debugPrint('[MediaService] Error uploading to Cloudinary: $e');
      rethrow;
    }
  }

  Future<void> _cleanupFailedUpload(String publicId) async {
    try {
      await _apiService.deleteMediaAsset(publicId);
    } catch (e) {
      debugPrint('[MediaService] Cleanup failed for $publicId: $e');
    }
  }

  /// Get media type from file
  MediaType getMediaType(XFile file, {List<int>? headerBytes}) {
    final name = getFileName(file);
    final mimeType = file.mimeType;
    if (mimeType != null) {
      if (mimeType.startsWith('image/')) {
        return MediaType.image;
      }
      if (mimeType.startsWith('video/')) {
        return MediaType.video;
      }
    }

    try {
      final detectedMime = lookupMimeType(
        name,
        headerBytes: headerBytes ??
            (kIsWeb ? null : readLocalFileHeader(file.path)),
      );
      if (detectedMime != null) {
        if (detectedMime.startsWith('image/')) {
          return MediaType.image;
        }
        if (detectedMime.startsWith('video/')) {
          return MediaType.video;
        }
      }
    } catch (e) {
      debugPrint(
          '[MediaService] MIME detection failed, falling back to extension: $e');
    }

    if (looksLikeHeic(
      filename: name,
      headerBytes: headerBytes ??
          (kIsWeb ? null : readLocalFileHeader(file.path)),
    )) {
      return MediaType.image;
    }

    final extension = mediaFileExtension(name);

    if (imageMediaExtensions.contains(extension)) {
      return MediaType.image;
    } else if (videoMediaExtensions.contains(extension)) {
      return MediaType.video;
    } else {
      throw Exception('Unsupported file type');
    }
  }

  /// Get file size in bytes
  Future<int> getFileSize(XFile file) async {
    return await file.length();
  }

  /// Get file name
  String getFileName(XFile file) {
    if (file.name.isNotEmpty) return file.name;
    if (isBrowserBlobPath(file.path)) return '';
    final parts = file.path.split(RegExp(r'[/\\]'));
    return parts.isEmpty ? file.path : parts.last;
  }

  String _uploadFilename(XFile file, String contentType) {
    final current = getFileName(file);
    final extension = switch (contentType) {
      'image/png' => 'png',
      'image/gif' => 'gif',
      'image/webp' => 'webp',
      'image/heic' => 'heic',
      'image/heif' => 'heif',
      'video/quicktime' => 'mov',
      'video/x-msvideo' => 'avi',
      'video/x-m4v' => 'm4v',
      'video/mp4' => 'mp4',
      _ => contentType.startsWith('video/') ? 'mp4' : 'jpg',
    };
    final currentExtension = mediaFileExtension(current);
    if (currentExtension.isNotEmpty &&
        _filenameMatchesContentType(currentExtension, contentType)) {
      return sanitizeUploadFilename(current);
    }

    final base = currentExtension.isEmpty
        ? (current.isEmpty ? 'upload' : current)
        : current.substring(0, current.lastIndexOf('.'));
    return sanitizeUploadFilename('$base.$extension');
  }

  bool _filenameMatchesContentType(String extension, String contentType) {
    return switch (contentType) {
      'image/jpeg' || 'image/jpg' => extension == 'jpg' || extension == 'jpeg',
      'image/png' => extension == 'png',
      'image/gif' => extension == 'gif',
      'image/webp' => extension == 'webp',
      'image/heic' => extension == 'heic',
      'image/heif' => extension == 'heif',
      'video/quicktime' || 'video/mov' => extension == 'mov',
      'video/x-msvideo' || 'video/avi' => extension == 'avi',
      'video/x-m4v' => extension == 'm4v',
      'video/mp4' => extension == 'mp4',
      _ => true,
    };
  }

  String _inferMimeType(
    XFile file,
    MediaType mediaType, {
    List<int>? headerBytes,
  }) {
    final header = headerBytes ??
        (kIsWeb ? null : readLocalFileHeader(file.path));
    if (header != null) {
      final sniffed = lookupMimeType(getFileName(file), headerBytes: header);
      if (sniffed != null &&
          (sniffed.startsWith('image/') || sniffed.startsWith('video/'))) {
        if (sniffed == 'image/jpg') return 'image/jpeg';
        if (sniffed == 'video/mov') return 'video/quicktime';
        return sniffed;
      }
      if (looksLikeHeic(filename: getFileName(file), headerBytes: header)) {
        return 'image/heic';
      }
    }

    final declaredMime = file.mimeType;
    final usableDeclaredMime = declaredMime != null &&
            (declaredMime.startsWith('image/') ||
                declaredMime.startsWith('video/'))
        ? declaredMime
        : null;

    return mimeTypeForFilename(
      getFileName(file),
      fallbackMimeType: usableDeclaredMime ??
          (mediaType == MediaType.video ? 'video/mp4' : 'image/jpeg'),
    );
  }
}
