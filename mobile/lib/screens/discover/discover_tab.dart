import 'package:tripthread/widgets/floating_trip_nav_button.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:tripthread/providers/user_provider.dart';
import 'package:tripthread/providers/feed_provider.dart';
import 'package:tripthread/providers/auth_provider.dart';
import 'package:tripthread/models/trip.dart';
import 'package:go_router/go_router.dart';
import 'package:tripthread/utils/app_feedback.dart';
import 'package:tripthread/utils/app_layout.dart';
import 'package:tripthread/utils/app_theme.dart';
import 'package:tripthread/utils/cloudinary_utils.dart';
import 'package:tripthread/widgets/chat/chat_avatar.dart';
import 'package:tripthread/widgets/trip_cover_placeholder.dart';

enum _DiscoverResultPane { all, people, trips }

class DiscoverTab extends StatefulWidget {
  const DiscoverTab({super.key});

  @override
  State<DiscoverTab> createState() => _DiscoverTabState();
}

class _DiscoverTabState extends State<DiscoverTab> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final ScrollController _tripsScrollController = ScrollController();
  Timer? _debounceTimer;
  bool _isSearching = false;
  bool _showUserSearch = false;
  _DiscoverResultPane _resultPane = _DiscoverResultPane.all;

  static const int _peoplePreviewCount = 3;
  static const int _tripPreviewCount = 4;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _tripsScrollController.addListener(_onTripsScroll);
    _loadInitialTrips();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    _tripsScrollController.dispose();
    _debounceTimer?.cancel();
    super.dispose();
  }

  void _loadInitialTrips() {
    debugPrint('[DiscoverTab] Loading initial trips');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        debugPrint('[DiscoverTab] Calling loadDiscoverTrips with refresh=true');
        context.read<FeedProvider>().loadDiscoverTrips(refresh: true);
      }
    });
  }

  void _onSearchChanged(String query) {
    debugPrint('[DiscoverTab] Search query changed: "$query"');
    _debounceTimer?.cancel();
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      _restoreBrowse();
      return;
    }

    setState(() {
      _isSearching = true;
    });
    _debounceTimer = Timer(const Duration(milliseconds: 500), () {
      if (!mounted || _searchController.text.trim().isEmpty) return;
      final current = _searchController.text.trim();
      setState(() {
        _isSearching = false;
        _showUserSearch = true;
      });
      debugPrint(
        '[DiscoverTab] Searching users and trips with query: "$current"',
      );
      context.read<UserProvider>().searchUsers(
        search: current,
        refresh: true,
      );
      context.read<FeedProvider>().loadDiscoverTrips(
        refresh: true,
        search: current,
        applySearch: true,
      );
    });
  }

  void _restoreBrowse() {
    debugPrint('[DiscoverTab] Empty query, restoring discover trips');
    _debounceTimer?.cancel();
    setState(() {
      _isSearching = false;
      _showUserSearch = false;
      _resultPane = _DiscoverResultPane.all;
    });
    context.read<UserProvider>().resetDiscover();
    context.read<FeedProvider>().loadDiscoverTrips(
      refresh: true,
      applySearch: true,
    );
  }

  void _showPane(_DiscoverResultPane pane) {
    setState(() => _resultPane = pane);
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      debugPrint(
        '[DiscoverTab] Near end of user search scroll, checking for more users',
      );
      final userProvider = context.read<UserProvider>();
      if (userProvider.hasMoreUsers && !userProvider.isDiscoverLoading) {
        debugPrint('[DiscoverTab] Loading more users');
        userProvider.searchUsers(
          search: _searchController.text.isEmpty
              ? null
              : _searchController.text,
        );
      } else {
        debugPrint('[DiscoverTab] No more users to load or already loading');
      }
    }
  }

  void _onTripsScroll() {
    if (_tripsScrollController.position.pixels >=
        _tripsScrollController.position.maxScrollExtent - 200) {
      debugPrint(
        '[DiscoverTab] Near end of trips scroll, checking for more trips',
      );
      final feedProvider = context.read<FeedProvider>();
      if (feedProvider.hasMoreDiscoverTrips &&
          !feedProvider.isDiscoverTripsLoading) {
        debugPrint('[DiscoverTab] Loading more discover trips');
        feedProvider.loadDiscoverTrips();
      } else {
        debugPrint('[DiscoverTab] No more trips to load or already loading');
      }
    }
  }

  Future<void> _toggleFollow(String userId, bool isCurrentlyFollowing) async {
    final userProvider = context.read<UserProvider>();
    final authProvider = context.read<AuthProvider>();
    final currentUserId = authProvider.currentUser?.id;

    try {
      bool success = false;
      // Always fetch fresh status before taking action
      await userProvider.fetchDetailedFollowStatus(userId);
      final detailedStatus = userProvider.getDetailedFollowStatus(userId);
      final isRequestPending = detailedStatus?.isRequestPending ?? false;
      final isFollowing = detailedStatus?.isFollowing ?? false;

      if (isFollowing) {
        success = await userProvider.unfollowUser(
          userId,
          currentUserId: currentUserId,
        );
      } else if (isRequestPending) {
        success = await userProvider.cancelFollowRequest(
          userId,
          currentUserId: currentUserId,
        );
      } else {
        success = await userProvider.followUser(
          userId,
          currentUserId: currentUserId,
        );
      }

      if (!mounted) return;

      if (success) {
        // Refresh status after action
        await userProvider.fetchDetailedFollowStatus(userId);
        if (!mounted) return;
        final status = userProvider.getDetailedFollowStatus(userId);
        if (status != null) {
          final message = status.isRequestPending
              ? 'Follow request sent'
              : (status.isFollowing ? 'You’re following them' : 'Unfollowed');
          AppFeedback.showSuccess(context, message);
        }
      } else {
        final errorMessage = userProvider.error ?? 
            userProvider.followRequestsError ?? 
            'Failed to perform action';
        AppFeedback.showError(context, errorMessage);
      }
    } catch (e) {
      if (!mounted) return;
      AppFeedback.showError(
        context,
        'Failed to ${isCurrentlyFollowing ? 'unfollow' : (userProvider.getDetailedFollowStatus(userId)?.isRequestPending == true ? 'cancel request' : 'follow')} user',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        title: const Text('Discover'),
        actions: const [TripNavSlot()],
        elevation: 0,
      ),
      body: AppLayout.reading(
        context: context,
        child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Builder(
                builder: (context) {
                  final theme = Theme.of(context);
                  final colorScheme = theme.colorScheme;

                  // AppTheme sets many TextStyles to inherit:false; TextField requires
                  // both fontSize and textBaseline when inherit is false.
                  final baseBodyLarge = theme.textTheme.bodyLarge ??
                      const TextStyle(
                        fontSize: 16,
                        textBaseline: TextBaseline.alphabetic,
                      );

                  final inputStyle = TextStyle(
                    fontSize: baseBodyLarge.fontSize ?? 16,
                    textBaseline:
                        baseBodyLarge.textBaseline ?? TextBaseline.alphabetic,
                    color: colorScheme.onSurface,
                    fontFamily: baseBodyLarge.fontFamily,
                    fontWeight: baseBodyLarge.fontWeight,
                    inherit: false,
                  );

                  final hintStyle = TextStyle(
                    fontSize: baseBodyLarge.fontSize ?? 16,
                    textBaseline:
                        baseBodyLarge.textBaseline ?? TextBaseline.alphabetic,
                    color: colorScheme.onSurfaceVariant,
                    fontFamily: baseBodyLarge.fontFamily,
                    fontWeight: baseBodyLarge.fontWeight,
                    inherit: false,
                  );

                  return TextField(
                    controller: _searchController,
                    onChanged: _onSearchChanged,
                    style: inputStyle,
                    decoration: InputDecoration(
                      hintText: 'Search users or trips...',
                      hintStyle: hintStyle,
                      prefixIcon: Icon(
                        Icons.search,
                        size: 22,
                        color: colorScheme.onSurfaceVariant,
                      ),
                  suffixIcon: _isSearching
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: Padding(
                            padding: EdgeInsets.all(8.0),
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      : _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: Icon(
                            Icons.clear,
                            size: 20,
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                          onPressed: () {
                            _searchController.clear();
                            _restoreBrowse();
                          },
                          padding: const EdgeInsets.all(8),
                          constraints: const BoxConstraints(),
                        )
                      : null,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  filled: true,
                  fillColor: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(
                        alpha: Theme.of(context).brightness == Brightness.dark
                            ? 0.10
                            : 0.04,
                      ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  isDense: true,
                ),
                  );
                },
              ),
            ),

            if (_showUserSearch) _buildResultChips(),

            Expanded(child: _buildDiscoverBody()),
          ],
        ),
        ),
        ),
    );
  }

  Widget _buildDiscoverBody() {
    if (!_showUserSearch) return _buildDiscoverTrips();
    switch (_resultPane) {
      case _DiscoverResultPane.people:
        return _buildUserSearchResults();
      case _DiscoverResultPane.trips:
        return _buildDiscoverTrips();
      case _DiscoverResultPane.all:
        return _buildSearchOverview();
    }
  }

  Widget _buildResultChips() {
    return Consumer2<UserProvider, FeedProvider>(
      builder: (context, userProvider, feedProvider, child) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _resultChip('All', _DiscoverResultPane.all),
                  const SizedBox(width: 8),
                  _resultChip(
                    _chipLabel('People', userProvider.discoverUsersTotal),
                    _DiscoverResultPane.people,
                  ),
                  const SizedBox(width: 8),
                  _resultChip(
                    _chipLabel('Trips', feedProvider.discoverTripsTotal),
                    _DiscoverResultPane.trips,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  String _chipLabel(String name, int total) {
    if (total <= 0) return name;
    return '$name · $total';
  }

  Widget _resultChip(String label, _DiscoverResultPane pane) {
    return AppTheme.selectableChip(
      context: context,
      label: label,
      selected: _resultPane == pane,
      choice: true,
      onSelected: (_) => _showPane(pane),
    );
  }

  Widget _buildSearchOverview() {
    return Consumer2<UserProvider, FeedProvider>(
      builder: (context, userProvider, feedProvider, child) {
        final people = userProvider.discoverUsers;
        final peoplePreview = people.length > _peoplePreviewCount
            ? people.sublist(0, _peoplePreviewCount)
            : people;
        final trips = feedProvider.discoverTrips;
        final tripPreviewCount = trips.length > _tripPreviewCount
            ? _tripPreviewCount
            : trips.length;
        final morePeople = userProvider.discoverUsersTotal > _peoplePreviewCount ||
            people.length > _peoplePreviewCount;
        final moreTrips = feedProvider.discoverTripsTotal > _tripPreviewCount ||
            trips.length > _tripPreviewCount;

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            _sectionHeader('People', userProvider.discoverUsersTotal),
            if (peoplePreview.isEmpty && userProvider.isDiscoverLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (peoplePreview.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'No people found',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else
              ...peoplePreview.map((user) {
                return _buildUserCard(
                  context,
                  user,
                  user['isFollowing'] ?? false,
                  user['isFollowedBy'] ?? false,
                );
              }),
            if (morePeople)
              _viewAllButton(
                userProvider.discoverUsersTotal > _peoplePreviewCount
                    ? 'View all ${userProvider.discoverUsersTotal} people'
                    : 'View all people',
                () => _showPane(_DiscoverResultPane.people),
              ),
            const SizedBox(height: 8),
            _sectionHeader('Trips', feedProvider.discoverTripsTotal),
            if (tripPreviewCount == 0 && feedProvider.isDiscoverTripsLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (tripPreviewCount == 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'No trips found',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: tripPreviewCount,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: 0.75,
                ),
                itemBuilder: (context, index) {
                  return _buildDiscoverTripCard(context, trips[index]);
                },
              ),
            if (moreTrips)
              _viewAllButton(
                feedProvider.discoverTripsTotal > _tripPreviewCount
                    ? 'View all ${feedProvider.discoverTripsTotal} trips'
                    : 'View all trips',
                () => _showPane(_DiscoverResultPane.trips),
              ),
          ],
        );
      },
    );
  }

  Widget _sectionHeader(String title, int total) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 8),
      child: Row(
        children: [
          Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          if (total > 0) ...[
            const SizedBox(width: 8),
            Text(
              '$total',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _viewAllButton(String label, VoidCallback onPressed) {
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          foregroundColor: Theme.of(context).colorScheme.secondary,
          padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 8),
        ),
        child: Text(label),
      ),
    );
  }

  Widget _buildUserSearchResults({bool embedded = false}) {
    return Consumer<UserProvider>(
      builder: (context, userProvider, child) {
        if (userProvider.discoverUsers.isEmpty &&
            userProvider.isDiscoverLoading) {
          return const Center(child: CircularProgressIndicator());
        }

        if (userProvider.discoverUsers.isEmpty &&
            userProvider.discoverError == null) {
          if (embedded) {
            return Center(
              child: Text(
                'No people found',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            );
          }
          return AppFeedback.empty(
            context: context,
            icon: Icons.people_outline,
            title: 'No travellers found',
            subtitle: 'Try a different name, or check back later',
          );
        }

        if (userProvider.discoverError != null &&
            userProvider.discoverUsers.isEmpty) {
          return AppFeedback.error(
            context: context,
            title: 'Couldn’t load people',
            message: userProvider.discoverError!,
            onRetry: () {
              userProvider.clearDiscoverError();
              userProvider.searchUsers(refresh: true);
            },
          );
        }

        return RefreshIndicator(
          onRefresh: () async {
            userProvider.searchUsers(refresh: true);
          },
          child: ListView.builder(
            controller: _scrollController,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            itemCount: userProvider.discoverUsers.length + 1,
            itemBuilder: (context, index) {
              if (index == userProvider.discoverUsers.length) {
                if (userProvider.isDiscoverLoading &&
                    userProvider.hasMoreUsers) {
                  return const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                return const SizedBox.shrink();
              }

              final user = userProvider.discoverUsers[index];
              final isFollowing = user['isFollowing'] ?? false;
              final isFollowedBy = user['isFollowedBy'] ?? false;

              return _buildUserCard(context, user, isFollowing, isFollowedBy);
            },
          ),
        );
      },
    );
  }

  Widget _buildDiscoverTrips() {
    return Consumer<FeedProvider>(
      builder: (context, feedProvider, child) {
        if (feedProvider.discoverTrips.isEmpty &&
            feedProvider.isDiscoverTripsLoading) {
          return const Center(child: CircularProgressIndicator());
        }

        if (feedProvider.discoverTrips.isEmpty &&
            feedProvider.discoverTripsError == null) {
          final searching = _searchController.text.trim().isNotEmpty &&
              feedProvider.discoverTripsQuery?.isNotEmpty == true;
          return AppFeedback.empty(
            context: context,
            icon: searching ? Icons.search_off : Icons.explore_outlined,
            title: searching ? 'No trips found' : 'Nothing to explore yet',
            subtitle: searching
                ? 'Try another title, place, or traveller'
                : 'Follow travellers to see their journeys here',
          );
        }

        if (feedProvider.discoverTripsError != null &&
            feedProvider.discoverTrips.isEmpty) {
          return AppFeedback.error(
            context: context,
            title: 'Couldn’t load trips',
            message: feedProvider.discoverTripsError!,
            onRetry: () {
              feedProvider.clearDiscoverTripsError();
              feedProvider.loadDiscoverTrips(refresh: true);
            },
          );
        }

        return RefreshIndicator(
          onRefresh: () async {
            feedProvider.loadDiscoverTrips(refresh: true);
          },
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isLandscape = constraints.maxWidth > constraints.maxHeight;
              final crossAxisCount = isLandscape ? 3 : 2;
              final childAspectRatio = isLandscape ? 0.7 : 0.75;

              return GridView.builder(
                controller: _tripsScrollController,
                padding: const EdgeInsets.all(12),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: crossAxisCount,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: childAspectRatio,
                ),
                itemCount:
                    feedProvider.discoverTrips.length +
                    (feedProvider.isDiscoverTripsLoading &&
                            feedProvider.hasMoreDiscoverTrips
                        ? 1
                        : 0),
                itemBuilder: (context, index) {
                  if (index == feedProvider.discoverTrips.length) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final trip = feedProvider.discoverTrips[index];
                  return _buildDiscoverTripCard(context, trip);
                },
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildDiscoverTripCard(BuildContext context, Trip trip) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push(
          '/trip/${trip.id}',
          extra: {'from': '/home', 'tab': 'discover'},
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Cover image
            Expanded(
              flex: 5,
              child: () {
                final coverUrl = trip.coverMedia?.url;
                if (coverUrl == null) {
                  return _buildTripPlaceholder(context, trip);
                }
                return Image.network(
                  buildOptimizedImageUrl(coverUrl, width: 1600),
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) {
                    return _buildTripPlaceholder(context, trip);
                  },
                );
              }(),
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: _buildCompactStatusBadge(context, trip.status),
                      ),
                      if (trip.mood != null)
                        Text(
                          _getTripMoodEmoji(trip.mood!),
                          style: const TextStyle(fontSize: 12),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  if (trip.title.isNotEmpty)
                    Text(
                      trip.title,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  const SizedBox(height: 3),
                  if (trip.destinations.isNotEmpty)
                    Text(
                      trip.destinations.first,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 10,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  const SizedBox(height: 4),
                  if (trip.user != null)
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 7,
                          backgroundColor: Theme.of(
                            context,
                          ).colorScheme.primary,
                          backgroundImage: trip.user!.avatarUrl != null
                              ? NetworkImage(trip.user!.avatarUrl!)
                              : null,
                          child: trip.user!.avatarUrl == null
                              ? Text(
                                  trip.user!.name
                                          ?.substring(0, 1)
                                          .toUpperCase() ??
                                      'U',
                                  style: TextStyle(
                                    fontSize: 7,
                                    fontWeight: FontWeight.bold,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onPrimary,
                                  ),
                                )
                              : null,
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            trip.user!.name ?? 'Unknown',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  fontWeight: FontWeight.w500,
                                  fontSize: 10,
                                ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTripPlaceholder(BuildContext context, Trip trip) {
    return TripCoverPlaceholder(
      title: trip.title,
      destination:
          trip.destinations.isNotEmpty ? trip.destinations.first : null,
      iconSize: 28,
      compact: true,
    );
  }

  Widget _buildCompactStatusBadge(BuildContext context, TripStatus status) {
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
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
          fontSize: 9,
        ),
      ),
    );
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

  Widget _buildUserCard(
    BuildContext context,
    Map<String, dynamic> user,
    bool isFollowing,
    bool isFollowedBy,
  ) {
    final username = user['username'] ?? 'No username';
    final name = user['name'] ?? 'No name';
    final bio = user['bio'];
    final avatarUrl = user['avatarUrl'];
    final isPrivate = user['isPrivate'] ?? false;
    final userId = user['id'] as String;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: InkWell(
        onTap: () => context.push('/profile/$userId'),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              ChatAvatar(
                radius: 24,
                avatarUrl: avatarUrl as String?,
                name: name is String ? name : null,
                username: username is String ? username : null,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            name,
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w600),
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
                          ),
                        ),
                        if (isPrivate)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.upcoming.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: AppTheme.upcoming.withValues(alpha: 0.45),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.lock_outline,
                                  size: 11,
                                  color: AppTheme.upcoming,
                                ),
                                const SizedBox(width: 2),
                                const Text(
                                  'Private',
                                  style: TextStyle(
                                    color: AppTheme.upcoming,
                                    fontSize: 9,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                    Text(
                      username,
                      style: Theme.of(
                        context,
                      ).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                    if (bio != null && bio.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        bio,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 105,
                child: Consumer<UserProvider>(
                  builder: (context, userProvider, child) {
                    final isProcessing =
                        userProvider.isProcessingRequestId == userId;
                    final detailedStatus = userProvider.getDetailedFollowStatus(
                      userId,
                    );
                    final isFollowing = detailedStatus?.isFollowing ?? false;
                    final isRequestPending =
                        detailedStatus?.isRequestPending ?? false;
                    final isPrivate = detailedStatus?.isPrivate ?? false;

                    if (isFollowing || isRequestPending) {
                      return OutlinedButton(
                        onPressed: isProcessing
                            ? null
                            : () => _toggleFollow(userId, isFollowing),
                        style: OutlinedButton.styleFrom(
                          foregroundColor:
                              Theme.of(context).colorScheme.onSurface,
                          backgroundColor: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(
                                alpha:
                                    Theme.of(context).brightness == Brightness.dark
                                        ? 0.08
                                        : 0.04,
                              ),
                          side: BorderSide(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(
                                  alpha: Theme.of(context).brightness ==
                                          Brightness.dark
                                      ? 0.18
                                      : 0.10,
                                ),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                        ),
                        child: isProcessing
                            ? const SizedBox(
                                height: 14,
                                width: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  isFollowing ? 'Following' : 'Requested',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                      );
                    } else {
                      return ElevatedButton(
                        onPressed: isProcessing
                            ? null
                            : () => _toggleFollow(userId, isFollowing),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Theme.of(
                            context,
                          ).colorScheme.secondary,
                          foregroundColor: Theme.of(
                            context,
                          ).colorScheme.onSecondary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                        ),
                        child: isProcessing
                            ? const SizedBox(
                                height: 14,
                                width: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    Colors.white,
                                  ),
                                ),
                              )
                            : FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  isPrivate ? 'Request' : 'Follow',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                      );
                    }
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
