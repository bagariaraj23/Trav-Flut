import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripthread/screens/settings/legal_copy.dart';
import 'package:tripthread/screens/settings/legal_screen.dart';

void main() {
  test('legal copy covers the usual social-app topics', () {
    final privacy = privacyDocument.sections
        .expand((section) => [section.title, ...section.paragraphs])
        .join('\n');
    final terms = termsDocument.sections
        .expand((section) => [section.title, ...section.paragraphs])
        .join('\n');

    expect(privacy, contains('Cloudinary'));
    expect(privacy, contains('does not sell'));
    expect(privacy, contains('under 13'));
    expect(privacy, contains('delete your account'));
    expect(terms, contains('at least 13'));
    expect(terms, contains('laws of India'));
    expect(terms, contains('Trip money'));
    expect(terms, contains('Block'));
  });

  testWidgets('legal hub opens privacy and terms', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LegalHubScreen()));
    expect(find.text('Terms and policy'), findsOneWidget);
    expect(find.text('Privacy'), findsOneWidget);
    expect(find.text('Terms'), findsOneWidget);
  });

  testWidgets('privacy document shows the updated date and a section',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: LegalDocumentScreen(documentId: 'privacy')),
    );
    expect(find.text('Privacy'), findsOneWidget);
    expect(find.textContaining(legalUpdated), findsOneWidget);
    expect(find.text('Who this covers'), findsOneWidget);
  });
}
