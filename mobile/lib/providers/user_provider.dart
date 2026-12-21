import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:tripthread/models/follow_status.dart';
import 'package:tripthread/models/unified_notification.dart';
import 'package:tripthread/models/user.dart';
import 'package:tripthread/services/api_service.dart';
import 'package:tripthread/services/metadata_cache_service.dart';

class FollowStatus {
  final bool isFollowing;
  final bool isFollowedBy;
  final bool isRequestPending;
  final bool isPrivate;
  final String? requestId;
  final String? requestStatus;

  FollowStatus({
    this.isFollowing = false,
    this.isFollowedBy = false,
    this.isRequestPending = false,
    this.isPrivate = false,
    this.requestId,
    this.requestStatus,
  });

  factory FollowStatus.fromJson(Map<String, dynamic> json) {
    return FollowStatus(
      isFollowing: json['isFollowing'] ?? false,
      isFollowedBy: json['isFollowedBy'] ?? false,
      isRequestPending: json['isRequestPending'] ?? false,
      isPrivate: json['isPrivate'] ?? false,
      requestId: json['requestId'],
      requestStatus: json['requestStatus'],
    );
  }
}

class DetailedFollowStatus {
  final bool isFollowing;
  final bool isFollowedBy;
  final bool isRequestPending;
  final bool isPrivate;
  final String? requestId;
  final String? requestStatus;

  DetailedFollowStatus({
    this.isFollowing = false,
    this.isFollowedBy = false,
    this.isRequestPending = false,
    this.isPrivate = false,
    this.requestId,
    this.requestStatus,
  });

  factory DetailedFollowStatus.fromJson(Map<String, dynamic> json) {
    return DetailedFollowStatus(
      isFollowing: json['isFollowing'] ?? false,
      isFollowedBy: json['isFollowedBy'] ?? false,
      isRequestPending: json['isRequestPending'] ?? false,
      isPrivate: json['isPrivate'] ?? false,
      requestId: json['requestId'],
      requestStatus: json['requestStatus'],
    );
  }

  Map<String, dynamic> toJson() => {
    'isFollowing': isFollowing,
    'isFollowedBy': isFollowedBy,
    'isRequestPending': isRequestPending,
    'isPrivate': isPrivate,
    'requestId': requestId,
    'requestStatus': requestStatus,
  };
}

class UserProvider extends ChangeNotifier {
  final ApiService _apiService;
  final MetadataCacheService? _metadataCache;
  String? _followRequestsError;
  String? isProcessingRequestId;
  /// When handling a follow request, true = accept in flight, false = reject in flight.
  bool? _followRequestActionIsAccept;

  UserProvider({
    required ApiService apiService,
    MetadataCacheService? metadataCache,
  })  : _apiService = apiService,
        _metadataCache = metadataCache;

  Future<User?> getCurrentUser() async {
    try {
      final response = await _apiService.getCurrentUser();
      if (response.success && response.data != null) {
        _userCache[response.data!.id] = response.data!;
        notifyListeners();
        return response.data;
      }
      return null;
    } catch (e) {
      debugPrint('Get current user error: $e');
      return null;
    }
  }

  // --- STATE ---
  final Map<String, User?> _userCache = {};
  final Map<String, UserStats?> _statsCache = {};
  final Map<String, DetailedFollowStatus?> _detailedFollowStatusCache = {};
  final List<FollowRequestDto> _pendingFollowRequests = [];

  /// Tracks which user's metadata we've already warmed this session (to avoid duplicate load+refresh).
  String? _lastMetadataWarmedUserId;

  final List<Map<String, dynamic>> _discoverUsers = [];
  bool _isLoading = false;
  bool _isDiscoverLoading = false;
  bool _isFollowRequestsLoading = false;
  String? _error;
  String? _discoverError;
  int _discoverPage = 1;
  bool _hasMoreUsers = true;
  int _discoverUsersTotal = 0;
  int _discoverSearchGeneration = 0;

  List<UnifiedNotificationItem> _unifiedNotifications = [];
  bool _isNotificationsLoading = false;
  bool _notificationsLoadMore = false;
  bool _hasMoreNotifications = true;
  String? _notificationsCursor;
  String? _unifiedNotificationsError;
  int _unreadNotificationCount = 0;

