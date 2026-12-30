import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:tripthread/screens/settings/legal_copy.dart';
import 'package:tripthread/utils/app_layout.dart';
import 'package:tripthread/utils/route_navigation.dart';

class LegalHubScreen extends StatelessWidget {
  const LegalHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Terms and policy'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => leaveRoute(
            context,
            fallback: '/settings',
            fallbackExtra: null,
          ),
        ),
      ),
      body: AppLayout.reading(
        context: context,
        child: ListView(
          children: [
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.privacy_tip_outlined),
              title: const Text('Privacy'),
              subtitle: const Text('What TripThrd keeps, and who can see it'),
              onTap: () => context.push('/legal/privacy'),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.gavel_outlined),
              title: const Text('Terms'),
              subtitle: const Text('The rules for using TripThrd'),
              onTap: () => context.push('/legal/terms'),
            ),
          ],
        ),
      ),
    );
  }
}

class LegalDocumentScreen extends StatelessWidget {
  const LegalDocumentScreen({super.key, required this.documentId});

  final String documentId;

  @override
  Widget build(BuildContext context) {
    final document = legalDocumentById(documentId);
    final scheme = Theme.of(context).colorScheme;
    if (document == null) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Terms and policy'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => leaveRoute(
              context,
              fallback: '/legal',
              fallbackExtra: null,
            ),
          ),
        ),
        body: const Center(child: Text('That page is not available.')),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(document.title),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => leaveRoute(
            context,
            fallback: '/legal',
            fallbackExtra: null,
          ),
        ),
      ),
      body: AppLayout.reading(
        context: context,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            Text(
              '$legalUpdated. ${document.lede}',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 20),
            for (final section in document.sections) ...[
              Text(
                section.title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              for (final paragraph in section.paragraphs) ...[
                Text(
                  paragraph,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        height: 1.45,
                      ),
                ),
                const SizedBox(height: 10),
              ],
              const SizedBox(height: 12),
            ],
          ],
        ),
      ),
    );
  }
}
