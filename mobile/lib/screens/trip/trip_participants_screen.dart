import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:tripthread/providers/auth_provider.dart';
import 'package:tripthread/providers/trip_provider.dart';
import 'package:tripthread/models/trip.dart';
import 'package:tripthread/services/api_service.dart';
import 'package:tripthread/utils/app_layout.dart';
import 'package:tripthread/utils/trip_time_format.dart';
import 'package:tripthread/utils/app_theme.dart';
import 'package:tripthread/utils/route_navigation.dart';
import 'package:tripthread/utils/user_display_labels.dart';
import 'package:tripthread/widgets/chat/chat_avatar.dart';
import 'package:tripthread/widgets/safety/safety_actions.dart';

class TripParticipantsScreen extends StatefulWidget {
  final String tripId;

  const TripParticipantsScreen({super.key, required this.tripId});

  @override
  State<TripParticipantsScreen> createState() => _TripParticipantsScreenState();
}

class _TripParticipantsScreenState extends State<TripParticipantsScreen> {
  final _searchController = TextEditingController();
  Timer? _debounceTimer;
  Trip? _trip;
  List<TripParticipant> _participants = [];
  List<Map<String, dynamic>> _searchResults = [];
  bool _isSearching = false;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_onSearchChanged);
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    final tripProvider = context.read<TripProvider>();
    final trip = await tripProvider.getTrip(widget.tripId);
    if (mounted) {
      setState(() => _trip = trip);
    }
    await _loadParticipants();
    await _loadSentInvitations();
  }

  void _onSearchChanged() {
    final query = _searchController.text.trim();
    _debounceTimer?.cancel();
    if (query.isEmpty) {
      setState(() {
        _searchResults = [];
        _isSearching = false;
      });
      return;
    }
    setState(() {
      _isSearching = true;
    });
    _debounceTimer = Timer(const Duration(milliseconds: 500), () async {
      final apiService = context.read<ApiService>();
      final response = await apiService.searchUsers(search: query, limit: 10);
      if (!mounted) return;
      if (response.success && response.data != null) {
        setState(() {
          _searchResults = response.data!;
          _isSearching = false;
        });
      } else {
        setState(() {
          _searchResults = [];
          _isSearching = false;
        });
      }
    });
  }

  bool get _viewerIsTripOwner {
    final ownerId = _trip?.userId;
    if (ownerId == null) return false;
    return context.read<AuthProvider>().currentUser?.id == ownerId;
  }

  /// Owner-only API (`GET /trips/:id/invites` returns 403 for participants).
  Future<void> _loadSentInvitations() async {
    if (!_viewerIsTripOwner) return;
    try {
      final tripProvider = context.read<TripProvider>();
      await tripProvider.loadSentTripInvitations(widget.tripId);
    } catch (e) {
      debugPrint('Failed to load sent invitations: $e');
    }
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _searchController.removeListener(_onSearchChanged);
    _searchController.dispose();
    super.dispose();
  }

  List<TripParticipant> _withOwnerFirst(List<TripParticipant> list) {
    final trip = _trip;
    if (trip == null) return list;
    final ownerAlreadyListed = list.any((p) => p.userId == trip.userId);
    if (ownerAlreadyListed) return list;
    final ownerUser = trip.user;
    return [
      TripParticipant(
        id: 'owner-${trip.id}',
        tripId: trip.id,
        userId: trip.userId,
        role: 'owner',
        joinedAt: trip.createdAt,
        user: ownerUser,
      ),
      ...list,
    ];
  }

  Future<void> _loadParticipants() async {
    try {
      setState(() {});

      final apiService = context.read<ApiService>();
      final response = await apiService.getTripParticipants(widget.tripId);

      if (mounted) {
        setState(() {
          _participants = _withOwnerFirst(response);
        });
      }
    } catch (e) {
      debugPrint('[TripParticipants] load failed: $e');
      if (mounted) {
        setState(() {
          // Still surface the trip owner if the list endpoint fails partially.
          _participants = _withOwnerFirst(_participants);
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not refresh participants: $e')),
        );
      }
    }
  }

  Future<void> _sendInvitation(String receiverId) async {
    try {
      final tripProvider = context.read<TripProvider>();
      final success = await tripProvider.sendTripInvitation(
        widget.tripId,
        receiverId,
      );

      if (!mounted) return;
      if (success) {
        final messenger = ScaffoldMessenger.of(context);
        await _loadSentInvitations();
        if (!mounted) return;
        setState(() {});
        messenger.showSnackBar(
          const SnackBar(content: Text('Invitation sent successfully!')),
        );
      } else {
        final error = tripProvider.error ?? '';
        if (error.contains('Unique constraint failed') ||
            error.contains('pending invitation')) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'User already has a pending invitation or is already a participant.',
              ),
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                error.isNotEmpty ? error : 'Failed to send invitation',
              ),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  Future<void> _cancelInvitation(String inviteId) async {
    try {
      final tripProvider = context.read<TripProvider>();
      final success = await tripProvider.cancelTripInvitation(
        widget.tripId,
        inviteId,
      );

      if (!mounted) return;
      if (success) {
        await _loadSentInvitations();
        if (!mounted) return;
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Invitation cancelled successfully!')),
        );
      } else {
        final error = tripProvider.error ?? '';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error.isNotEmpty ? error : 'Failed to cancel invitation',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  Widget _getInvitationButtonForSearch(String userId) {
    final tripProvider = context.watch<TripProvider>();
    final matchingInvitations = tripProvider.sentTripInvitations
        .where(
          (invitation) =>
              invitation.receiverId == userId &&
              invitation.tripId == widget.tripId,
        )
        .toList();

    if (matchingInvitations.isNotEmpty) {
      final invitation = matchingInvitations.first;
      return InkWell(
        onTap: tripProvider.invitationCancelInviteId == invitation.id
            ? null
            : () => _cancelInvitation(invitation.id),
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: AppTheme.upcoming.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
                color: AppTheme.upcoming.withValues(alpha: 0.4), width: 1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (tripProvider.invitationCancelInviteId == invitation.id)
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppTheme.upcoming,
                  ),
                )
              else
                Icon(Icons.access_time, color: AppTheme.upcoming, size: 16),
              const SizedBox(width: 4),
              Text(
                'Pending',
                style: TextStyle(
                  color: AppTheme.upcoming,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return IconButton(
      onPressed:
          tripProvider.invitationSendReceiverId == userId ? null : () => _sendInvitation(userId),
      icon: tripProvider.invitationSendReceiverId == userId
          ? SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Theme.of(context).colorScheme.primary,
              ),
            )
          : const Icon(Icons.person_add),
      color: Theme.of(context).colorScheme.primary,
    );
  }

  Future<void> _removeParticipant(String userId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove Participant'),
        content: const Text(
          'Are you sure you want to remove this participant from the trip?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            child: const Text('Remove'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        final apiService = context.read<ApiService>();
        final messenger = ScaffoldMessenger.of(context);
        final tripId = widget.tripId;
        await apiService.removeTripParticipant(tripId, userId);

        if (!mounted) return;
        messenger.showSnackBar(
          const SnackBar(content: Text('Participant removed successfully!')),
        );
        await _loadParticipants();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to remove participant: ${e.toString()}'),
            ),
          );
        }
      }
    }
  }

  Widget _buildUserSearchResult(Map<String, dynamic> user) {
    final avatarUrl = user['avatarUrl'] as String?;
    final userId = user['id'] as String;
    final uname = user['username'] as String?;
    final displayName = user['name'] as String?;
    final primary = userPrimaryLabel(
      id: userId,
      username: uname,
      name: displayName,
    );
    final secondary =
        userSecondaryName(username: uname, name: displayName);

    final isParticipant = _participants.any((p) => p.userId == userId);

    return Container(
      width: 200,
      margin: const EdgeInsets.only(right: 12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              ChatAvatar(
                radius: 20,
                avatarUrl: avatarUrl,
                username: uname,
                name: displayName,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      primary,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (secondary != null)
                      Text(
                        secondary,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontSize: 12,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
              if (isParticipant)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.live.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: AppTheme.live.withValues(alpha: 0.35),
                      width: 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.check_circle,
                        color: AppTheme.live,
                        size: 16,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Member',
                        style: TextStyle(
                          color: AppTheme.live,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                )
              else
                _getInvitationButtonForSearch(userId),
            ],
          ),
        ),
      ),
    );
  }

  bool _canLeaveTrip() {
    final u = context.read<AuthProvider>().currentUser;
    if (_trip == null || u == null) return false;
    if (_trip!.userId == u.id) return false;
    return _participants.any((p) => p.userId == u.id);
  }

  Future<void> _leaveTrip() async {
    final tripProvider = context.read<TripProvider>();
    final choice = await showDialog<_LeaveTripChoice>(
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
            onPressed: () => Navigator.pop(ctx, _LeaveTripChoice.cancel),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, _LeaveTripChoice.keepEntries),
            child: const Text('Keep my entries'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(ctx, _LeaveTripChoice.removeEntries),
            child: const Text('Remove my entries'),
          ),
        ],
      ),
    );

    if (choice == null || choice == _LeaveTripChoice.cancel) {
      return;
    }

    final removeMyData = choice == _LeaveTripChoice.removeEntries;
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

  Widget _buildParticipantTile(TripParticipant participant) {
    final currentUser = context.read<AuthProvider>().currentUser;
    final isMe = currentUser?.id == participant.userId;
    final tripOwnerId = _trip?.userId;
    final isTripOwnerRow =
        tripOwnerId != null && participant.userId == tripOwnerId;
    final viewerIsTripOwner =
        tripOwnerId != null && currentUser?.id == tripOwnerId;
    final participantSecondary = userSecondaryName(
      username: participant.user?.username,
      name: participant.user?.name,
    );

    return ListTile(
      leading: ChatAvatar(
        radius: 22,
        avatarUrl: participant.user?.avatarUrl,
        username: participant.user?.username,
        name: participant.user?.name,
      ),
      title: Text(
        userPrimaryLabel(
          id: participant.userId,
          username: participant.user?.username,
          name: participant.user?.name,
        ),
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (participantSecondary != null) Text(participantSecondary),
          Text(
            'Role: ${participant.role}',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 12,
            ),
          ),
          Text(
            'Joined: ${formatLocalDate(participant.joinedAt)}',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 12,
            ),
          ),
        ],
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isTripOwnerRow)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark
                    ? AppTheme.darkMuted
                    : AppTheme.accentSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'Owner',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.secondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          if (!isMe)
            PopupMenuButton<String>(
              tooltip: 'Participant actions',
              onSelected: (value) {
                if (value == 'remove') {
                  _removeParticipant(participant.userId);
                } else if (value == 'safety') {
                  showUserSafetySheet(
                    context,
                    userId: participant.userId,
                    name: userPrimaryLabel(
                      id: participant.userId,
                      username: participant.user?.username,
                      name: participant.user?.name,
                    ),
                  );
                }
              },
              itemBuilder: (context) => [
                const PopupMenuItem(
                  value: 'safety',
                  child: Text('Restrict or block'),
                ),
                if (viewerIsTripOwner && !isTripOwnerRow)
                  PopupMenuItem(
                    value: 'remove',
                    child: Text(
                      'Remove',
                      style: TextStyle(color: Theme.of(context).colorScheme.error),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: GoRouter.of(context).canPop(),
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          leaveRoute(
            context,
            fallback: '/trip/${widget.tripId}',
            fallbackExtra: null,
          );
        }
      },
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        appBar: AppBar(
          title: const Text('Manage Participants'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => leaveRoute(
              context,
              fallback: '/trip/${widget.tripId}',
              fallbackExtra: null,
            ),
          ),
          actions: [
            if (_canLeaveTrip())
              TextButton(
                onPressed: _leaveTrip,
                child: const Text('Leave trip'),
              ),
          ],
        ),
        body: SafeArea(
          child: AppLayout.reading(
            context: context,
            child: Column(
            children: [
              // Search Section
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Invite Participants',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _searchController,
                      decoration: InputDecoration(
                        hintText: 'Search users by name or username...',
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: _isSearching
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: Padding(
                                  padding: EdgeInsets.all(8.0),
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              )
                            : _searchController.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() {
                                    _searchResults = [];
                                  });
                                },
                              )
                            : null,
                      ),
                    ),
                  ],
                ),
              ),
              // Search Results and Participants List
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_searchResults.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Search Results',
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 8),
                              ListView.builder(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: _searchResults.length,
                                itemBuilder: (context, index) {
                                  final user = _searchResults[index];
                                  return _buildUserSearchResult(user);
                                },
                              ),
                            ],
                          ),
                        ),
                      // Participants List
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 16,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Current Participants',
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 8),
                            ListView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: _participants.length,
                              itemBuilder: (context, index) {
                                final participant = _participants[index];
                                return _buildParticipantTile(participant);
                              },
                            ),
                          ],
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
      ),
    );
  }

}

enum _LeaveTripChoice { cancel, keepEntries, removeEntries }
