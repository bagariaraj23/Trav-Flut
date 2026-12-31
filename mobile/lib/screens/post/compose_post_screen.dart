import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:tripthread/models/place.dart';
import 'package:tripthread/models/trip.dart';
import 'package:tripthread/providers/auth_provider.dart';
import 'package:tripthread/providers/place_provider.dart';
import 'package:tripthread/screens/post/post_preview_screen.dart';
import 'package:tripthread/services/api_service.dart';
import 'package:tripthread/services/media_service.dart';
import 'package:tripthread/utils/location_service.dart';
import 'package:tripthread/utils/map_place_label.dart';
import 'package:tripthread/utils/route_navigation.dart';
import 'package:tripthread/utils/user_facing_error.dart';
import 'package:tripthread/widgets/media/photo_reorder_strip.dart';
import 'package:tripthread/widgets/place_search_field.dart';
import 'package:tripthread/widgets/sheets/map_picker_sheet_mobile.dart';

/// A post that is not attached to a trip: caption, phone photos, optional place.
/// Layout is always postcard on the home feed.
class ComposePostScreen extends StatefulWidget {
  final String? postId;

  const ComposePostScreen({super.key, this.postId});

  @override
  State<ComposePostScreen> createState() => _ComposePostScreenState();
}

class _ComposePostScreenState extends State<ComposePostScreen> {
  final TextEditingController _caption = TextEditingController();
  final TextEditingController _location = TextEditingController();
  final List<String> _media = [];
  double? _latitude;
  double? _longitude;
  String? _placeId;
  String? _draftId;
  bool _loading = false;
  bool _uploading = false;
  bool _saving = false;
  bool _locating = false;
  String? _error;
  int _uploadDone = 0;
  int _uploadTotal = 0;
  final _locationService = LocationService();

  bool get _editing => (_draftId ?? widget.postId) != null;
  String? get _postId => _draftId ?? widget.postId;

  @override
  void initState() {
    super.initState();
    _draftId = widget.postId;
    if (_editing) {
      _load();
    } else {
      _prefetchCurrentLocationIfAllowed();
    }
  }

  Future<void> _prefetchCurrentLocationIfAllowed() async {
    final allowed = await _locationService.hasGrantedPermission();
    if (!allowed || !mounted) return;
    await _applyCurrentLocation(silent: true);
  }

  @override
  void dispose() {
    _caption.dispose();
    _location.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final response = await context.read<ApiService>().getPost(
          'USER_POST',
          _postId!,
        );
    if (!mounted) return;
    if (!response.success || response.data == null) {
      setState(() {
        _loading = false;
        _error = userFacingError(
          response.error,
          fallback: 'Could not open that post',
        );
      });
      return;
    }
    final post = TripFinalPost.fromJson(response.data!);
    _caption.text = post.summaryText;
    _location.text = post.locationName ?? '';
    _latitude = post.latitude;
    _longitude = post.longitude;
    _media
      ..clear()
      ..addAll(post.curatedMedia);
    setState(() => _loading = false);
    if (_latitude == null || _longitude == null) {
      _prefetchCurrentLocationIfAllowed();
    }
  }

