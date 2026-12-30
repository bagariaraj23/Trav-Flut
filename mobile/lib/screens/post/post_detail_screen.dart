import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:tripthread/models/trip.dart';
import 'package:tripthread/providers/auth_provider.dart';
import 'package:tripthread/providers/engagement_provider.dart';
import 'package:tripthread/providers/feed_provider.dart';
import 'package:tripthread/services/api_service.dart';
import 'package:tripthread/services/trip_service.dart';
import 'package:tripthread/utils/cloudinary_utils.dart';
import 'package:tripthread/widgets/chat/chat_avatar.dart';
import 'package:tripthread/widgets/engagement/engagement_action_bar.dart';
import 'package:tripthread/widgets/mention_text.dart';
import 'package:tripthread/widgets/sheets/comment_bottom_sheet.dart';
import 'package:tripthread/widgets/sheets/share_bottom_sheet.dart';
import 'package:tripthread/utils/route_navigation.dart';

class PostDetailScreen extends StatefulWidget {
  final String entityType;
  final String entityId;
  final String? scrollToCommentId;

  const PostDetailScreen({
    super.key,
    required this.entityType,
    required this.entityId,
    this.scrollToCommentId,
  });

  @override
  State<PostDetailScreen> createState() => _PostDetailScreenState();
}

class _PostDetailScreenState extends State<PostDetailScreen> {
  TripFinalPost? _post;
  bool _isLoading = true;
  String? _error;
  bool _commentSheetOpened = false;

  @override
  void initState() {
    super.initState();
    _loadPost();
  }

