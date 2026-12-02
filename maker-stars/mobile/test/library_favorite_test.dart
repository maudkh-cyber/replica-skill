import 'package:flutter_test/flutter_test.dart';
import 'package:maker_stars/features/library/library_repository.dart';

void main() {
  test('published favorite exposes metadata and UTC timestamp', () {
    final item = LibraryFavorite.fromJson({
      'track_id': 'example',
      'saved_at': '2026-12-02T10:00:00+01:00',
      'catalog_published': true,
      'title': 'Original test',
      'artist': 'Test artist',
      'language_code': 'fr',
      'duration_ms': 1000,
    });
    expect(item.title, 'Original test');
    expect(item.durationMs, 1000);
    expect(item.savedAt, DateTime.utc(2026, 12, 2, 9));
  });

  test('withdrawn favorite hides any metadata accidentally returned', () {
    final item = LibraryFavorite.fromJson({
      'track_id': 'example',
      'saved_at': '2026-12-02T09:00:00Z',
      'catalog_published': false,
      'title': 'Hidden',
      'artist': 'Hidden',
      'language_code': 'fr',
      'duration_ms': 1000,
    });
    expect(item.catalogPublished, isFalse);
    expect(item.title, isNull);
    expect(item.artist, isNull);
    expect(item.languageCode, isNull);
    expect(item.durationMs, isNull);
  });
}
