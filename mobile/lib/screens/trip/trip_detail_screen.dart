import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:tripthread/providers/trip_provider.dart';
import 'package:tripthread/providers/auth_provider.dart';
import 'package:tripthread/providers/chat_provider.dart';
import 'package:tripthread/models/trip.dart';
import 'package:tripthread/models/user.dart';
import 'package:tripthread/utils/app_layout.dart';
import 'package:tripthread/utils/app_theme.dart';
import 'package:tripthread/utils/trip_time_format.dart';
import 'package:tripthread/utils/device_timezone.dart';
import 'package:tripthread/utils/chat_navigation.dart';
import 'package:tripthread/utils/user_display_labels.dart';
import 'package:tripthread/utils/cloudinary_utils.dart';
import 'package:tripthread/widgets/app_icon_badge.dart';
import 'package:tripthread/widgets/loading_button.dart';
import 'package:tripthread/widgets/mention_text.dart';
import 'package:tripthread/widgets/trip_cover_placeholder.dart';
import 'package:tripthread/services/media_service.dart';
import 'package:tripthread/services/trip_service.dart';

class TripDetailScreen extends StatefulWidget {
  final String tripId;

  const TripDetailScreen({super.key, required this.tripId});

  @override
  State<TripDetailScreen> createState() => _TripDetailScreenState();
}

class _TripDetailScreenState extends State<TripDetailScreen> {
  Trip? _trip;
  List<TripThreadEntry> _previewEntries = const [];
  bool _isLoading = true;
  MediaService? _mediaService;
  bool _isUpdatingCover = false;
  double? _coverUploadProgress;

  @override
  void initState() {
    super.initState();
    _loadTrip();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<ChatProvider>().loadConversations(tripId: widget.tripId);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _mediaService ??= context.read<MediaService>();
  }

  Future<void> _loadTrip() async {
    final tripProvider = context.read<TripProvider>();
    final tripService = context.read<TripService>();
    final trip = await tripProvider.getTrip(widget.tripId);
    var preview = const <TripThreadEntry>[];
    if (trip != null) {
      final page = await tripService.getThreadEntries(widget.tripId, limit: 3);
      if (page.success && page.data != null) {
        preview = page.data!.items;
      }
    }

    if (mounted) {
      setState(() {
        _trip = trip;
        _previewEntries = preview;
        _isLoading = false;
      });
    }
  }

  Future<String?> _deviceZone() async {
    try {
      final name = await deviceTimezoneIdentifier();
      if (name != null && name.isNotEmpty) return name;
    } catch (_) {}
    return _trip?.scheduleTimezone;
  }

