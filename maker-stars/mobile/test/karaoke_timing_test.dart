import 'package:flutter_test/flutter_test.dart';
import 'package:maker_stars/features/karaoke/karaoke_screen.dart';

void main() {
  test('original karaoke lyrics follow four-second boundaries', () {
    expect(karaokeLyricIndex(const Duration(milliseconds: -500)), 0);
    expect(karaokeLyricIndex(Duration.zero), 0);
    expect(karaokeLyricIndex(const Duration(milliseconds: 3999)), 0);
    expect(karaokeLyricIndex(const Duration(seconds: 4)), 1);
    expect(karaokeLyricIndex(const Duration(seconds: 8)), 2);
    expect(karaokeLyricIndex(const Duration(seconds: 12)), 3);
    expect(karaokeLyricIndex(const Duration(seconds: 16)), 3);
    expect(karaokeLyricIndex(const Duration(seconds: 30)), 3);
  });
}
