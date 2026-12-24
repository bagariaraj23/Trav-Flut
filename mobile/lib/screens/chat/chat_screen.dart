import 'package:tripthread/utils/count_label.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:tripthread/models/chat_conversation.dart';
import 'package:tripthread/models/chat_media_item.dart';
import 'package:tripthread/models/chat_message.dart';
import 'package:tripthread/providers/chat_provider.dart';
import 'package:tripthread/providers/auth_provider.dart';
import 'package:tripthread/services/api_service.dart';
import 'package:tripthread/services/media_service.dart';
import 'package:tripthread/widgets/chat/conversation_media_strip.dart';
import 'package:tripthread/widgets/media/local_file_image.dart';
import 'package:tripthread/utils/app_layout.dart';
import 'package:tripthread/utils/app_theme.dart';
import 'package:tripthread/utils/chat_navigation.dart';
import 'package:tripthread/utils/cloudinary_utils.dart';
import 'package:tripthread/utils/avatar_utils.dart';
import 'package:tripthread/utils/locale_dates.dart';

class ChatScreen extends StatefulWidget {
  final String conversationId;

  const ChatScreen({super.key, required this.conversationId});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  bool _loadingMore = false;
  ChatMessageModel? _replyingTo;
  List<XFile> _selectedMedia = [];
  bool _uploadingMedia = false;
  ChatMessageModel? _editingMessage;
  final Map<String, GlobalKey> _messageKeys = {};
  String? _highlightedMessageId;
  Timer? _highlightTimer;
  List<ChatParticipant> _mentionSuggestions = [];
  String? _activeMentionQuery;
  bool _dmClosed = false;
  String? _dmIncoming;