  Future<void> _changeEnd({bool clear = false, bool extend = false}) async {
    if (_trip?.status == TripStatus.ended && _trip?.finalPost != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Cannot extend a trip after its final post has been generated',
          ),
        ),
      );
      return;
    }
    final currentEnd = _trip?.endDate?.toLocal();
    DateTime? picked = currentEnd;
    if (!clear) {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      var last = now.add(const Duration(days: 365));
      if (currentEnd != null && currentEnd.isAfter(last)) {
        last = currentEnd.add(const Duration(days: 365));
      }
      var first = today;
      if (extend && currentEnd != null) {
        final endDay = DateTime(currentEnd.year, currentEnd.month, currentEnd.day);
        if (!endDay.isBefore(today)) first = endDay;
      }
      var initial = currentEnd ?? now.add(const Duration(days: 1));
      if (initial.isBefore(first)) initial = first;
      if (initial.isAfter(last)) initial = last;
      final date = await showDatePicker(
        context: context,
        helpText: extend ? 'Extend the end date' : 'End date',
        initialDate: initial,
        firstDate: first,
        lastDate: last,
      );
      if (date == null || !mounted) return;
      final time = await showTimePicker(
        context: context,
        helpText: extend ? 'New end time (optional)' : 'End time (optional)',
        cancelText: 'No time',
        confirmText: 'Set time',
        initialTime: TimeOfDay.fromDateTime(currentEnd ?? now),
      );
      if (!mounted) return;
      picked = time == null
          ? DateTime(date.year, date.month, date.day, 23, 59, 59)
          : DateTime(date.year, date.month, date.day, time.hour, time.minute);
      if (extend && currentEnd != null && !picked.isAfter(currentEnd)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Pick an end later than the current one')),
        );
        return;
      }
    }

    final messenger = ScaffoldMessenger.of(context);
    final ok = await context.read<TripProvider>().updateTripDates(
      tripId: widget.tripId,
      endDate: clear ? null : picked,
      clearEnd: clear,
      extend: extend,
      scheduleTimezone: await _deviceZone(),
    );
    if (!mounted) return;
    if (ok) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            clear
                ? 'End time removed'
                : extend
                    ? 'Trip extended'
                    : 'End time updated',
          ),
        ),
      );
      await _loadTrip();
    } else {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            context.read<TripProvider>().error ?? 'Could not update the end time',
          ),
        ),
      );
    }
  }

  Future<void> _endTrip() async {
    final beforeStart = _trip?.status == TripStatus.upcoming;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(beforeStart ? 'End trip before it starts?' : 'End Trip'),
        content: Text(
          beforeStart
              ? 'This cancels the trip. A final post is not created.'
              : 'Are you sure you want to end this trip? This will generate your final post.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('End Trip'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      final tripProvider = context.read<TripProvider>();
      final navigator = context;
      final messenger = ScaffoldMessenger.of(context);
      final success = await tripProvider.endTrip(tripId: widget.tripId);

      if (!mounted) return;
      if (success) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              beforeStart ? 'Trip ended' : 'Trip ended successfully!',
            ),
          ),
        );
        await _loadTrip();
        if (!mounted || beforeStart) return;
        navigator.push('/trip/${widget.tripId}/final-post');
      }
    }
  }

  /// Pop back to the screen that opened the trip. A replaced stack uses the
  /// recorded `from` route, and `/home` keeps `explicitHome` so an ongoing
  /// trip does not bounce this screen into the thread.
  void _leaveTrip() {
    if (!mounted) return;
    final router = GoRouter.of(context);
    if (router.canPop()) {
      context.pop();
      return;
    }

    final extra = GoRouterState.of(context).extra;
    var location = '/home';
    Object? nextExtra = const {'explicitHome': true};
    if (extra is Map) {
      final from = extra['from'];
      if (from is String &&
          from.startsWith('/') &&
          !from.startsWith('//') &&
          !from.contains('://')) {
        location = from;
      }
      if (location == '/home' && extra['tab'] == 'discover') {
        nextExtra = const {'explicitHome': true, 'tab': 'discover'};
      } else if (location != '/home') {
        nextExtra = null;
      }
    }
    context.go(location, extra: nextExtra);
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final landscape =
        MediaQuery.of(context).orientation == Orientation.landscape;

    return PopScope(
      canPop: GoRouter.of(context).canPop(),
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _leaveTrip();
      },
      child: Scaffold(
        body: CustomScrollView(
          slivers: [
            SliverAppBar(
              expandedHeight: landscape ? 168 : 250,
              pinned: true,
              leading: IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                onPressed: _leaveTrip,
              ),
              // The header stays dark, expanded or collapsed, so its icons are
              // white in both themes.
              backgroundColor: AppTheme.ink,
              foregroundColor: Colors.white,
              surfaceTintColor: Colors.transparent,
              systemOverlayStyle: SystemUiOverlayStyle.light,
              flexibleSpace: LayoutBuilder(
                builder: (context, box) => FlexibleSpaceBar(
                // The bar shows the title only once collapsed. Expanded, the
                // title is laid out with the chips below so they cannot overlap.
                expandedTitleScale: 1,
                titlePadding: const EdgeInsetsDirectional.only(
                  start: 56,
                  end: 200,
                  bottom: 16,
                ),
                title: box.maxHeight >
                        kToolbarHeight + MediaQuery.of(context).padding.top + 8
                    ? null
                    : Text(
                        _trip?.title ?? 'Trip Not Found',
                        style: _headerTitleStyle(18),
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                      ),
                background: Stack(
                  fit: StackFit.expand,
                  children: [
                    GestureDetector(
                      onTap: _canEditCover && !_isUpdatingCover
                          ? _showCoverOptions
                          : null,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          () {
                            final coverUrl = _trip?.coverMedia?.url;
                            if (coverUrl == null) {
                              return _buildDefaultCover();
                            }
                            return Image.network(
                              buildOptimizedImageUrl(coverUrl, width: 2048),
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) {
                                return _buildDefaultCover();
                              },
                            );
                          }(),
                          Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.transparent,
                                  Colors.black.withValues(alpha: 0.7),
                                ],
                              ),
                            ),
                          ),
                          if (_trip != null)
                            Positioned(
                              left: 16,
                              right: 16,
                              bottom: 12,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _trip!.title,
                                    style: _headerTitleStyle(24),
                                    overflow: TextOverflow.ellipsis,
                                    maxLines: landscape ? 1 : 2,
                                  ),
                                  const SizedBox(height: 10),
                                  Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  _buildStatusBadge(_trip!.status),
                                  _glassChip(
                                    Icons.calendar_today,
                                    _formatDateRange(
                                      _trip!.startDate,
                                      _trip!.endDate,
                                    ),
                                  ),
                                  if (_destinationLabel.isNotEmpty)
                                    _glassChip(
                                      Icons.place,
                                      _destinationLabel,
                                    ),
                                ],
                              ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (_isUpdatingCover)
                      Positioned.fill(
                        child: Container(
                          color: Colors.black45,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              SizedBox(
                                height: 56,
                                width: 56,
                                child: CircularProgressIndicator(
                                  value: _coverUploadProgress?.clamp(0.0, 1.0),
                                  valueColor:
                                      const AlwaysStoppedAnimation<Color>(
                                        Colors.white,
                                      ),
                                ),
                              ),
                              if (_coverUploadProgress != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 12.0),
                                  child: Text(
                                    '${(_coverUploadProgress!.clamp(0.0, 1.0) * 100).round()}%',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              const SizedBox(height: 12),
                              const Text(
                                'Updating cover photo...',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              ),
              actions: [
                if (_trip != null && _isOwnerOrParticipant())
                  Consumer<ChatProvider>(
                    builder: (context, chatProvider, _) {
                      return AppIconBadge(
                        icon: const Icon(Icons.chat_bubble_outline),
                        tooltip: 'Trip Chat',
                        count: chatProvider.unreadForTrip(widget.tripId),
                        onPressed: () {
                          context.push(
                            '/chat?tripId=${widget.tripId}',
                            extra: chatReturnExtra('/trip/${widget.tripId}'),
                          );
                        },
                      );
                    },
                  ),
                if (_trip != null && _isOwnerOrParticipant())
                  IconButton(
                    icon: const Icon(Icons.currency_rupee),
                    tooltip: 'Expenses',
                    onPressed: () {
                      context.push(
                        '/trip/${widget.tripId}/thread',
                        extra: {
                          'from': '/trip/${widget.tripId}',
                          'pane': 'money',
                        },
                      );
                    },
                  ),
                if (_trip != null &&
                    _trip!.status == TripStatus.ongoing &&
                    _isOwnerOrParticipant())
                  IconButton(
                    icon: const Icon(Icons.add),
                    tooltip: 'Add Entry',
                    onPressed: () {
                      context.push(
                        '/trip/${widget.tripId}/thread',
                        extra: {'from': '/trip/${widget.tripId}'},
                      );
                    },
                  ),
                if (_canEditCover)
                  IconButton(
                    icon: const Icon(Icons.photo_camera_back_outlined),
                    tooltip: _trip?.coverMedia == null
                        ? 'Add Cover Photo'
                        : 'Change Cover Photo',
                    onPressed: _isUpdatingCover ? null : _showCoverOptions,
                  ),
              ],
            ),
            if (_trip == null)
              SliverFillRemaining(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.error_outline,
                          size: 64,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'Trip Not Found',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'This trip may have been deleted or you may not have permission to view it.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 16,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else
              SliverToBoxAdapter(
                child: AppLayout.reading(
                  context: context,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildTripInfoCard(),
                      const SizedBox(height: 16),
                      if (_isOwnerOrParticipant()) _buildTripActions(),
                      const SizedBox(height: 16),
                      _buildThreadSection(),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  TextStyle _headerTitleStyle(double size) => TextStyle(
        fontFamily: AppTheme.displayFont,
        color: Colors.white,
        fontWeight: FontWeight.w600,
        fontSize: size,
        height: 1.2,
        shadows: const [
          Shadow(offset: Offset(0, 1), blurRadius: 3, color: Colors.black54),
        ],
      );

  Widget _buildDefaultCover() {
    return TripCoverPlaceholder(
      showContent: false,
      title: _trip?.title,
      destination: _trip != null && _trip!.destinations.isNotEmpty
          ? _trip!.destinations.first
          : null,
      iconSize: 64,
    );
  }

  bool get _canEditCover =>
      _trip != null &&
      (_trip!.status == TripStatus.ongoing ||
          _trip!.status == TripStatus.ended) &&
      _isOwnerOrParticipant();

  void _showCoverOptions() {
    if (!_canEditCover || _isUpdatingCover) return;
    showModalBottomSheet<void>(
      context: context,
      builder: (context) {
        final theme = Theme.of(context);
        return Material(
          color: theme.colorScheme.surface,
          child: SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildCoverOptionTile(
                  context: context,
                  icon: Icons.photo_library_outlined,
                  label: 'Choose from gallery',
                  onTap: () {
                    Navigator.of(context).pop();
                    _changeCover(fromCamera: false);
                  },
                ),
                _buildCoverOptionTile(
                  context: context,
                  icon: Icons.photo_camera_outlined,
                  label: 'Take a photo',
                  onTap: () {
                    Navigator.of(context).pop();
                    _changeCover(fromCamera: true);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildCoverOptionTile({
    required BuildContext context,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Row(
            children: [
              Icon(icon, size: 24, color: theme.colorScheme.onSurface),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.titleMedium,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _changeCover({required bool fromCamera}) async {
    final mediaService = _mediaService ?? context.read<MediaService>();
    try {
      final file = await mediaService.pickImage(fromCamera: fromCamera);
      if (file == null) return;

      if (!mounted) return;
      setState(() {
        _isUpdatingCover = true;
        _coverUploadProgress = 0.0;
      });

      final uploadedMedia = await mediaService.uploadMediaToCloudinary(
        file: file,
        tripId: widget.tripId,
        usage: 'trip_cover',
        onProgress: (progress) {
          if (!mounted) return;
          setState(() {
            _coverUploadProgress = progress;
          });
        },
      );

      if (uploadedMedia == null) {
        throw Exception('Upload failed');
      }

      final tripProvider = context.read<TripProvider>();
      final messenger = ScaffoldMessenger.of(context);
      final tripId = widget.tripId;
      final success = await tripProvider.updateTripCover(
        tripId: tripId,
        coverMediaId: uploadedMedia.id,
        fallbackMedia: uploadedMedia,
      );
      
      if (!mounted) return;

      if (!success) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(tripProvider.error ?? 'Failed to update cover photo'),
          ),
        );
      } else {
        await _loadTrip();
        if (!mounted) return;
        messenger.showSnackBar(
          const SnackBar(content: Text('Trip cover updated')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to update cover photo: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isUpdatingCover = false;
          _coverUploadProgress = null;
        });
      }
    }
  }

  Widget _buildTripInfoCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_trip!.user != null)
              Row(
                children: [
                  InkWell(
                    onTap: () => context.push('/profile/${_trip!.user!.id}'),
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircleAvatar(
                            radius: 18,
                            backgroundColor: AppTheme.muted,
                            backgroundImage: _trip!.user!.avatarUrl != null
                                ? NetworkImage(_trip!.user!.avatarUrl!)
                                : null,
                            child: _trip!.user!.avatarUrl == null
                                ? Text(
                                    userAvatarInitial(
                                      name: _trip!.user!.name,
                                    ),
                                    style: const TextStyle(
                                      color: AppTheme.ink,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  )
                                : null,
                          ),
                          const SizedBox(width: 10),
                          ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth:
                                  MediaQuery.of(context).size.width * 0.45,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _trip!.user!.name ??
                                      _trip!.user!.username ??
                                      'Traveller',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium
                                      ?.copyWith(
                                        fontWeight: FontWeight.w600,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurface,
                                      ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                if (_trip!.user!.username != null)
                                  Text(
                                    _trip!.user!.username!,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (_trip!.mood != null) _buildMoodChip(_trip!.mood!),
                ],
              ),
            if ((_trip!.participants ?? []).isNotEmpty) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  SizedBox(
                    height: 28,
                    width:
                        ((_trip!.participants!.length.clamp(1, 5)) * 18.0) + 10,
                    child: Stack(
                      children: [
                        for (var i = 0;
                            i < _trip!.participants!.length.clamp(0, 5);
                            i++)
                          Positioned(
                            left: i * 18,
                            child: CircleAvatar(
                              radius: 14,
                              backgroundColor:
                                  Theme.of(context).colorScheme.surface,
                              child: CircleAvatar(
                                radius: 12,
                                backgroundColor: AppTheme.muted,
                                backgroundImage: _trip!
                                            .participants![i]
                                            .user
                                            ?.avatarUrl !=
                                        null
                                    ? NetworkImage(_trip!
                                        .participants![i].user!.avatarUrl!)
                                    : null,
                                child: _trip!.participants![i].user
                                            ?.avatarUrl ==
                                        null
                                    ? Text(
                                        userAvatarInitial(
                                          name: _trip!
                                              .participants![i].user?.name,
                                        ),
                                        style: const TextStyle(
                                          fontSize: 10,
                                          color: AppTheme.ink,
                                        ),
                                      )
                                    : null,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${_trip!.participantCount} ${_trip!.participantCount == 1 ? 'traveller' : 'travellers'} · ${_trip!.entryCount} ${_trip!.entryCount == 1 ? 'update' : 'updates'}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ],

            if (_destinationLabel.isNotEmpty) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(
                    Icons.location_on,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _destinationLabel,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ],

            if (_trip!.description != null) ...[
              const SizedBox(height: 12),
              Text(
                _trip!.description!,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],

            const SizedBox(height: 12),

            // Dates
            Row(
              children: [
                Icon(
                  Icons.calendar_today,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _formatDateRange(_trip!.startDate, _trip!.endDate),
                    style: Theme.of(context).textTheme.bodyMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),

            // Stats — single horizontal row
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildStatItem(
                    Icons.photo_library,
                    '${_trip!.entryCount}',
                    _trip!.entryCount == 1 ? 'Entry' : 'Entries',
                  ),
                  const SizedBox(width: 16),
                  _buildStatItem(
                    Icons.people,
                    '${_trip!.participantCount}',
                    _trip!.participantCount == 1 ? 'Participant' : 'Participants',
                  ),
                  if (_trip!.type != null) ...[
                    const SizedBox(width: 16),
                    _buildStatItem(
                      Icons.group,
                      _getTripTypeLabel(_trip!.type!),
                      'Type',
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String get _destinationLabel {
    final trip = _trip;
    if (trip == null) return '';
    if (trip.destinations.isNotEmpty) {
      return trip.destinations.join(' → ');
    }
    final endName = trip.endLocation?.name.trim();
    if (endName != null && endName.isNotEmpty) return endName;
    final startName = trip.startLocation?.name.trim();
    if (startName != null && startName.isNotEmpty) return startName;
    return '';
  }

  bool _isOwner() {
    final currentUser = context.read<AuthProvider>().currentUser;
    return _trip != null &&
        currentUser != null &&
        _trip!.userId == currentUser.id;
  }

  bool _isParticipant() {
    final currentUser = context.read<AuthProvider>().currentUser;
    if (_trip == null || currentUser == null) return false;
    return _trip!.participants?.any((p) => p.userId == currentUser.id) == true;
  }

  bool _isOwnerOrParticipant() {
    return _isOwner() || _isParticipant();
  }

  Future<void> _leaveTripAsParticipant() async {
    final tripProvider = context.read<TripProvider>();
    final choice = await showDialog<_TripDetailLeaveChoice>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Leave trip?'),
        content: const Text(
          'You will be removed as a participant.\n\n'
          'Keep your thread entries visible to others on this trip, '
          'or remove all entries you posted? '
          '(Removing entries is only allowed while the trip is ongoing.)',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, _TripDetailLeaveChoice.cancel),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () =>
                Navigator.pop(ctx, _TripDetailLeaveChoice.keepEntries),
            child: const Text('Keep my entries'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () =>
                Navigator.pop(ctx, _TripDetailLeaveChoice.removeEntries),
            child: const Text('Remove my entries'),
          ),
        ],
      ),
    );

    if (choice == null || choice == _TripDetailLeaveChoice.cancel) {
      return;
    }

    final removeMyData = choice == _TripDetailLeaveChoice.removeEntries;
    final ok = await tripProvider.leaveTrip(
      widget.tripId,
      removeMyData: removeMyData,
    );

    if (!mounted) return;
    final err = tripProvider.error;
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            removeMyData
                ? 'You left the trip; your entries were removed.'
                : 'You left the trip.',
          ),
        ),
      );
      context.go('/trips');
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(err ?? 'Could not leave trip'),
        ),
      );
    }
  }

  Widget _buildTripActions() {
    final isOwner = _isOwner();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Trip Actions',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: () {
                context.push(
                  '/trip/${widget.tripId}/map',
                  extra: {
                    'tripTitle': _trip!.title,
                    'places': _trip!.placeVisits,
                  },
                );
              },
              icon: const Icon(Icons.map),
              label: const Text('View Trip Map'),
            ),
            const SizedBox(height: 8),
            if (_trip!.status == TripStatus.upcoming &&
                _isOwnerOrParticipant()) ...[
              ElevatedButton.icon(
                onPressed: () {
                  context.push(
                    '/trip/${widget.tripId}/thread',
                    extra: {
                      'from': '/trip/${widget.tripId}',
                      'pane': 'money',
                    },
                  );
                },
                icon: const Icon(Icons.currency_rupee),
                label: const Text('Expenses'),
              ),
              const SizedBox(height: 8),
              ElevatedButton.icon(
                onPressed: () {
                  context.push(
                    '/trip/${widget.tripId}/participants',
                    extra: {'from': '/trip/${widget.tripId}'},
                  );
                },
                icon: const Icon(Icons.people),
                label: Text(
                  isOwner ? 'Manage Participants' : 'View Participants',
                ),
              ),
              if (!isOwner && _isParticipant()) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _leaveTripAsParticipant,
                  icon: const Icon(Icons.logout),
                  label: const Text('Leave trip'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                  ),
                ),
              ],
              if (isOwner) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _endTrip,
                  icon: const Icon(Icons.stop_circle_outlined),
                  label: const Text('End trip'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => _changeEnd(extend: _trip!.endDate != null),
                  icon: Icon(_trip!.endDate == null ? Icons.event : Icons.more_time),
                  label: Text(_trip!.endDate == null ? 'Set an end' : 'Extend trip'),
                ),
                if (_trip!.endDate != null)
                  TextButton(
                    onPressed: () => _changeEnd(clear: true),
                    child: const Text('Remove end time'),
                  ),
              ],
              const SizedBox(height: 8),
            ],
            if (_trip!.status == TripStatus.ongoing) ...[
              ElevatedButton.icon(
                onPressed: () {
                  context.push(
                    '/trip/${widget.tripId}/thread',
                    extra: {'from': '/trip/${widget.tripId}'},
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.accent,
                  foregroundColor: Theme.of(context).colorScheme.onSecondary,
                ),
                icon: const Icon(Icons.add),
                label: const Text('Add Entry'),
              ),
              const SizedBox(height: 8),
              ElevatedButton.icon(
                onPressed: () {
                  context.push(
                    '/trip/${widget.tripId}/participants',
                    extra: {'from': '/trip/${widget.tripId}'},
                  );
                },
                icon: const Icon(Icons.people),
                label: Text(
                  isOwner ? 'Manage Participants' : 'View Participants',
                ),
              ),
              if (!isOwner && _isParticipant()) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _leaveTripAsParticipant,
                  icon: const Icon(Icons.logout),
                  label: const Text('Leave trip'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                  ),
                ),
              ],
              if (isOwner) ...[
                const SizedBox(height: 8),
                Consumer<TripProvider>(
                  builder: (context, tripProvider, child) {
                    return LoadingButton(
                      onPressed: _endTrip,
                      isLoading: tripProvider.isLoading,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        foregroundColor: Theme.of(context).colorScheme.error,
                        disabledBackgroundColor: Colors.transparent,
                        side: BorderSide(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                      child: const Text('End Trip'),
                    );
                  },
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => _changeEnd(extend: _trip!.endDate != null),
                  icon: Icon(_trip!.endDate == null ? Icons.event : Icons.more_time),
                  label: Text(_trip!.endDate == null ? 'Set an end' : 'Extend trip'),
                ),
                if (_trip!.endDate != null)
                  TextButton(
                    onPressed: () => _changeEnd(clear: true),
                    child: const Text('Remove end time'),
                  ),
              ],
            ] else if (_trip!.status == TripStatus.ended) ...[
              if (_isOwnerOrParticipant()) ...[
                ElevatedButton.icon(
                  onPressed: () {
                    context.push(
                      '/trip/${widget.tripId}/thread',
                      extra: {
                        'from': '/trip/${widget.tripId}',
                        'pane': 'money',
                      },
                    );
                  },
                  icon: const Icon(Icons.currency_rupee),
                  label: const Text('Expenses'),
                ),
                const SizedBox(height: 8),
                ElevatedButton.icon(
                  onPressed: () {
                    context.push(
                      '/trip/${widget.tripId}/participants',
                      extra: {'from': '/trip/${widget.tripId}'},
                    );
                  },
                  icon: const Icon(Icons.people),
                  label: Text(
                    isOwner ? 'Manage Participants' : 'View Participants',
                  ),
                ),
                if (!isOwner && _isParticipant()) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _leaveTripAsParticipant,
                    icon: const Icon(Icons.logout),
                    label: const Text('Leave trip'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
              ],
              if (isOwner && _trip!.endDate != null && _trip!.finalPost == null) ...[
                OutlinedButton.icon(
                  onPressed: () => _changeEnd(extend: true),
                  icon: const Icon(Icons.more_time),
                  label: const Text('Extend trip'),
                ),
                const SizedBox(height: 8),
              ],
              if (_isOwnerOrParticipant())
                ElevatedButton.icon(
                  onPressed: () {
                    context.push('/trip/${widget.tripId}/final-post');
                  },
                  icon: const Icon(Icons.auto_awesome),
                  label: Text(
                    _trip!.finalPost == null
                        ? 'Create your final post'
                        : _trip!.finalPost!.isPublished
                            ? 'Your final post'
                            : 'Edit your final post',
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildThreadSection() {
    final entries = _previewEntries;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'Trip Thread',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                if (entries.isNotEmpty)
                  TextButton(
                    onPressed: () {
                      context.push(
                        '/trip/${widget.tripId}/thread',
                        extra: {'from': '/trip/${widget.tripId}'},
                      );
                    },
                    child: const Text('View All'),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (entries.isEmpty)
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.timeline,
                      size: 48,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'No entries yet',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Start documenting your journey!',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
                      ),
                    ),
                  ],
                ),
              )
            else
              Column(
                children: entries.take(3).map((entry) {
                  return _buildThreadEntryPreview(entry);
                }).toList(),
              ),
          ],
        ),
      ),
    );
  }

  Map<String, String> _usernameToUserIdFromTagged(List<User>? tagged) {
    if (tagged == null || tagged.isEmpty) return {};
    final map = <String, String>{};
    for (final u in tagged) {
      if (u.username != null && u.username!.isNotEmpty) {
        map[u.username!] = u.id;
      }
    }
    return map;
  }

  Widget _buildThreadEntryPreview(TripThreadEntry entry) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final mediaUrl = entry.media?.url;
    final hasMedia =
        entry.type == ThreadEntryType.media &&
        mediaUrl != null &&
        mediaUrl.isNotEmpty;

    final String? previewUrl = hasMedia ? mediaUrl : null;

    final cardColor = scheme.surfaceContainerHighest;
    final primaryTextColor = scheme.onSurface;
    final secondaryTextColor = scheme.onSurfaceVariant;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: scheme.outline.withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (hasMedia && previewUrl != null)
            _buildThreadMediaThumbnail(previewUrl, entry.media?.type)
          else
            _buildEntryTypeIcon(entry.type, accentOverride: primaryTextColor),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (entry.contentText != null &&
                    entry.contentText!.trim().isNotEmpty)
                  MentionText(
                    text: entry.contentText!,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: primaryTextColor,
                      fontWeight: FontWeight.w500,
                      height: 1.35,
                    ),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    usernameToUserId: _usernameToUserIdFromTagged(entry.taggedUsers),
                  ),
                if (entry.locationName != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4.0),
                    child: Text(
                      '📍 ${entry.locationName}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: secondaryTextColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(top: 6.0),
                  child: Text(
                    _formatDateTime(entry.createdAt),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: secondaryTextColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEntryTypeIcon(
    ThreadEntryType type, {
    Color? accentOverride,
    bool compact = false,
  }) {
    IconData icon;
    Color accent;

    final scheme = Theme.of(context).colorScheme;
    switch (type) {
      case ThreadEntryType.text:
        icon = Icons.text_fields;
        accent = accentOverride ?? scheme.primary;
        break;
      case ThreadEntryType.media:
        icon = Icons.photo_camera;
        accent = accentOverride ?? scheme.secondary;
        break;
      case ThreadEntryType.location:
        icon = Icons.location_on;
        accent = accentOverride ?? AppTheme.live;
        break;
    }

    return Container(
      padding: EdgeInsets.all(compact ? 6 : 8),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(
        icon,
        color: accentOverride ?? accent,
        size: compact ? 16 : 20,
      ),
    );
  }

  Widget _buildThreadMediaThumbnail(String url, MediaType? type) {
    final isVideo = type == MediaType.video;
    final optimizedUrl = isVideo
        ? buildVideoThumbnailUrl(url, maxWidth: 480)
        : buildOptimizedImageUrl(url, width: 480);

    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        width: 72,
        height: 72,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.network(
              optimizedUrl,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => Container(
                color: Theme.of(context).colorScheme.onSurface.withValues(
                  alpha: Theme.of(context).brightness == Brightness.dark ? 0.18 : 0.10,
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.broken_image,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  size: 28,
                ),
              ),
            ),
            if (isVideo)
              Container(
                color: Colors.black38,
                alignment: Alignment.center,
                child: const Icon(
                  Icons.play_circle_fill,
                  color: Colors.white,
                  size: 32,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _glassChip(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.white),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusBadge(TripStatus status) {
    Color color;
    String label;

    switch (status) {
      case TripStatus.upcoming:
        color = AppTheme.upcoming;
        label = 'Upcoming';
        break;
      case TripStatus.ongoing:
        color = AppTheme.live;
        label = 'Live';
        break;
      case TripStatus.ended:
        color = AppTheme.ended;
        label = 'Ended';
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
      ),
    );
  }

  Widget _buildMoodChip(TripMood mood) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        '${_getTripMoodEmoji(mood)} ${_getTripMoodLabel(mood)}',
        style: TextStyle(
          color: Theme.of(context).colorScheme.onPrimaryContainer,
          fontWeight: FontWeight.w500,
          fontSize: 12,
        ),
      ),
    );
  }

  Widget _buildStatItem(IconData icon, String value, String label) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: scheme.onSurfaceVariant),
        const SizedBox(width: 6),
        Text(
          '$value $label',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
        ),
      ],
    );
  }

  String _formatDateRange(DateTime? start, DateTime? end) {
    return formatTripRange(
      start,
      end,
      scheduleTimezone: _trip?.scheduleTimezone,
    );
  }

  String _formatDateTime(DateTime dateTime) {
    final now = DateTime.now();
    final difference = now.difference(dateTime);

    if (difference.inDays > 0) {
      return '${difference.inDays}d ago';
    } else if (difference.inHours > 0) {
      return '${difference.inHours}h ago';
    } else if (difference.inMinutes > 0) {
      return '${difference.inMinutes}m ago';
    } else {
      return 'Just now';
    }
  }

  String _getTripTypeLabel(TripType type) {
    switch (type) {
      case TripType.solo:
        return 'Solo';
      case TripType.group:
        return 'Group';
      case TripType.couple:
        return 'Couple';
      case TripType.family:
        return 'Family';
    }
  }

  String _getTripMoodLabel(TripMood mood) {
    switch (mood) {
      case TripMood.relaxed:
        return 'Relaxed';
      case TripMood.adventure:
        return 'Adventure';
      case TripMood.spiritual:
        return 'Spiritual';
      case TripMood.cultural:
        return 'Cultural';
      case TripMood.party:
        return 'Party';
      case TripMood.mixed:
        return 'Mixed';
    }
  }

  String _getTripMoodEmoji(TripMood mood) {
    switch (mood) {
      case TripMood.relaxed:
        return '😌';
      case TripMood.adventure:
        return '🏔️';
      case TripMood.spiritual:
        return '🧘';
      case TripMood.cultural:
        return '🏛️';
      case TripMood.party:
        return '🎉';
      case TripMood.mixed:
        return '🌈';
    }
  }
}

enum _TripDetailLeaveChoice { cancel, keepEntries, removeEntries }
