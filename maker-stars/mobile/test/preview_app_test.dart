// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maker_stars/preview_app.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:maker_stars/widgets/maker_stars_hero.dart';

void main() {
  testWidgets('offline first launch offers five tabs and explains privacy',
      (tester) async {
    await tester.pumpWidget(const PreviewApp());
    expect(find.text('Maker Stars'), findsOneWidget);
    expect(find.byType(MakerStarsHero), findsOneWidget);
    expect(find.byType(SvgPicture), findsOneWidget);
    expect(find.text('Chaque voix mérite de briller'), findsOneWidget);
    expect(find.textContaining('Version découverte hors ligne'), findsOneWidget);
    for (final label in ['Accueil', 'Chanter', 'Studio', 'Communauté', 'Profil']) {
      expect(find.widgetWithText(NavigationDestination, label), findsOneWidget);
    }
    expect(find.widgetWithText(FilledButton, 'Chanter — répétition libre'),
        findsOneWidget);
    await tester.scrollUntilVisible(
      find.widgetWithText(OutlinedButton, 'Mes créations vocales'), 180);
    expect(find.widgetWithText(OutlinedButton, 'Mes créations vocales'),
        findsOneWidget);
  });

  testWidgets('karaoke discovery opens a practice song', (tester) async {
    await tester.pumpWidget(const PreviewApp());
    await tester.scrollUntilVisible(find.text('Catalogue et karaoké'), 180);
    await tester.tap(find.text('Catalogue et karaoké'));
    await tester.pump();
    expect(find.text('Une étoile'), findsOneWidget);
    expect(find.text('Une étoile au creux de ma voix'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Volume musique : 65 %'), 120);
    expect(find.text('Volume musique : 65 %'), findsOneWidget);
    expect(find.byType(Slider), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Autoriser le microphone'), 120);
    expect(find.text('Autoriser le microphone'), findsOneWidget);
    expect(find.text('Enregistrer avec l’accompagnement'), findsNothing);
  });

  testWidgets('solidarity has a distinct navigable screen', (tester) async {
    await tester.pumpWidget(const PreviewApp());
    await tester.scrollUntilVisible(find.text('Maker Stars Solidaire'), 180);
    await tester.drag(find.byType(ListView).first, const Offset(0, -120));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Maker Stars Solidaire'));
    await tester.pumpAndSettle();
    expect(find.text('Associations et accompagnement'), findsOneWidget);
    expect(find.text('Les cagnottes ne sont pas encore activées.'), findsOneWidget);
  });
}
