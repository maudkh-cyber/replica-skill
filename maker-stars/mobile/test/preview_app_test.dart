// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maker_stars/preview_app.dart';

void main() {
  testWidgets('offline first launch offers five tabs and explains privacy',
      (tester) async {
    await tester.pumpWidget(const PreviewApp());
    expect(find.text('Maker Stars'), findsOneWidget);
    expect(find.text('Chaque voix mérite de briller'), findsOneWidget);
    for (final label in ['Accueil', 'Chanter', 'Studio', 'Communauté', 'Profil']) {
      expect(find.widgetWithText(NavigationDestination, label), findsOneWidget);
    }
    expect(find.widgetWithText(FilledButton, 'Chanter — répétition libre'),
        findsOneWidget);
    await tester.scrollUntilVisible(
      find.widgetWithText(OutlinedButton, 'Mes créations vocales'), 180);
    expect(find.widgetWithText(OutlinedButton, 'Mes créations vocales'),
        findsOneWidget);
    await tester.scrollUntilVisible(
      find.textContaining('Version découverte hors ligne'), 180);
    expect(find.textContaining('Version découverte hors ligne'), findsOneWidget);
  });

  testWidgets('karaoke discovery opens a practice song', (tester) async {
    await tester.pumpWidget(const PreviewApp());
    await tester.scrollUntilVisible(find.text('Catalogue et karaoké'), 180);
    await tester.tap(find.text('Catalogue et karaoké'));
    await tester.pumpAndSettle();
    expect(find.text('Une étoile'), findsOneWidget);
    expect(find.text('Une étoile au creux de ma voix'), findsOneWidget);
  });

  testWidgets('solidarity has a distinct navigable screen', (tester) async {
    await tester.pumpWidget(const PreviewApp());
    await tester.scrollUntilVisible(find.text('Maker Stars Solidaire'), 180);
    await tester.tap(find.text('Maker Stars Solidaire'));
    await tester.pumpAndSettle();
    expect(find.text('Associations et accompagnement'), findsOneWidget);
    expect(find.text('Les cagnottes ne sont pas encore activées.'), findsOneWidget);
  });
}
