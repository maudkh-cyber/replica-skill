import 'package:supabase_flutter/supabase_flutter.dart';
import '../library/library_repository.dart';

class CatalogTrack {
  const CatalogTrack({
    required this.id,
    required this.title,
    required this.artist,
    required this.languageCode,
    required this.durationMs,
    required this.isFavorite,
  });

  final String id;
  final String title;
  final String artist;
  final String languageCode;
  final int durationMs;
  final bool isFavorite;

  factory CatalogTrack.fromJson(Map<String, dynamic> json) => CatalogTrack(
        id: json['track_id'] as String,
        title: json['title'] as String,
        artist: json['artist'] as String,
        languageCode: json['language_code'] as String,
        durationMs: json['duration_ms'] as int,
        isFavorite: json['is_favorite'] as bool,
      );

  CatalogTrack withFavorite(bool value) => CatalogTrack(
        id: id,
        title: title,
        artist: artist,
        languageCode: languageCode,
        durationMs: durationMs,
        isFavorite: value,
      );
}

class CatalogPage {
  CatalogPage(List<CatalogTrack> items, this.hasMore)
      : items = List.unmodifiable(items);
  final List<CatalogTrack> items;
  final bool hasMore;
}

class CatalogRepository {
  CatalogRepository(this._client) : _library = LibraryRepository(_client);

  final SupabaseClient _client;
  final LibraryRepository _library;

  Future<CatalogPage> search({
    String query = '',
    String? afterId,
    int pageSize = 30,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) throw const LibrarySessionChanged();
    if (pageSize < 1 || pageSize > 99) {
      throw RangeError.range(pageSize, 1, 99, 'pageSize');
    }
    final normalized = query.trim();
    if (normalized.runes.length > 100) {
      throw ArgumentError('Search query too long');
    }
    final result = await _client.rpc(
      'maker_stars_search_catalog',
      params: {
        'p_query': normalized,
        'p_limit': pageSize + 1,
        'p_after_id': afterId,
      },
    );
    if (_client.auth.currentUser?.id != userId) {
      throw const LibrarySessionChanged();
    }
    final rows = (result as List)
        .map((row) => CatalogTrack.fromJson(
              Map<String, dynamic>.from(row as Map),
            ))
        .toList(growable: false);
    return CatalogPage(rows.take(pageSize).toList(), rows.length > pageSize);
  }

  Future<bool> setFavorite(String trackId, bool value) =>
      _library.setFavorite(trackId, value);
}