  // --- GETTERS ---
  bool get isLoading => _isLoading;
  bool get isDiscoverLoading => _isDiscoverLoading;
  bool get isFollowRequestsLoading => _isFollowRequestsLoading;
  String? get error => _error;
  String? get discoverError => _discoverError;
  List<Map<String, dynamic>> get discoverUsers => _discoverUsers;
  bool get hasMoreUsers => _hasMoreUsers;
  int get discoverUsersTotal => _discoverUsersTotal;
  List<FollowRequestDto> get pendingFollowRequests => _pendingFollowRequests;
  String? get followRequestsError => _followRequestsError;
  bool? get followRequestActionIsAccept => _followRequestActionIsAccept;
  List<UnifiedNotificationItem> get unifiedNotifications =>
      _unifiedNotifications;
  bool get isNotificationsLoading => _isNotificationsLoading;
  bool get notificationsLoadMore => _notificationsLoadMore;
  bool get hasMoreNotifications => _hasMoreNotifications;
  String? get unifiedNotificationsError => _unifiedNotificationsError;
  int get unreadNotificationCount => _unreadNotificationCount;

  User? getUser(String userId) => _userCache[userId];
  UserStats? getUserStats(String userId) => _statsCache[userId];
  DetailedFollowStatus? getDetailedFollowStatus(String userId) =>
      _detailedFollowStatusCache[userId];

  /// Removes cached profile data for [userId]. Call after follow/unfollow so the
  /// next loadProfileData fetches fresh data (e.g. avatar, full profile).
  void invalidateUserCache(String userId) {
    _userCache.remove(userId);
    _statsCache.remove(userId);
    _detailedFollowStatusCache.remove(userId);
    notifyListeners();
  }

  // --- METHODS ---
  void clearError() {
    _error = null;
    notifyListeners();
  }

  /// Call once when app becomes authenticated (e.g. from auth listener).
  /// Loads cache from disk then refreshes in background. Idempotent per [userId] per session.
  /// Pass [currentUser] to seed in-memory cache so persisted metadata includes the user.
  void warmMetadataCacheIfNeeded(String userId, {User? currentUser}) {
    if (_lastMetadataWarmedUserId == userId) return;
    _lastMetadataWarmedUserId = userId;
    if (currentUser != null) {
      _userCache[userId] = currentUser;
    }
    unawaited(_warmMetadataCacheIfNeededAsync(userId));
  }

  Future<void> _warmMetadataCacheIfNeededAsync(String userId) async {
    await loadFromCache(userId);
    await refreshMetadataInBackground(userId);
  }

  /// Loads cached metadata for [userId] from local storage and applies to state.
  /// Use after login so profile/stats/requests show immediately; then call
  /// [refreshMetadataInBackground] to fetch fresh data.
  Future<void> loadFromCache(String userId) async {
    final cache = _metadataCache;
    if (cache == null) return;
    try {
      final data = await cache.loadUserMetadata(userId);
      if (data.isEmpty) return;

      final userJson = data['user'] as Map<String, dynamic>?;
      if (userJson != null) {
        try {
          _userCache[userId] = User.fromJson(userJson);
        } catch (_) {}
      }
      final statsJson = data['stats'] as Map<String, dynamic>?;
      if (statsJson != null) {
        try {
          _statsCache[userId] = UserStats.fromJson(statsJson);
        } catch (_) {}
      }
      final requestsList = data['pendingFollowRequests'];
      if (requestsList is List && requestsList.isNotEmpty) {
        try {
          _pendingFollowRequests.clear();
          for (final e in requestsList) {
            if (e is Map<String, dynamic>) {
              _pendingFollowRequests.add(FollowRequestDto.fromJson(e));
            }
          }
        } catch (_) {}
      }
      notifyListeners();
    } catch (e, st) {
      debugPrint('[UserProvider] loadFromCache error: $e\n$st');
    }
  }

