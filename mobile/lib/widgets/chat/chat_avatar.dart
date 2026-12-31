import 'package:flutter/material.dart';
import 'package:tripthread/utils/app_theme.dart';
import 'package:tripthread/utils/user_display_labels.dart';
import 'package:tripthread/widgets/media/app_network_image.dart';

class ChatAvatar extends StatelessWidget {
  final String? avatarUrl;
  final String? username;
  final String? name;
  final String? email;
  final double radius;
  final VoidCallback? onTap;

  const ChatAvatar({
    super.key,
    this.avatarUrl,
    this.username,
    this.name,
    this.email,
    this.radius = 20,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final initial = userAvatarInitial(username: username, name: name);
    final hasImage = avatarUrl != null && avatarUrl!.trim().isNotEmpty;

    Widget avatar = CircleAvatar(
      radius: radius,
      backgroundColor: _getAvatarColor(initial),
      backgroundImage: hasImage
          ? avatarImageProvider(context, avatarUrl, radius * 2)
          : null,
      child: !hasImage
          ? Text(
              initial,
              style: TextStyle(
                color: Colors.white,
                fontSize: radius * 0.8,
                fontWeight: FontWeight.bold,
              ),
            )
          : null,
    );

    if (onTap != null) {
      return GestureDetector(
        onTap: onTap,
        child: avatar,
      );
    }
    return avatar;
  }

  Color _getAvatarColor(String initial) {
    final colors = AppTheme.chatAvatarPalette;
    final index = initial.isEmpty ? 0 : initial.codeUnitAt(0) % colors.length;
    return colors[index];
  }
}
