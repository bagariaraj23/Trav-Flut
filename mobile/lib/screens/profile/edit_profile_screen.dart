import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:tripthread/providers/auth_provider.dart';
import 'package:tripthread/providers/user_provider.dart';
import 'package:tripthread/services/media_service.dart';
import 'package:tripthread/utils/validators.dart';
import 'package:tripthread/utils/app_feedback.dart';
import 'package:tripthread/utils/app_layout.dart';
import 'package:tripthread/utils/route_navigation.dart';
import 'package:tripthread/widgets/chat/chat_avatar.dart';
import 'package:tripthread/widgets/custom_text_field.dart';
import 'package:tripthread/widgets/loading_button.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  static const int _bioMaxLength = 200;

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _usernameController;
  late final TextEditingController _bioController;
  bool? _isPrivate;
  bool _isUploadingPhoto = false;
  void _onBioChanged() => setState(() {});

  @override
  void initState() {
    super.initState();
    final user = context.read<AuthProvider>().currentUser;
    _nameController = TextEditingController(text: user?.name ?? '');
    _usernameController = TextEditingController(text: user?.username ?? '');
    _bioController = TextEditingController(text: user?.bio ?? '');
    _bioController.addListener(_onBioChanged);
    _isPrivate = user?.isPrivate ?? false;
  }

  @override
  void dispose() {
    _bioController.removeListener(_onBioChanged);
    _nameController.dispose();
    _usernameController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  Future<void> _handlePhotoUpdate() async {
    final authProvider = context.read<AuthProvider>();
    final mediaService = context.read<MediaService>();
    final userProvider = context.read<UserProvider>();
    final currentUser = authProvider.currentUser;

    if (currentUser == null) return;

    setState(() {
      _isUploadingPhoto = true;
    });

    try {
      final file = await mediaService.pickImage();
      if (file == null) {
        setState(() {
          _isUploadingPhoto = false;
        });
        return;
      }

      final uploadedMedia = await mediaService.uploadMediaToCloudinary(
        file: file,
        usage: 'general',
      );

      if (uploadedMedia == null) {
        throw Exception('Failed to upload avatar');
      }

      final success = await userProvider.updateProfile(
        userId: currentUser.id,
        avatarUrl: uploadedMedia.url,
      );

      if (!success && mounted) {
        AppFeedback.showError(context, 'Failed to update profile photo.');
      } else if (success && mounted) {
        final updatedUser = userProvider.getUser(currentUser.id);
        if (updatedUser != null) {
          authProvider.updateUser(updatedUser);
        }

        AppFeedback.showSuccess(context, 'Profile photo updated successfully');
      }
    } catch (e) {
      if (!mounted) return;
      AppFeedback.showError(context, 'Error updating profile photo: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isUploadingPhoto = false;
        });
      }
    }
  }

  Future<void> _handleSave() async {
    if (_formKey.currentState?.validate() != true) return;

    final authProvider = context.read<AuthProvider>();
    final userProvider = context.read<UserProvider>();
    final currentUser = authProvider.currentUser;

    if (currentUser == null) return;

    final nameTrimmed = _nameController.text.trim();
    final usernameTrimmed = Validators.normalizeUsernameToAscii(_usernameController.text.trim());
    final bioTrimmed = _bioController.text.trim();
    // Name and username required by validators. Send username so backend can enforce when editing details. Bio: '' when empty so backend clears it.
    final success = await userProvider.updateProfile(
      userId: currentUser.id,
      name: nameTrimmed,
      username: usernameTrimmed,
      bio: bioTrimmed.isEmpty ? '' : bioTrimmed,
      isPrivate: _isPrivate,
    );

    if (success && mounted) {
      final updatedUser = userProvider.getUser(currentUser.id);
      if (updatedUser != null) {
        authProvider.updateUser(updatedUser);
      }

      AppFeedback.showSuccess(context, 'Profile updated successfully');

      // Use the same explicit navigation pattern
      final extra = GoRouterState.of(context).extra;
      final from = (extra is Map && extra['from'] != null)
          ? extra['from'] as String
          : '/home';

      if (mounted) {
        leaveRoute(
          context,
          fallback: from.startsWith('/') ? from : '/home',
          fallbackExtra: from == '/home' || !from.startsWith('/')
              ? kExplicitHomeExtra
              : null,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: GoRouter.of(context).canPop(),
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) leaveRoute(context);
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Edit Profile'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => leaveRoute(context),
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Consumer<UserProvider>(
                builder: (context, userProvider, child) {
                  return LoadingButton(
                    onPressed: _handleSave,
                    isLoading: userProvider.isLoading,
                    style: TextButton.styleFrom(
                      minimumSize: Size.zero,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('Save'),
                  );
                },
              ),
            ),
          ],
        ),
        body: AppLayout.reading(
          context: context,
          child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                // Profile Picture Section
                Center(
                  child: Stack(
                    children: [
                      Consumer<AuthProvider>(
                        builder: (context, authProvider, child) {
                          final user = authProvider.currentUser;
                          return ChatAvatar(
                            radius: 50,
                            avatarUrl: user?.avatarUrl,
                            username: user?.username,
                            name: user?.name,
                          );
                        },
                      ),
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: Container(
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.secondary,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.2),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: IconButton(
                            icon: _isUploadingPhoto
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        Colors.white,
                                      ),
                                    ),
                                  )
                                : const Icon(
                                    Icons.camera_alt,
                                    color: Colors.white,
                                    size: 20,
                                  ),
                            onPressed: _isUploadingPhoto
                                ? null
                                : _handlePhotoUpdate,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 32),

                // Name Field
                CustomTextField(
                  controller: _nameController,
                  label: 'Full Name',
                  prefixIcon: Icons.person_outlined,
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Name is required';
                    }
                    if (value.trim().length < 2) {
                      return 'Name must be at least 2 characters';
                    }
                    return null;
                  },
                  textCapitalization: TextCapitalization.words,
                ),

                const SizedBox(height: 16),

                // Username Field (required when editing profile details; validate after normalizing)
                CustomTextField(
                  controller: _usernameController,
                  label: 'Username',
                  prefixIcon: Icons.alternate_email,
                  collapseSelectionOnTap: true,
                  validator: (value) {
                    final normalized =
                        Validators.normalizeUsernameToAscii(value?.trim() ?? '');
                    if (normalized.isEmpty) return 'Username is required';
                    if (normalized.length < 3) {
                      return 'Username must be at least 3 characters';
                    }
                    if (normalized.length > 30) {
                      return 'Username must be less than 30 characters';
                    }
                    if (!RegExp(r'^[a-zA-Z0-9_]+$').hasMatch(normalized)) {
                      return 'Username can only contain letters, numbers, and underscores';
                    }
                    return null;
                  },
                  maxLength: 30,
                ),

                const SizedBox(height: 16),

                // Bio Field (200 char limit)
                CustomTextField(
                  controller: _bioController,
                  label: 'Bio',
                  prefixIcon: Icons.info_outlined,
                  maxLines: 3,
                  maxLength: _bioMaxLength,
                  validator: (value) {
                    if (value != null && value.length > _bioMaxLength) {
                      return 'Bio must be $_bioMaxLength characters or less';
                    }
                    return null;
                  },
                ),
                if (_bioController.text.length >= _bioMaxLength &&
                    _bioController.text.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    'You have reached the maximum limit ($_bioMaxLength characters).',
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],

                const SizedBox(height: 24),

                // Error Message
                Consumer<UserProvider>(
                  builder: (context, userProvider, child) {
                    if (userProvider.error != null) {
                      return Container(
                        margin: const EdgeInsets.only(bottom: 16),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Theme.of(
                            context,
                          ).colorScheme.error.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: Theme.of(
                              context,
                            ).colorScheme.error.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Text(
                          userProvider.error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                            fontSize: 14,
                          ),
                        ),
                      );
                    }
                    return const SizedBox.shrink();
                  },
                ),

                // Privacy Toggle
                Card(
                  child: ListTile(
                    leading: Icon(
                      _isPrivate == true
                          ? Icons.lock_outlined
                          : Icons.public_outlined,
                    ),
                    title: const Text('Private Account'),
                    subtitle: Text(
                      _isPrivate == true
                          ? 'Only followers can see your trips'
                          : 'Anyone can see your trips',
                    ),
                    trailing: Switch(
                      value: _isPrivate ?? false,
                      onChanged: (value) {
                        setState(() {
                          _isPrivate = value;
                        });
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              value
                                  ? 'Profile set to private'
                                  : 'Profile set to public',
                            ),
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        ),
      ),
    );
  }
}