  Future<void> _loadPost() async {
    if (!mounted) return;

    // Guard: TRIP_THREAD_ENTRY is not a standalone post — redirect user
    if (widget.entityType == 'TRIP_THREAD_ENTRY') {
      setState(() {
        _error = 'Thread entries must be viewed from the trip thread.';
        _isLoading = false;
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });
    final api = context.read<ApiService>();
    final response = await api.getPost(widget.entityType, widget.entityId);
    if (!mounted) return;
    if (response.success && response.data != null) {
      try {
        final post = TripFinalPost.fromJson(response.data!);
        context.read<EngagementProvider>().setLikeStatus(post.id, post.hasLiked);
        context.read<EngagementProvider>().setLikeCount(post.id, post.likeCount);
        setState(() {
          _post = post;
          _isLoading = false;
          _error = null;
        });
        if (widget.scrollToCommentId != null && !_commentSheetOpened) {
          _commentSheetOpened = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _openCommentSheet(widget.scrollToCommentId!);
          });
        }
      } catch (e, stackTrace) {
        debugPrint('[PostDetailScreen] Failed to parse post response: $e');
        debugPrint('[PostDetailScreen] Stack trace: $stackTrace');
        setState(() {
          _error = 'Failed to load post: ${e.toString().split('\n').first}';
          _isLoading = false;
        });
      }
    } else {
      debugPrint(
        '[PostDetailScreen] API returned error: ${response.error} '
        '(entityType=${widget.entityType}, entityId=${widget.entityId})',
      );
      setState(() {
        _error = response.error ?? 'Failed to load post';
        _isLoading = false;
      });
    }
  }

  void _openCommentSheet([String? scrollToCommentId]) {
    if (_post == null) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => CommentBottomSheet(
        entityType: _post!.engagementEntityType,
        entityId: _post!.id,
        scrollToCommentId: scrollToCommentId,
      ),
    );
  }

  Future<void> _confirmDeleteFinalPost() async {
    final post = _post;
    if (post == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete post?'),
        content: const Text(
          'This removes the final post from feeds and deletes its likes and comments.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              'Delete',
              style: TextStyle(color: Theme.of(ctx).colorScheme.error),
            ),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final tripId = post.tripId;
    final res = post.isDirectPost
        ? await context.read<ApiService>().deleteDirectPost(post.id)
        : tripId == null || tripId.isEmpty
            ? null
            : await context.read<TripService>().deleteFinalPost(tripId);
    if (!mounted) return;
    if (res != null && res.success) {
      context.read<FeedProvider>().removeHomeFeedPostById(post.id);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Post deleted')),
      );
      context.pop();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res?.error ?? 'Could not delete post')),
      );
    }
  }

  String _formatDateTime(DateTime dateTime) {
    final now = DateTime.now();
    final difference = now.difference(dateTime);
    if (difference.inDays > 0) return '${difference.inDays}d ago';
    if (difference.inHours > 0) return '${difference.inHours}h ago';
    if (difference.inMinutes > 0) return '${difference.inMinutes}m ago';
    return 'Just now';
  }

  void _leavePost() {
    if (context.canPop()) {
      context.pop();
      return;
    }
    final extra = GoRouterState.of(context).extra;
    final from = extra is Map ? extra['from'] : null;
    if (from is String &&
        from.startsWith('/') &&
        !from.startsWith('//') &&
        !from.contains('://')) {
      context.go(from);
      return;
    }
    leaveRoute(context);
  }

  @override
  Widget build(BuildContext context) {
    final uid = context.watch<AuthProvider>().currentUser?.id;
    final isOwner = _post != null &&
        uid != null &&
        _post!.displayAuthorId == uid;

    return PopScope(
      canPop: GoRouter.of(context).canPop(),
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _leavePost();
      },
      child: Scaffold(
      appBar: AppBar(
        title: const Text('Post'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: _leavePost,
        ),
        actions: [
          if (isOwner)
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert),
              onSelected: (value) async {
                if (!mounted) return;
                if (value == 'edit') {
                  if (_post!.isDirectPost) {
                    context.push('/compose/${_post!.id}');
                  } else {
                    context.push('/trip/${_post!.tripId}/final-post');
                  }
                } else if (value == 'delete') {
                  await _confirmDeleteFinalPost();
                }
              },
              itemBuilder: (ctx) => const [
                PopupMenuItem(value: 'edit', child: Text('Edit')),
                PopupMenuItem(value: 'delete', child: Text('Delete')),
              ],
            ),
        ],
      ),
      body: _buildBody(),
    ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.error_outline,
                size: 64,
                color: Theme.of(context).colorScheme.error,
              ),
              const SizedBox(height: 16),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: _loadPost,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }
    if (_post == null) {
      return const Center(child: Text('Post not found'));
    }
    return SingleChildScrollView(
      child: _buildPostCard(context, _post!),
    );
  }

  Widget _buildPostCard(BuildContext context, TripFinalPost post) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                ChatAvatar(
                  radius: 20,
                  avatarUrl: post.displayAuthor?.avatarUrl,
                  username: post.displayAuthor?.username,
                  name: post.displayAuthor?.name,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        post.displayAuthor?.name ??
                            post.displayAuthor?.username ??
                            'Travel Story',
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        _formatDateTime(post.createdAt),
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (post.curatedMedia.isNotEmpty)
            SizedBox(
              height: 300,
              child: PageView.builder(
                itemCount: post.curatedMedia.length,
                itemBuilder: (context, index) {
                  return Container(
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(
                            alpha: Theme.of(context).brightness == Brightness.dark
                                ? 0.06
                                : 0.03,
                          ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.network(
                        buildOptimizedImageUrl(
                          post.curatedMedia[index],
                          width: 1600,
                        ),
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) {
                          return Container(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(
                                  alpha:
                                      Theme.of(context).brightness ==
                                              Brightness.dark
                                          ? 0.06
                                          : 0.03,
                                ),
                            child: Center(
                              child: Icon(
                                Icons.image_not_supported,
                                size: 48,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  );
                },
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                MentionText(
                  text: post.summaryText,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                if (post.isDirectPost &&
                    (post.locationName ?? '').trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    post.locationName!,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ],
                if (!post.isDirectPost && post.caption != null) ...[
                  const SizedBox(height: 8),
                  MentionText(
                    text: post.caption!,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context)
                          .colorScheme
                          .onSurfaceVariant
                          .withValues(alpha: 0.9),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: EngagementActionBar(
                          entityType: post.engagementEntityType,
                          entityId: post.id,
                          likeCount: post.likeCount,
                          commentCount: post.commentCount,
                          shareCount: post.shareCount,
                          hasLiked: post.hasLiked,
                          onCommentTap: () => _openCommentSheet(),
                          onShareTap: () {
                            showModalBottomSheet(
                              context: context,
                              backgroundColor: Colors.transparent,
                              builder: (context) => ShareBottomSheet(
                                entityType: post.engagementEntityType,
                                entityId: post.id,
                              ),
                            );
                          },
                          onLikeChanged: () {
                            final engagementProvider =
                                context.read<EngagementProvider>();
                            final newLikeCount =
                                engagementProvider.getLikeCount(post.id);
                            final newHasLiked =
                                engagementProvider.isLiked(post.id);
                            setState(() {
                              _post = post.copyWith(
                                likeCount: newLikeCount,
                                hasLiked: newHasLiked,
                              );
                            });
                          },
                        ),
                      ),
                    ),
                    if (!post.isDirectPost)
                      TextButton(
                        onPressed: () {
                          context.push(
                            '/trip/${post.tripId}/thread',
                            extra: {'from': '/post/${widget.entityType}/${widget.entityId}'},
                          );
                        },
                        child: const Text('View Trip'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