  Future<void> _handleMessageActions(ChatMessageModel message) async {
    try {
      if (message.deletedAt != null || !mounted) return;
      final action = await showModalBottomSheet<String>(
        context: context,
        builder: (context) => SafeArea(
          child: Material(
            color: Theme.of(context).colorScheme.surface,
            child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _MessageActionRow(
                icon: Icons.edit_outlined,
                label: 'Edit',
                onTap: () => Navigator.of(context).pop('edit'),
              ),
              _MessageActionRow(
                icon: Icons.delete_outline,
                label: 'Delete',
                onTap: () => Navigator.of(context).pop('delete'),
              ),
            ],
          ),
          ),
        ),
      );
      if (!mounted || action == null) return;
      if (action == 'edit') {
        _startEditing(message);
        return;
      }
      if (action != 'delete') return;
      final chat = context.read<ChatProvider>();
      final confirm = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Delete message'),
          content: const Text('This message will be replaced with "This message was deleted".'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Delete'),
            ),
          ],
        ),
      );
      if (confirm != true || !mounted) return;
      final ok = await chat.deleteMessage(widget.conversationId, message.id);
      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(chat.error ?? 'Failed to delete message')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open message actions')),
        );
      }
    }
  }

  void _startEditing(ChatMessageModel message) {
    setState(() {
      _editingMessage = message;
      _textController.text = message.content;
      _textController.selection = TextSelection.collapsed(
        offset: _textController.text.length,
      );
      _replyingTo = null;
      _mentionSuggestions = [];
      _activeMentionQuery = null;
    });
  }

  void _cancelEditing() {
    setState(() {
      _editingMessage = null;
      _textController.clear();
      _mentionSuggestions = [];
      _activeMentionQuery = null;
    });
  }

  Future<void> _submitEdit() async {
    final editing = _editingMessage;
    if (editing == null) return;
    final content = _textController.text.trim();
    if (content.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Message content cannot be empty')),
      );
      return;
    }
    final chat = context.read<ChatProvider>();
    final ok = await chat.editMessage(
      widget.conversationId,
      editing.id,
      content: content,
    );
    if (!mounted) return;
    if (ok) {
      setState(() {
        _editingMessage = null;
        _textController.clear();
        _mentionSuggestions = [];
        _activeMentionQuery = null;
      });
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(chat.error ?? 'Failed to edit message')),
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final chat = context.read<ChatProvider>();
      await chat.ensureConversationLoaded(widget.conversationId);
      if (!mounted) return;
      await chat.loadMessages(widget.conversationId);
      if (!mounted) return;
      await _loadDmSafety();
      if (!mounted) return;
      chat.markRead(widget.conversationId);
      _scrollController.addListener(_onScroll);
    });
  }

  Future<void> _loadDmSafety() async {
    final chat = context.read<ChatProvider>();
    ChatConversationSummary? conversation;
    for (final item in chat.conversations) {
      if (item.id == widget.conversationId) conversation = item;
    }
    if (conversation == null || conversation.type != 'DM') return;
    final myId = context.read<AuthProvider>().currentUser?.id;
    final other = conversation.participants.where((person) => person.userId != myId);
    if (other.isEmpty) return;
    final response = await context.read<ApiService>().getSafetyPair(other.first.userId);
    if (!mounted || response.data == null) return;
    final outgoing = response.data!['outgoing'];
    final incoming = response.data!['incoming'];
    setState(() {
      _dmClosed = outgoing != null || incoming != null;
      _dmIncoming = incoming as String?;
    });
  }

  void _onScroll() {
    if (_loadingMore) return;
    final chat = context.read<ChatProvider>();
    if (!chat.hasMoreMessages(widget.conversationId)) return;
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      _loadingMore = true;
      chat.loadMessages(widget.conversationId, loadMore: true).then((_) {
        if (mounted) _loadingMore = false;
      });
    }
  }

  @override
  void dispose() {
    _highlightTimer?.cancel();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _textController.dispose();
    super.dispose();
  }

  void _cancelReply() {
    setState(() {
      _replyingTo = null;
    });
  }

  void _startReply(ChatMessageModel msg) {
    setState(() {
      _replyingTo = msg;
    });
  }

  GlobalKey _messageKey(String id) {
    return _messageKeys.putIfAbsent(id, () => GlobalKey());
  }

  ChatConversationSummary? _currentConversation(ChatProvider chat) {
    for (final c in chat.conversations) {
      if (c.id == widget.conversationId) return c;
    }
    return null;
  }

  /// Returns true for any multi-participant conversation (GROUP or TRIP),
  /// enabling @mention autocomplete for all of them.
  bool _isMultiParticipantConversation(ChatProvider chat) {
    final type = _currentConversation(chat)?.type;
    return type == 'GROUP' || type == 'TRIP';
  }

  void _updateMentionSuggestions({
    required String text,
    required ChatProvider chat,
    required String currentUserId,
  }) {
    if (!_isMultiParticipantConversation(chat)) {
      if (_mentionSuggestions.isNotEmpty || _activeMentionQuery != null) {
        setState(() {
          _mentionSuggestions = [];
          _activeMentionQuery = null;
        });
      }
      return;
    }

    final cursor = _textController.selection.baseOffset >= 0
        ? _textController.selection.baseOffset
        : text.length;
    final safeCursor = cursor.clamp(0, text.length);
    final before = text.substring(0, safeCursor);
    final at = before.lastIndexOf('@');
    if (at < 0) {
      if (_mentionSuggestions.isNotEmpty || _activeMentionQuery != null) {
        setState(() {
          _mentionSuggestions = [];
          _activeMentionQuery = null;
        });
      }
      return;
    }

    final query = before.substring(at + 1);
    if (query.contains(RegExp(r'\s'))) {
      if (_mentionSuggestions.isNotEmpty || _activeMentionQuery != null) {
        setState(() {
          _mentionSuggestions = [];
          _activeMentionQuery = null;
        });
      }
      return;
    }

    final participants = _currentConversation(chat)?.participants ?? const <ChatParticipant>[];
    final q = query.toLowerCase();
    final filtered = participants.where((p) {
      if (p.userId == currentUserId) return false;
      final u = (p.username ?? '').trim().toLowerCase();
      if (u.isEmpty) return false;
      return q.isEmpty || u.startsWith(q);
    }).toList()
      ..sort((a, b) => (a.username ?? '').compareTo(b.username ?? ''));

    setState(() {
      _activeMentionQuery = query;
      _mentionSuggestions = filtered;
    });
  }

  void _insertMention(ChatParticipant participant) {
    final username = participant.username;
    if (username == null || username.trim().isEmpty) return;
    final text = _textController.text;
    final cursor = _textController.selection.baseOffset >= 0
        ? _textController.selection.baseOffset
        : text.length;
    final safeCursor = cursor.clamp(0, text.length);
    final before = text.substring(0, safeCursor);
    final after = text.substring(safeCursor);
    final at = before.lastIndexOf('@');
    if (at < 0) return;

    final prefix = before.substring(0, at);
    final replacement = '@${username.trim()} ';
    final newText = '$prefix$replacement$after';
    _textController.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: (prefix + replacement).length),
    );
    setState(() {
      _mentionSuggestions = [];
      _activeMentionQuery = null;
    });
  }

  Future<void> _jumpToMessage(String messageId) async {
    final chat = context.read<ChatProvider>();
    bool found = chat.getMessages(widget.conversationId).any((m) => m.id == messageId);

    // Cap the backward search at 5 pages (150 messages) to avoid excessive API calls.
    // If the original message is older than that, show a graceful fallback.
    const maxExtraPages = 5;
    int pagesLoaded = 0;
    while (!found && chat.hasMoreMessages(widget.conversationId) && pagesLoaded < maxExtraPages) {
      final ok = await chat.loadMessages(widget.conversationId, loadMore: true);
      if (!ok) break;
      found = chat.getMessages(widget.conversationId).any((m) => m.id == messageId);
      pagesLoaded++;
    }

    if (!found || !mounted) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Original message is too far back in history')),
        );
      }
      return;
    }

    setState(() {
      _highlightedMessageId = messageId;
    });
    _highlightTimer?.cancel();
    _highlightTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) {
        setState(() => _highlightedMessageId = null);
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final key = _messageKeys[messageId];
      final ctx = key?.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          alignment: 0.5,
        );
      }
    });
  }

  void _cancelMedia(int index) {
    setState(() {
      _selectedMedia.removeAt(index);
    });
  }

  Future<void> _pickMedia() async {
    try {
      final mediaService = Provider.of<MediaService>(context, listen: false);
      final file = await mediaService.pickFile();
      if (file != null) {
        setState(() {
          _selectedMedia.add(file);
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to pick media: $e')),
        );
      }
    }
  }

  Future<void> _send() async {
    if (_dmClosed) return;
    if (_editingMessage != null) {
      await _submitEdit();
      return;
    }
    final text = _textController.text.trim();
    if (text.isEmpty && _selectedMedia.isEmpty) return;

    setState(() {
      _uploadingMedia = true;
    });

    try {
      final chat = context.read<ChatProvider>();
      final mediaService = Provider.of<MediaService>(context, listen: false);
      List<String>? attachmentMediaIds;

      // Upload media if any selected
      if (_selectedMedia.isNotEmpty) {
        attachmentMediaIds = [];
        for (final file in _selectedMedia) {
          try {
            final media = await mediaService.uploadMediaToCloudinary(
              file: file,
              usage: 'chat',
            );
            if (media != null) {
              attachmentMediaIds.add(media.id);
            }
          } catch (e) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Failed to upload media: $e')),
              );
            }
          }
        }
      }

      // If uploads failed and there's no text, do not attempt to send an empty message.
      final hasAttachments = attachmentMediaIds != null && attachmentMediaIds.isNotEmpty;
      if (!hasAttachments && text.isEmpty) {
        setState(() {
          _uploadingMedia = false;
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not upload media. Message not sent.')),
          );
        }
        return;
      }

      // Send message with reply and attachments (optimistic send)
      await chat.sendMessage(
        widget.conversationId,
        text,
        replyToMessageId: _replyingTo?.id,
        attachmentMediaIds: attachmentMediaIds?.isNotEmpty == true
            ? attachmentMediaIds
            : null,
      );

      // Clear input
      _textController.clear();
      setState(() {
        _replyingTo = null;
        _editingMessage = null;
        _selectedMedia.clear();
        _uploadingMedia = false;
        _mentionSuggestions = [];
        _activeMentionQuery = null;
      });
    } catch (e) {
      setState(() {
        _uploadingMedia = false;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to send message: $e')),
        );
      }
    }
  }

  bool _shouldShowDateDivider(List<ChatMessageModel> messages, int index) {
    if (index == messages.length - 1) {
      return true;
    }
    final currentMsgDate = DateTime.parse(messages[index].createdAt).toLocal();
    final olderMsgDate = DateTime.parse(messages[index + 1].createdAt).toLocal();
    return currentMsgDate.year != olderMsgDate.year ||
        currentMsgDate.month != olderMsgDate.month ||
        currentMsgDate.day != olderMsgDate.day;
  }

  String _getDividerText(DateTime date) {
    return LocaleDates.dayHeading(date);
  }

  Widget _buildDateDivider(DateTime date) {
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 16),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          _getDividerText(date),
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
      ),
    );
  }

  void _leave() {
    leaveChatRoute(context, fallback: '/chat');
  }

  @override
  Widget build(BuildContext context) {
    final currentUserId = context.watch<AuthProvider>().currentUser?.id ?? '';
    final chat = context.watch<ChatProvider>();
    final conversation = _currentConversation(chat);

    PreferredSizeWidget buildAppBar() {
      if (conversation == null) {
        return AppBar(
          title: const Text('Chat'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: _leave,
          ),
        );
      }

      final other = conversation.participants
          .where((p) => p.userId != currentUserId)
          .toList();
      final isGroup = conversation.type == 'GROUP';
      final isTrip = conversation.type == 'TRIP';
      final title = conversation.name?.trim().isNotEmpty == true
          ? conversation.name!.trim()
          : (conversation.type == 'DM' && other.isNotEmpty
              ? (other.first.name ?? other.first.username ?? 'User')
              : isTrip
                  ? 'Trip chat'
                  : 'Group');
      final otherDisplayName = other.isNotEmpty
          ? (other.first.name ?? other.first.username ?? '')
          : '';
      final avatarLabel = isGroup || isTrip
          ? (title.isNotEmpty ? title : 'Trip')
          : otherDisplayName;
      final avatarInitial = AvatarUtils.initialsFromName(avatarLabel);
      final avatarColor = AvatarUtils.colorForKey(
        isGroup || isTrip ? conversation.id : (other.isNotEmpty ? other.first.userId : ''),
      );

      // Presence subtitle for DM conversations.
      String? presenceSubtitle;
      if (conversation.type == 'DM' && other.isNotEmpty) {
        final presence = context.read<ChatProvider>().getPresence(other.first.userId);
        if (presence == 'online') {
          presenceSubtitle = 'Online';
        } else if (presence != null) {
          final lastSeen = DateTime.tryParse(presence);
          if (lastSeen != null) {
            final diff = DateTime.now().difference(lastSeen);
            if (diff.inMinutes < 1) {
              presenceSubtitle = 'Last seen just now';
            } else if (diff.inMinutes < 60) {
              presenceSubtitle = 'Last seen ${diff.inMinutes}m ago';
            } else if (diff.inHours < 24) {
              presenceSubtitle = 'Last seen ${diff.inHours}h ago';
            } else {
              presenceSubtitle = 'Last seen ${diff.inDays}d ago';
            }
          }
        }
      }

      return AppBar(
        leadingWidth: 48,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: _leave,
        ),
        title: InkWell(
          onTap: () {
            if (isGroup || isTrip) {
              context.push(
                '/chat/${conversation.id}/settings',
                extra: GoRouterState.of(context).extra,
              );
            } else if (other.isNotEmpty) {
              if (_dmIncoming == 'BLOCK') {
                context.push('/chat/${conversation.id}/settings');
              } else {
                context.push('/profile/${other.first.userId}');
              }
            }
          },
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: avatarColor,
                  backgroundImage: (isGroup || isTrip)
                      ? (conversation.avatarUrl != null && conversation.avatarUrl!.isNotEmpty
                          ? CachedNetworkImageProvider(conversation.avatarUrl!)
                          : null)
                      : (other.isNotEmpty && other.first.avatarUrl != null
                          ? CachedNetworkImageProvider(other.first.avatarUrl!)
                          : null),
                  child: (isGroup || isTrip)
                      ? (conversation.avatarUrl == null || conversation.avatarUrl!.isEmpty
                          ? Text(
                              avatarInitial,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                              ),
                            )
                          : null)
                      : (other.isEmpty || other.first.avatarUrl == null
                          ? Text(
                              avatarInitial,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                              ),
                            )
                          : null),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        presenceSubtitle ??
                            (isGroup
                                ? countLabel(conversation.participants.length, 'member')
                                : isTrip
                                    ? 'Trip conversation'
                                    : '1:1 Chat'),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              fontSize: 11,
                              color: presenceSubtitle == 'Online'
                                  ? Theme.of(context).colorScheme.primary
                                  : Theme.of(context).colorScheme.onSurfaceVariant.withOpacity(0.8),
                            ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.info_outline),
            onPressed: () async {
              await context.push(
                '/chat/${conversation.id}/settings',
                extra: GoRouterState.of(context).extra,
              );
              if (mounted) await _loadDmSafety();
            },
            tooltip: 'Chat details',
          ),
        ],
      );
    }

    return PopScope(
      canPop: GoRouter.of(context).canPop(),
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _leave();
      },
      child: Scaffold(
      appBar: buildAppBar(),
      body: AppLayout.reading(
        context: context,
        child: Column(
        children: [
          Expanded(
            child: Consumer<ChatProvider>(
              builder: (context, chat, _) {
                final messages = chat.getMessages(widget.conversationId);
                final typingUsers = chat
                    .getTypingUsers(widget.conversationId)
                    .where((id) => id != currentUserId)
                    .toList();
                if (messages.isEmpty && chat.isLoadingMessages(widget.conversationId)) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (messages.isEmpty) {
                  return Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text('No messages yet. Say hello!'),
                      if (typingUsers.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        const _TypingIndicator(),
                      ],
                    ],
                  );
                }
                return Column(
                  children: [
                    Expanded(
                      child: ListView.builder(
                        controller: _scrollController,
                        reverse: true,
                        itemCount: messages.length +
                            (chat.hasMoreMessages(widget.conversationId) ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index == messages.length) {
                            return const Padding(
                              padding: EdgeInsets.all(16),
                              child: Center(
                                  child: SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )),
                            );
                          }
                          final msg = messages[index];
                          final showDateDivider = _shouldShowDateDivider(messages, index);
                          final bubbleWidget = Dismissible(
                            key: ValueKey('chat_msg_${msg.id}'),
                            direction: DismissDirection.endToStart, // swipe left
                            confirmDismiss: (_) async {
                              _startReply(msg);
                              return false; // don't actually dismiss
                            },
                            background: const SizedBox.shrink(),
                            secondaryBackground: Align(
                              alignment: Alignment.centerRight,
                              child: Padding(
                                padding: const EdgeInsets.only(right: 24),
                                child: Icon(
                                  Icons.reply,
                                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                            child: _MessageBubble(
                              bubbleKey: _messageKey(msg.id),
                              message: msg,
                              isMe: msg.senderId == currentUserId,
                              isHighlighted: _highlightedMessageId == msg.id,
                              onReplyTap: msg.replyTo != null
                                  ? () => _jumpToMessage(msg.replyTo!.id)
                                  : null,
                              onLongPressAction: msg.senderId == currentUserId &&
                                      DateTime.now().difference(DateTime.parse(msg.createdAt).toLocal()).inMinutes < 15
                                  ? () => _handleMessageActions(msg)
                                  : null,
                              participants: conversation?.participants ?? const [],
                              conversationId: widget.conversationId,
                            ),
                          );

                          if (showDateDivider) {
                            final parsedDate = DateTime.parse(msg.createdAt).toLocal();
                            return Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _buildDateDivider(parsedDate),
                                bubbleWidget,
                              ],
                            );
                          }
                          return bubbleWidget;
                        },
                      ),
                    ),
                    if (typingUsers.isNotEmpty) const _TypingIndicator(),
                  ],
                );
              },
            ),
          ),
          // Reply preview bar
          if (_replyingTo != null && _editingMessage == null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                border: Border(
                  top: BorderSide(
                    color: Theme.of(context).dividerColor,
                    width: 1,
                  ),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 4,
                    height: 40,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _replyingTo!.sender.name ?? _replyingTo!.sender.username ?? 'Unknown',
                          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _replyingTo!.content.isNotEmpty
                              ? _replyingTo!.content
                              : _replyingTo!.attachments.isNotEmpty
                                  ? '[${_replyingTo!.attachments.first.type}]'
                                  : 'Media',
                          style: Theme.of(context).textTheme.bodySmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: _cancelReply,
                    tooltip: 'Cancel reply',
                  ),
                ],
              ),
            ),
          if (_editingMessage != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                border: Border(
                  top: BorderSide(
                    color: Theme.of(context).dividerColor,
                    width: 1,
                  ),
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.edit_outlined, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Editing message',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: _cancelEditing,
                    tooltip: 'Cancel edit',
                  ),
                ],
              ),
            ),
          // Media preview
          if (_selectedMedia.isNotEmpty)
            Container(
              height: 100,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                border: Border(
                  top: BorderSide(
                    color: Theme.of(context).dividerColor,
                    width: 1,
                  ),
                ),
              ),
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: _selectedMedia.length,
                itemBuilder: (context, index) {
                  final file = _selectedMedia[index];
                  return Container(
                    width: 90,
                    margin: const EdgeInsets.only(right: 8),
                    child: Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LocalFileImage(
                            path: file.path,
                            fit: BoxFit.cover,
                            width: 90,
                            height: 90,
                          ),
                        ),
                        Positioned(
                          top: 4,
                          right: 4,
                          child: CircleAvatar(
                            radius: 12,
                            backgroundColor: Colors.black54,
                            child: IconButton(
                              padding: EdgeInsets.zero,
                              iconSize: 16,
                              icon: const Icon(Icons.close, color: Colors.white),
                              onPressed: () => _cancelMedia(index),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          if (context.watch<ChatProvider>().conversations.isNotEmpty &&
              _mentionSuggestions.isNotEmpty &&
              _editingMessage == null)
            Container(
              constraints: const BoxConstraints(maxHeight: 180),
              margin: const EdgeInsets.fromLTRB(8, 0, 8, 6),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: Theme.of(context).dividerColor,
                ),
              ),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: _mentionSuggestions.length,
                itemBuilder: (context, index) {
                  final user = _mentionSuggestions[index];
                  final label = user.name ?? user.username ?? 'Unknown';
                  final username = user.username;
                  final primary = (username != null && username.isNotEmpty)
                      ? username
                      : label;
                  final showSecondary = label.isNotEmpty && label != primary;
                  final initials = AvatarUtils.initialsFromName(
                    user.name ?? user.username ?? '',
                  );
                  final color = AvatarUtils.colorForKey(user.userId);
                  return InkWell(
                    onTap: () => _insertMention(user),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 14,
                            backgroundColor: color,
                            backgroundImage: user.avatarUrl != null
                                ? CachedNetworkImageProvider(user.avatarUrl!)
                                : null,
                            child: user.avatarUrl == null
                                ? Text(
                                    initials,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  )
                                : null,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              primary,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (showSecondary) ...[
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.end,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          if (_dmClosed)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                "You can't message this person.",
                textAlign: TextAlign.center,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            )
          else
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.attach_file),
                  onPressed: (_uploadingMedia || _editingMessage != null) ? null : _pickMedia,
                  tooltip: 'Attach media',
                ),
                Expanded(
                  child: TextField(
                    controller: _textController,
                    enabled: !_uploadingMedia,
                    maxLength: 512,
                    maxLengthEnforcement: MaxLengthEnforcement.enforced,
                    decoration: const InputDecoration(
                      hintText: 'Message',
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      counterText: '',
                    ),
                    maxLines: 3,
                    minLines: 1,
                    onChanged: (value) {
                      final provider = context.read<ChatProvider>();
                      provider.sendTyping(widget.conversationId);
                      _updateMentionSuggestions(
                        text: value,
                        chat: provider,
                        currentUserId: currentUserId,
                      );
                    },
                    onSubmitted: (_) => _send(),
                  ),
                ),
                const SizedBox(width: 8),
                if (_uploadingMedia)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                else
                  IconButton.filled(
                    onPressed: _send,
                    icon: Icon(_editingMessage != null ? Icons.check : Icons.send),
                  ),
              ],
            ),
          ),
        ],
        ),
      ),
      ),
    );
  }
}