  /// Fetches fresh stats and follow requests from API for [userId] (current user),
  /// updates state and persists to cache. Call in background after [loadFromCache].
  Future<void> refreshMetadataInBackground(String userId) async {
    try {
      final stats = await fetchUserStats(userId);
      await loadPendingFollowRequests();
      await _persistCurrentUserMetadata(userId);
      if (stats != null) notifyListeners();
    } catch (e, st) {
      debugPrint('[UserProvider] refreshMetadataInBackground error: $e\n$st');
    }
  }

  Future<void> _persistCurrentUserMetadata(String currentUserId) async {
    final cache = _metadataCache;
    if (cache == null) return;
    try {
      final user = _userCache[currentUserId];
      final stats = _statsCache[currentUserId];
      await cache.saveUserMetadata(
        userId: currentUserId,
        user: user,
        stats: stats,
        pendingFollowRequests: _pendingFollowRequests.isEmpty ? null : _pendingFollowRequests,
      );
    } catch (e, st) {
      debugPrint('[UserProvider] _persistCurrentUserMetadata error: $e\n$st');
    }
  }

  Future<void> loadProfileData(String userId, String currentUserId) async {
    _isLoading = true;
    notifyListeners();
    try {
      await Future.wait([
        fetchUser(userId),
        fetchUserStats(userId),
        fetchDetailedFollowStatus(userId),
        if (userId == currentUserId) loadPendingFollowRequests(),
      ]);
      if (userId == currentUserId) {
        await _persistCurrentUserMetadata(currentUserId);
      }
    } catch (e) {
      _error = 'Failed to load profile data';
      debugPrint('loadProfileData: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<User?> fetchUser(String userId) async {
    try {
      final response = await _apiService.getUser(userId);
      if (response.success && response.data != null) {
        _userCache[userId] = response.data!;
        notifyListeners();
        return response.data;
      } else {
        _error = response.error ?? 'Failed to fetch user';
        notifyListeners();
      }
    } catch (e) {
      _error = 'An unexpected error occurred while fetching user.';
      notifyListeners();
      debugPrint('Fetch user error: $e');
    }
    return null;
  }

  final Map<String, Future<UserStats?>> _statsInFlight = {};
  Future<void>? _followRequestsInFlight;

  Future<UserStats?> fetchUserStats(String userId) {
    final existing = _statsInFlight[userId];
    if (existing != null) return existing;
    final flight = _fetchUserStats(userId);
    _statsInFlight[userId] = flight;
    return flight.whenComplete(() {
      _statsInFlight.remove(userId);
    });
  }

  Future<UserStats?> _fetchUserStats(String userId) async {
    try {
      final response = await _apiService.getUserStats(userId);
      if (response.success && response.data != null) {
        _statsCache[userId] = response.data!;
        notifyListeners();
        return response.data;
      }
    } catch (e) {
      debugPrint('Fetch user stats error: $e');
    }
    return null;
  }

  Future<DetailedFollowStatus?> fetchDetailedFollowStatus(String userId) async {
    try {
      final response = await _apiService.getDetailedFollowStatus(userId);
      if (response.success && response.data != null) {
        final status = DetailedFollowStatus.fromJson(response.data!.toJson());
        _detailedFollowStatusCache[userId] = status;
        notifyListeners();
        return status;
      }
    } catch (e) {
      _error = "Failed to fetch follow status";
      notifyListeners();
      debugPrint('Fetch detailed follow status error: $e');
    }
    return null;
  }

  Future<void> loadPendingFollowRequests() {
    final existing = _followRequestsInFlight;
    if (existing != null) return existing;
    final flight = _loadPendingFollowRequests();
    _followRequestsInFlight = flight;
    return flight.whenComplete(() {
      if (identical(_followRequestsInFlight, flight)) {
        _followRequestsInFlight = null;
      }
    });
  }

  Future<void> _loadPendingFollowRequests() async {
    _isFollowRequestsLoading = true;
    _followRequestsError = null;
    notifyListeners();
    try {
      final response = await _apiService.getPendingFollowRequests();
      if (response.success && response.data != null) {
        _pendingFollowRequests.clear();
        _pendingFollowRequests.addAll(response.data!);
        _followRequestsError = null;
      } else {
        _followRequestsError =
            response.error ?? "Failed to load follow requests";
      }
    } catch (e) {
      _followRequestsError =
          "An unexpected error occurred while loading requests.";
      debugPrint('Load pending follow requests error: $e');
    } finally {
      _isFollowRequestsLoading = false;
      notifyListeners();
    }
  }

  // --- ACTIONS (Follow, Unfollow, Requests) ---
  Future<bool> sendFollowRequest(String userId, {String? currentUserId}) async {
    try {
      _isLoading = true;
      _followRequestsError = null;
      notifyListeners();
      final response = await _apiService.followUser(userId);
      if (response.success) {
        await fetchDetailedFollowStatus(userId);
        // Refresh current user's stats to update following count (only if actually following, not just request sent)
        // For public profiles, following count increases immediately
        // For private profiles, following count doesn't change until request is accepted
        if (currentUserId != null) {
          // Check if we're actually following (public profile) or just sent request (private profile)
          final status = getDetailedFollowStatus(userId);
          if (status?.isFollowing == true) {
            await fetchUserStats(currentUserId);
            await fetchUserStats(userId);
          }
        }
        // Refresh pending follow requests to update notification count
        // This ensures the notification icon shows the new request
        await loadPendingFollowRequests();
        notifyListeners();
        if (currentUserId != null) {
          unawaited(_persistCurrentUserMetadata(currentUserId));
        }
        return true;
      } else {
        _followRequestsError =
            response.error ?? 'Failed to send follow request';
        notifyListeners();
        return false;
      }
    } catch (e) {
      _followRequestsError = 'Failed to send follow request';
      notifyListeners();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> followUser(String userId, {String? currentUserId}) async {
    return sendFollowRequest(userId, currentUserId: currentUserId);
  }

  Future<bool> unfollowUser(String userId, {String? currentUserId}) async {
    try {
      _isLoading = true;
      _error = null;
      notifyListeners();
      final response = await _apiService.unfollowUser(userId);
      if (response.success) {
        await fetchDetailedFollowStatus(userId);
        if (currentUserId != null) {
          await fetchUserStats(currentUserId);
        }
        await fetchUserStats(userId);
        notifyListeners();
        if (currentUserId != null) {
          unawaited(_persistCurrentUserMetadata(currentUserId));
        }
        return true;
      }
      _error = response.error ?? 'Failed to unfollow user';
      notifyListeners();
      return false;
    } catch (e) {
      _error = 'An unexpected error occurred';
      notifyListeners();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> cancelFollowRequest(
    String userId, {
    String? currentUserId,
  }) async {
    try {
      _isLoading = true;
      _error = null;
      notifyListeners();
      final response = await _apiService.unfollowUser(userId);
      if (response.success) {
        await fetchDetailedFollowStatus(userId);
        // Refresh current user's stats to update following count
        if (currentUserId != null) {
          await fetchUserStats(currentUserId);
        }
        notifyListeners();
        if (currentUserId != null) {
          unawaited(_persistCurrentUserMetadata(currentUserId));
        }
        return true;
      }
      _error = response.error ?? 'Failed to cancel request';
      notifyListeners();
      return false;
    } catch (e) {
      _error = 'Failed to cancel request';
      notifyListeners();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> acceptFollowRequest(String requestId) async {
    try {
      _isFollowRequestsLoading = true;
      isProcessingRequestId = requestId;
      _followRequestActionIsAccept = true;
      notifyListeners();

      // Get the request to find followerId before accepting
      final request = _pendingFollowRequests.firstWhere(
        (r) => r.id == requestId,
        orElse: () => throw Exception('Request not found'),
      );
      final followerId = request.followerId;
      final followeeId = request.followeeId;

      final response = await _apiService.acceptFollowRequest(requestId);
      if (response.success) {
        _pendingFollowRequests.removeWhere(
          (request) => request.id == requestId,
        );

        // Update stats for both users after accepting
        // Current user (followee) gets a new follower
        await fetchUserStats(followeeId);
        // Follower gets a new following
        await fetchUserStats(followerId);

        notifyListeners();
        unawaited(_persistCurrentUserMetadata(followeeId));
        return true;
      }
      _followRequestsError =
          response.error ?? 'Failed to accept follow request';
      return false;
    } catch (e) {
      _followRequestsError = 'Failed to accept follow request';
      return false;
    } finally {
      _isFollowRequestsLoading = false;
      isProcessingRequestId = null;
      _followRequestActionIsAccept = null;
      notifyListeners();
    }
  }

  Future<bool> rejectFollowRequest(String requestId) async {
    try {
      _isFollowRequestsLoading = true;
      isProcessingRequestId = requestId;
      _followRequestActionIsAccept = false;
      notifyListeners();

      // Get the request to find followerId before rejecting
      // Note: Rejecting doesn't change stats, but we keep this for consistency
      final request = _pendingFollowRequests.firstWhere(
        (r) => r.id == requestId,
        orElse: () => throw Exception('Request not found'),
      );
      final followeeId = request.followeeId;

      final response = await _apiService.rejectFollowRequest(requestId);
      if (response.success) {
        _pendingFollowRequests.removeWhere(
          (request) => request.id == requestId,
        );

        // Stats don't change on reject, but refresh to ensure consistency
        await fetchUserStats(followeeId);

        notifyListeners();
        unawaited(_persistCurrentUserMetadata(followeeId));
        return true;
      }
      _followRequestsError =
          response.error ?? 'Failed to reject follow request';
      return false;
    } catch (e) {
      _followRequestsError = 'Failed to reject follow request';
      return false;
    } finally {
      isProcessingRequestId = null;
      _followRequestActionIsAccept = null;
      _isFollowRequestsLoading = false;
      notifyListeners();
    }
  }

  // --- Discover Functions ---
  Future<void> searchUsers({
    String? search,
    bool refresh = false,
    bool prioritizeFollowed = false,
  }) async {
    if (!refresh && (_isDiscoverLoading || !_hasMoreUsers)) return;
    if (refresh) {
      _discoverPage = 1;
      _discoverUsers.clear();
      _hasMoreUsers = true;
      _discoverUsersTotal = 0;
      _discoverError = null;
    }
    final generation = ++_discoverSearchGeneration;
    _isDiscoverLoading = true;
    notifyListeners();
    try {
      final response = await _apiService.searchUsersPage(
        search: search,
        page: _discoverPage,
        prioritizeFollowed: prioritizeFollowed,
      );
      if (generation != _discoverSearchGeneration) return;
      if (response.success && response.data != null) {
        final page = response.data!;
        _discoverUsers.addAll(page.users);
        _discoverUsersTotal = page.total;
        _hasMoreUsers = page.hasNext;
        _discoverError = null;
        if (_hasMoreUsers) {
          _discoverPage++;
        }
        notifyListeners();
        final userIds = page.users
            .map((user) => user['id'] as String)
            .where((id) => id.isNotEmpty)
            .toList();
        if (userIds.isNotEmpty) {
          await Future.wait(
            userIds.map((userId) => fetchDetailedFollowStatus(userId)),
          );
        }
      } else {
        _discoverError = response.error ?? "Failed to search users";
      }
    } catch (e) {
      if (generation != _discoverSearchGeneration) return;
      _discoverError = "An error occurred while searching users";
    } finally {
      if (generation == _discoverSearchGeneration) {
        _isDiscoverLoading = false;
        notifyListeners();
      }
    }
  }

  Future<bool> updateProfile({
    required String userId,
    String? name,
    String? username,
    String? bio,
    String? avatarUrl,
    bool? isPrivate,
  }) async {
    try {
      _isLoading = true;
      _error = null;
      notifyListeners();
      final response = await _apiService.updateProfile(
        name: name,
        username: username,
        bio: bio,
        avatarUrl: avatarUrl,
        isPrivate: isPrivate,
      );
      if (response.success && response.data != null) {
        _userCache[userId] = response.data!;
        notifyListeners();
        return true;
      }
      _error = response.error ?? 'Failed to update profile';
      return false;
    } catch (e) {
      _error = 'An unexpected error occurred';
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // --- Discover Methods ---
  void updateFollowStatus(String userId, bool isFollowing) {
    final index = _discoverUsers.indexWhere((user) => user['id'] == userId);
    if (index != -1) {
      _discoverUsers[index]['isFollowing'] = isFollowing;
    }
    _detailedFollowStatusCache[userId] = DetailedFollowStatus(
      isFollowing: isFollowing,
      isFollowedBy: _detailedFollowStatusCache[userId]?.isFollowedBy ?? false,
      isRequestPending: false,
      isPrivate: _detailedFollowStatusCache[userId]?.isPrivate ?? false,
    );
    notifyListeners();
  }

  void clearDiscoverError() {
    _discoverError = null;
    notifyListeners();
  }

  void resetDiscover() {
    _discoverSearchGeneration++;
    _discoverUsers.clear();
    _discoverPage = 1;
    _hasMoreUsers = true;
    _discoverUsersTotal = 0;
    _discoverError = null;
    _isDiscoverLoading = false;
    notifyListeners();
  }

  bool isUserPrivate(String userId) {
    final user = _userCache[userId];
    return user?.isPrivate ?? false;
  }

  void clearCache() {
    _userCache.clear();
    _statsCache.clear();
    _detailedFollowStatusCache.clear();
    _pendingFollowRequests.clear();
    _unifiedNotifications.clear();
    _notificationsCursor = null;
    _unreadNotificationCount = 0;
    _lastMetadataWarmedUserId = null;
    unawaited(_metadataCache?.clearAll());
    notifyListeners();
  }

  Future<void> loadUnifiedNotifications() async {
    _isNotificationsLoading = true;
    _unifiedNotificationsError = null;
    _hasMoreNotifications = true;
    // Reset cursor to null for fresh load (first page doesn't need cursor)
    // Server will return nextCursor in response for subsequent pagination
    _notificationsCursor = null;
    notifyListeners();
    try {
      final response = await _apiService.getUnifiedNotifications(limit: 30);
      if (response.success && response.data != null) {
        _unifiedNotifications = response.data!.items;
        _hasMoreNotifications = response.data!.hasMore;
        // Store cursor from server for loadMore pagination
        _notificationsCursor = response.data!.nextCursor;
        _unifiedNotificationsError = null;
      } else {
        _unifiedNotificationsError =
            response.error ?? 'Failed to load notifications';
      }
    } catch (e) {
      _unifiedNotificationsError =
          'An unexpected error occurred while loading notifications';
      debugPrint('Load unified notifications error: $e');
    } finally {
      _isNotificationsLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadMoreUnifiedNotifications() async {
    if (_notificationsLoadMore || !_hasMoreNotifications) return;
    if (_notificationsCursor == null || _notificationsCursor!.isEmpty) return;
    _notificationsLoadMore = true;
    notifyListeners();
    try {
      final response = await _apiService.getUnifiedNotifications(
        limit: 30,
        cursor: _notificationsCursor,
      );
      if (response.success && response.data != null) {
        final newItems = response.data!.items;
        final seen = _unifiedNotifications.map((n) => n.id).toSet();
        for (final n in newItems) {
          if (!seen.contains(n.id)) {
            seen.add(n.id);
            _unifiedNotifications.add(n);
          }
        }
        _hasMoreNotifications = response.data!.hasMore;
        _notificationsCursor = response.data!.nextCursor;
      }
    } catch (e) {
      debugPrint('Load more notifications error: $e');
    } finally {
      _notificationsLoadMore = false;
      notifyListeners();
    }
  }

  Future<void> loadUnreadNotificationCount() async {
    try {
      final response = await _apiService.getUnreadNotificationCount();
      if (response.success && response.data != null) {
        _unreadNotificationCount = response.data!;
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Load unread notification count error: $e');
    }
  }

  bool markNotificationReadLocal(String notificationId) {
    final index = _unifiedNotifications.indexWhere(
      (n) => n.id == notificationId,
    );
    if (index < 0) return false;

    final n = _unifiedNotifications[index];
    final wasUnread = n.readAt == null || n.readAt!.isEmpty;
    if (!wasUnread) return false;

    _unifiedNotifications[index] = n.copyWith(
      readAt: DateTime.now().toIso8601String(),
    );
    _unreadNotificationCount = (_unreadNotificationCount - 1).clamp(0, 999999);
    notifyListeners();
    return true;
  }
}
