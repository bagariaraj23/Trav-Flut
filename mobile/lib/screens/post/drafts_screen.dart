import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:tripthread/services/api_service.dart';
import 'package:tripthread/utils/user_facing_error.dart';

class DraftsScreen extends StatefulWidget {
  const DraftsScreen({super.key});

  @override
  State<DraftsScreen> createState() => _DraftsScreenState();
}

class _DraftsScreenState extends State<DraftsScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _drafts = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final response = await context.read<ApiService>().listDirectPostDrafts();
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (response.success && response.data != null) {
        _drafts = response.data!;
      } else {
        _error = userFacingError(
          response.error,
          fallback: 'Could not load drafts. Please try again.',
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Drafts')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: _load,
                          child: const Text('Try again'),
                        ),
                      ],
                    ),
                  ),
                )
              : _drafts.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'No saved drafts. Save a post as a draft to finish it later.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: _drafts.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final draft = _drafts[index];
                          final caption =
                              (draft['caption'] as String?)?.trim() ??
                                  (draft['summaryText'] as String?)?.trim() ??
                                  'Untitled draft';
                          final media = draft['curatedMedia'];
                          final photoCount = media is List ? media.length : 0;
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              caption,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              photoCount == 1
                                  ? '1 photo'
                                  : '$photoCount photos',
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () async {
                              final id = draft['id'] as String?;
                              if (id == null) return;
                              await context.push('/compose/$id');
                              if (mounted) _load();
                            },
                          );
                        },
                      ),
                    ),
    );
  }
}