class _TypingIndicator extends StatelessWidget {
  const _TypingIndicator();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 16, right: 16, bottom: 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          'Typing...',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontStyle: FontStyle.italic,
              ),
        ),
      ),
    );
  }
}

class _MessageActionRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _MessageActionRow({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(icon),
            const SizedBox(width: 12),
            Text(label, style: Theme.of(context).textTheme.bodyLarge),
          ],
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  final Key? bubbleKey;
  final ChatMessageModel message;
  final bool isMe;
  final bool isHighlighted;
  final VoidCallback? onReplyTap;
  final VoidCallback? onLongPressAction;
  final List<ChatParticipant> participants;
  final String conversationId;

  const _MessageBubble({
    this.bubbleKey,
    required this.message,
    required this.isMe,
    this.isHighlighted = false,
    this.onReplyTap,
    this.onLongPressAction,
    this.participants = const [],
    required this.conversationId,
  });

  @override
  Widget build(BuildContext context) {
    final time = _formatTime(message.createdAt);
    final isDeleted = message.deletedAt != null;
    final avatarInitial = AvatarUtils.initialsFromName(
      message.sender.name ?? message.sender.username ?? '',
    );
    final avatarColor = AvatarUtils.colorForKey(message.sender.id);
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(16);
    final canAct = onLongPressAction != null && !isDeleted;
    final bubble = ConstrainedBox(
      key: bubbleKey,
      constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.68),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Material(
          color: isMe ? scheme.primary : scheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: BorderSide(
              color: isHighlighted
                  ? AppTheme.accent
                  : (isMe ? Colors.transparent : scheme.outlineVariant),
              width: isHighlighted ? 2 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => FocusScope.of(context).unfocus(),
            onLongPress: canAct ? onLongPressAction : null,
            borderRadius: radius,
            splashFactory: InkRipple.splashFactory,
            splashColor: isMe
                ? scheme.onPrimary.withValues(alpha: 0.22)
                : scheme.onSurface.withValues(alpha: 0.10),
            highlightColor: isMe
                ? scheme.onPrimary.withValues(alpha: 0.12)
                : scheme.onSurface.withValues(alpha: 0.06),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
              // Reply preview
              if (message.replyTo != null && !isDeleted)
                InkWell(
                  onTap: onReplyTap,
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    margin: const EdgeInsets.only(bottom: 8),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surface.withOpacity(0.5),
                      borderRadius: BorderRadius.circular(8),
                      border: Border(
                        left: BorderSide(
                          color: Theme.of(context).colorScheme.primary,
                          width: 3,
                        ),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Replying to ${message.replyTo!.senderId == message.senderId ? "yourself" : "message"}',
                          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                                fontSize: 11,
                                color: isMe
                                    ? Theme.of(context).colorScheme.onPrimary.withOpacity(0.9)
                                    : Theme.of(context).colorScheme.onSurfaceVariant.withOpacity(0.9),
                              ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          message.replyTo!.content,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                fontSize: 12,
                                color: isMe
                                    ? Theme.of(context).colorScheme.onPrimary.withOpacity(0.8)
                                    : Theme.of(context).colorScheme.onSurfaceVariant.withOpacity(0.8),
                              ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                            ),
                      ],
                    ),
                  ),
                ),
              if (isDeleted)
                Text(
                  'This message was deleted',
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        fontStyle: FontStyle.italic,
                        color: isMe
                            ? Theme.of(context).colorScheme.onPrimary.withOpacity(0.6)
                            : Theme.of(context).colorScheme.onSurfaceVariant.withOpacity(0.6),
                      ),
                )
              else if (message.content.isNotEmpty)
                Text.rich(
                  TextSpan(
                    children: _buildMessageSpans(
                      context,
                      message.content,
                      participants,
                      isMe,
                    ),
                  ),
                ),
              if (message.attachments.isNotEmpty && !isDeleted)
                ...message.attachments.map((a) {
                  if (a.type == 'IMAGE' || a.type == 'GIF') {
                    return GestureDetector(
                      onTap: () => openConversationMedia(
                        context,
                        conversationId,
                        ChatMediaItem(
                          id: a.id,
                          url: a.url,
                          type: a.type,
                          messageId: message.id,
                          createdAt: DateTime.tryParse(message.createdAt) ??
                              DateTime.now(),
                        ),
                      ),
                      child: Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: CachedNetworkImage(
                          imageUrl: buildOptimizedImageUrl(a.url, width: 800),
                          fit: BoxFit.cover,
                          maxWidthDiskCache: 400,
                          maxHeightDiskCache: 400,
                        ),
                      ),
                    ),
                    );
                  }
                  if (a.type == 'VIDEO') {
                    return GestureDetector(
                      onTap: () => openConversationMedia(
                        context,
                        conversationId,
                        ChatMediaItem(
                          id: a.id,
                          url: a.url,
                          type: a.type,
                          messageId: message.id,
                          createdAt: DateTime.tryParse(message.createdAt) ??
                              DateTime.now(),
                        ),
                      ),
                      child: Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Container(
                        height: 200,
                        decoration: BoxDecoration(
                          color: Colors.black12,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            CachedNetworkImage(
                              imageUrl: buildVideoThumbnailUrl(a.url, maxWidth: 800),
                              fit: BoxFit.cover,
                              width: double.infinity,
                              height: 200,
                            ),
                            const Icon(Icons.play_circle_outline, size: 48, color: Colors.white),
                          ],
                        ),
                      ),
                    ),
                    );
                  }
                  return Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      '[${a.type}]',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: isMe
                                ? Theme.of(context).colorScheme.onPrimary.withOpacity(0.8)
                                : Theme.of(context).colorScheme.onSurfaceVariant.withOpacity(0.8),
                          ),
                    ),
                  );
                }),
              const SizedBox(height: 4),
              // Status row: timestamp + pending/failed icon + Seen label
              Align(
                alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isMe && message.isFailed)
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Icon(
                          Icons.error_outline,
                          size: 12,
                          color: Theme.of(context).colorScheme.error,
                        ),
                      )
                    else if (isMe && message.isPending)
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: SizedBox(
                          width: 10,
                          height: 10,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.5,
                            color: Theme.of(context)
                                .colorScheme
                                .onPrimary
                                .withOpacity(0.7),
                          ),
                        ),
                      ),
                    Text(
                      time,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            fontSize: 10,
                            color: isMe
                                ? Theme.of(context).colorScheme.onPrimary.withOpacity(0.7)
                                : Theme.of(context).colorScheme.onSurfaceVariant.withOpacity(0.7),
                          ),
                    ),
                    if (isMe && !message.isPending && !message.isFailed)
                      _SeenIndicator(message: message, participants: participants),
                  ],
                ),
              ),
          ],
        ),
            ),
          ),
        ),
      ),
    );

    final avatar = CircleAvatar(
      radius: 16,
      backgroundColor: avatarColor,
      backgroundImage: message.sender.avatarUrl != null
          ? CachedNetworkImageProvider(message.sender.avatarUrl!)
          : null,
      child: message.sender.avatarUrl == null
          ? Text(
              avatarInitial,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            )
          : null,
    );

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          mainAxisAlignment: isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: isMe
              ? [
                  Flexible(child: bubble),
                  if (!message.isPending && !message.isFailed) avatar,
                ]
              : [
                  avatar,
                  Flexible(child: bubble),
                ],
        ),
      ),
    );
  }

  String _formatTime(String iso) {
    try {
      final d = DateTime.parse(iso);
      return LocaleDates.timeOfDay(d.toLocal());
    } catch (_) {
      return '';
    }
  }

  List<InlineSpan> _buildMessageSpans(
    BuildContext context,
    String content,
    List<ChatParticipant> participants,
    bool isMe,
  ) {
    final RegExp mentionRegExp = RegExp(r'@([a-zA-Z0-9_]+)');
    final List<InlineSpan> spans = [];
    final textStyle = Theme.of(context).textTheme.bodyLarge?.copyWith(
          color: isMe
              ? Theme.of(context).colorScheme.onPrimary
              : Theme.of(context).colorScheme.onSurfaceVariant,
        );
    final mentionColor = isMe
        ? Theme.of(context).colorScheme.onPrimary
        : Theme.of(context).colorScheme.primary;
    final mentionStyle = textStyle?.copyWith(
          fontWeight: FontWeight.bold,
          color: mentionColor,
          decoration: TextDecoration.underline,
        ) ??
        TextStyle(
          fontWeight: FontWeight.bold,
          color: mentionColor,
          decoration: TextDecoration.underline,
        );

    final matches = mentionRegExp.allMatches(content);
    if (matches.isEmpty) {
      spans.add(TextSpan(text: content, style: textStyle));
      return spans;
    }

    int lastMatchEnd = 0;
    for (final match in matches) {
      final beforeText = content.substring(lastMatchEnd, match.start);
      if (beforeText.isNotEmpty) {
        spans.add(TextSpan(text: beforeText, style: textStyle));
      }

      final fullMention = match.group(0)!;
      final username = match.group(1)!;

      final participant = participants.firstWhere(
        (p) => p.username?.trim().toLowerCase() == username.trim().toLowerCase(),
        orElse: () => const ChatParticipant(id: '', userId: '', role: 'MEMBER', username: ''),
      );

      if (participant.userId.isNotEmpty) {
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: GestureDetector(
              onTap: () => context.push('/profile/${participant.userId}'),
              child: Text(
                fullMention,
                style: mentionStyle,
              ),
            ),
          ),
        );
      } else {
        spans.add(TextSpan(text: fullMention, style: textStyle));
      }

      lastMatchEnd = match.end;
    }

    if (lastMatchEnd < content.length) {
      spans.add(TextSpan(text: content.substring(lastMatchEnd), style: textStyle));
    }

    return spans;
  }
}

// Seen Indicator
/// Shows "Seen" (DM) or "Seen by N" (group) next to my outgoing messages
/// once at least one other participant has read past this message.
class _SeenIndicator extends StatelessWidget {
  final ChatMessageModel message;
  final List<ChatParticipant> participants;

  const _SeenIndicator({required this.message, required this.participants});

  @override
  Widget build(BuildContext context) {
    final sentAt = DateTime.tryParse(message.createdAt);
    if (sentAt == null) return const SizedBox.shrink();

    // Count participants (excluding the sender) who have read at or after sentAt.
    final seenBy = participants.where((p) {
      if (p.userId == message.senderId) return false;
      if (p.lastReadAt == null) return false;
      final readAt = DateTime.tryParse(p.lastReadAt!);
      return readAt != null && !readAt.isBefore(sentAt);
    }).length;

    if (seenBy == 0) return const SizedBox.shrink();

    final label = participants.length <= 2 ? 'Seen' : 'Seen by $seenBy';
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        label,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              fontSize: 10,
              color: Theme.of(context).colorScheme.onPrimary.withOpacity(0.85),
            ),
      ),
    );
  }
}
