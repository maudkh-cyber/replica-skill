// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:maker_stars/widgets/maker_stars_hero.dart';

void main() {
  testWidgets('brand asset is bundled and sing action is retained',
      (tester) async {
    final svg = await tester.runAsync(
      () => rootBundle.loadString(MakerStarsHero.asset),
    );
    expect(svg, isNotNull);
    expect(svg, contains('<svg'));
    expect(svg, contains('viewBox="0 0 1080 480"'));
    expect(svg, isNot(contains('<pattern')));
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ListView(children: [
          MakerStarsHero(onSing: () => taps++, actionLabel: 'Chanter'),
        ]),
      ),
    ));
    expect(find.byType(SvgPicture), findsOneWidget);
    await tester.ensureVisible(find.text('Chanter'));
    await tester.tap(find.text('Chanter'));
    expect(taps, 1);
    expect(tester.takeException(), isNull);
  });
}