  Future<void> _addPhotos({required bool fromCamera}) async {
    if (_uploading || _media.length >= 12) return;
    final mediaService = context.read<MediaService>();
    try {
      final remaining = 12 - _media.length;
      final files = <XFile>[];
      if (fromCamera) {
        final file = await mediaService.pickImage(fromCamera: true);
        if (file != null) files.add(file);
      } else {
        files.addAll(await mediaService.pickMultipleImages(limit: remaining));
      }
      if (files.isEmpty || !mounted) return;

      setState(() {
        _uploading = true;
        _uploadDone = 0;
        _uploadTotal = files.length;
        _error = null;
      });

      for (final file in files) {
        if (_media.length >= 12) break;
        final media = await mediaService.uploadMediaToCloudinary(
          file: file,
          usage: 'user_post',
        );
        if (!mounted) return;
        if (media == null || media.url.isEmpty) {
          throw Exception('The photo did not upload');
        }
        if (!_media.contains(media.url)) {
          setState(() => _media.add(media.url));
        }
        setState(() => _uploadDone += 1);
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            userFacingError(
              error,
              fallback: 'Could not add those photos. Please try again.',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _uploading = false;
          _uploadDone = 0;
          _uploadTotal = 0;
        });
      }
    }
  }

  void _reorderPhotos(List<String> next) {
    setState(() {
      _media
        ..clear()
        ..addAll(next);
    });
  }

  Future<void> _pickOnMap() async {
    final place = await Navigator.of(context).push<Place>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (context) => MapPickerModal(
          initialPlaceName: _location.text.trim().isEmpty
              ? null
              : _location.text.trim(),
          initialLat: _latitude,
          initialLng: _longitude,
        ),
      ),
    );
    if (place == null || !mounted) return;
    setState(() {
      _location.text = place.name;
      _latitude = place.lat;
      _longitude = place.lng;
      _placeId = place.id;
    });
  }

  void _clearLocation() {
    setState(() {
      _location.clear();
      _latitude = null;
      _longitude = null;
      _placeId = null;
    });
  }

  Future<void> _applyCurrentLocation({bool silent = false}) async {
    if (_locating) return;
    if (silent &&
        (_location.text.trim().isNotEmpty ||
            (_latitude != null && _longitude != null))) {
      return;
    }
    setState(() => _locating = true);
    try {
      final position = await _locationService.getCurrentLocation(
        requestPermission: !silent,
      );
      if (position == null) {
        throw Exception('Could not get your current location');
      }
      final label = await labelForPin(position.latitude, position.longitude);
      final name = isFallbackPinTitle(label.title)
          ? 'Current location'
          : label.title;
      Place? resolved;
      if (mounted) {
        resolved = await context.read<PlaceProvider>().resolvePlace(
              Place(
                id: '',
                name: name,
                address: label.subtitle,
                lat: position.latitude,
                lng: position.longitude,
                placeType: PlaceType.poi,
                source: PlaceSource.user,
                createdAt: DateTime.now(),
                updatedAt: DateTime.now(),
              ),
            );
      }
      if (!mounted) return;
      if (silent &&
          (_location.text.trim().isNotEmpty ||
              (_latitude != null && _longitude != null))) {
        return;
      }
      setState(() {
        _location.text = resolved?.name ?? name;
        _latitude = resolved?.lat ?? position.latitude;
        _longitude = resolved?.lng ?? position.longitude;
        _placeId = resolved?.id;
      });
    } catch (error) {
      if (!mounted || silent) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            userFacingError(
              error,
              fallback:
                  'Could not get your current location. Search or pick a place on the map.',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  TripFinalPost _buildPreviewPost() {
    final caption = _caption.text.trim();
    final location = _location.text.trim();
    final user = context.read<AuthProvider>().currentUser;
    final now = DateTime.now().toUtc();
    final pins = (_latitude != null && _longitude != null)
        ? [
            FeedMapPin(
              lat: _latitude!,
              lng: _longitude!,
              name: location.isEmpty ? null : location,
            ),
          ]
        : null;
    return TripFinalPost(
      id: _postId ?? 'preview-direct',
      tripId: null,
      userId: user?.id,
      summaryText: caption,
      curatedMedia: List<String>.from(_media),
      caption: caption,
      coverMediaUrl: _media.isNotEmpty ? _media.first : null,
      postKind: 'direct',
      locationName: location.isEmpty ? null : location,
      latitude: _latitude,
      longitude: _longitude,
      templateChoice: FinalPostTemplateChoice.postcard,
      generationStatus: GenerationStatus.draft,
      isPublished: false,
      publishedAt: null,
      createdAt: now,
      updatedAt: now,
      user: user,
      mapPins: pins,
    );
  }

  Future<bool> _persist({required bool publish}) async {
    final caption = _caption.text.trim();
    if (caption.isEmpty) {
      setState(() => _error = 'Write a caption before continuing');
      return false;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final api = context.read<ApiService>();
    final location = _location.text.trim();
    final existingId = _postId;
    final response = existingId != null
        ? await api.updateDirectPost(
            existingId,
            caption: caption,
            media: List<String>.from(_media),
            locationName: location.isEmpty ? null : location,
            latitude: _latitude,
            longitude: _longitude,
            placeId: _placeId,
            isPublished: publish,
          )
        : await api.createDirectPost(
            caption: caption,
            media: List<String>.from(_media),
            locationName: location.isEmpty ? null : location,
            latitude: _latitude,
            longitude: _longitude,
            placeId: _placeId,
            isPublished: publish,
          );
    if (!mounted) return false;
    setState(() => _saving = false);
    if (!response.success) {
      setState(() => _error = userFacingError(
            response.error,
            fallback: 'Could not save the post',
          ));
      return false;
    }
    if (existingId == null && response.data != null) {
      final created = TripFinalPost.fromJson(response.data!);
      if (created.id.isNotEmpty) {
        setState(() => _draftId = created.id);
      }
    }
    return true;
  }

  Future<void> _saveDraft() async {
    final ok = await _persist(publish: false);
    if (!mounted || !ok) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Draft saved. Your photos stay with it. Open Drafts to continue later.',
        ),
      ),
    );
  }

  Future<void> _openPreview() async {
    final caption = _caption.text.trim();
    if (caption.isEmpty) {
      setState(() => _error = 'Write a caption before previewing');
      return;
    }
    setState(() => _error = null);
    final result = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(
        builder: (context) => PostPreviewScreen(
          post: _buildPreviewPost(),
          title: 'Post preview',
          onSaveDraft: () => _persist(publish: false),
          onPublish: () => _persist(publish: true),
        ),
      ),
    );
    if (!mounted || result == null) return;
    if (result['published'] == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Post published to your feed')),
      );
      context.go('/home');
      return;
    }
    if (result['saved'] == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Draft saved. Your photos stay with it. Open Drafts to continue later.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasCoords = _latitude != null && _longitude != null;
    return PopScope(
      canPop: GoRouter.of(context).canPop(),
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        leaveRoute(context);
      },
      child: Scaffold(
      appBar: AppBar(
        title: Text(_editing ? 'Edit post' : 'New post'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => leaveRoute(context),
        ),
        actions: [
          TextButton(
            onPressed: () => context.push('/drafts'),
            child: const Text('Drafts'),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                TextField(
                  controller: _caption,
                  minLines: 4,
                  maxLines: 8,
                  maxLength: 2000,
                  decoration: const InputDecoration(
                    hintText: 'Write a caption',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                PlaceSearchField(
                  controller: _location,
                  hint: 'Search a place, if you want one',
                  latitude: _latitude,
                  longitude: _longitude,
                  onPlaceSelected: (place) {
                    setState(() {
                      _location.text = place.name;
                      _latitude = place.lat;
                      _longitude = place.lng;
                      _placeId = place.id;
                    });
                  },
                  onCleared: _clearLocation,
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _locating ? null : () => _applyCurrentLocation(),
                  icon: _locating
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.my_location),
                  label: Text(
                    _locating ? 'Getting current location…' : 'Use current location',
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _pickOnMap,
                  icon: const Icon(Icons.map_outlined),
                  label: Text(
                    hasCoords ? 'Change place on map' : 'Pick place on map',
                  ),
                ),
                if (hasCoords)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'Map pin set — postcard preview will show a Mapbox thumb.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    TextButton.icon(
                      onPressed: _uploading || _media.length >= 12
                          ? null
                          : () => _addPhotos(fromCamera: false),
                      icon: const Icon(Icons.photo_library_outlined),
                      label: const Text('Photos'),
                    ),
                    TextButton.icon(
                      onPressed: _uploading || _media.length >= 12
                          ? null
                          : () => _addPhotos(fromCamera: true),
                      icon: const Icon(Icons.photo_camera_outlined),
                      label: const Text('Camera'),
                    ),
                    if (_uploading)
                      Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Text(
                          _uploadTotal > 1
                              ? 'Uploading $_uploadDone/$_uploadTotal'
                              : 'Uploading…',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                  ],
                ),
                Text(
                  '${_media.length}/12 photos. Long-press a photo and drag it to change the order. The first photo is the cover.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                if (_media.isNotEmpty)
                  PhotoReorderStrip(
                    urls: List<String>.from(_media),
                    onReorder: _reorderPhotos,
                    onRemove: (index) => setState(() => _media.removeAt(index)),
                  ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                ],
              ],
            ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _saving || _loading || _uploading ? null : _saveDraft,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  child: const Text('Save draft'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton(
                  onPressed: _saving || _loading || _uploading ? null : _openPreview,
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  child: _saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Preview'),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
    );
  }
}
