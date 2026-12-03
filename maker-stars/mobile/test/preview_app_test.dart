// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maker_stars/preview_app.dart';

void main() {
  testWidgets('offline first launch explains privacy and offers studio',
      (tester) async {
    await tester.pumpWidget(const PreviewApp());
    expect(find.text('Maker Stars'), findsOneWidget);
    expect(find.textContaining('Version découverte hors ligne'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Chanter — répétition libre'),
        findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Mes créations vocales'),
        findsOneWidget);
  });

  testWidgets('karaoke discovery opens a practice song', (tester) async {
    await tester.pumpWidget(const PreviewApp());
    await tester.ensureVisible(find.text('Catalogue et karaoké'));
    await tester.tap(find.text('Catalogue et karaoké'));
    await tester.pump();
    expect(find.text('Une étoile'), findsOneWidget);
    expect(find.text('Une étoile au creux de ma voix'), findsOneWidget);
  });
}

