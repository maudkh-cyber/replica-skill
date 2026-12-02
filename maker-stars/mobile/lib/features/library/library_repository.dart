import 'package:supabase_flutter/supabase_flutter.dart';

/// Metadata only. A published track does NOT grant permission to play,
/// record or share media. Those actions require a separate server check.
class LibraryFavorite {
  const LibraryFavorite({
    required this.trackId,
    required this.savedAt,
    required this.catalogPublished,
    this.title,
    this.artist,
    this.languageCode,
    this.durationMs,
  });

  final String trackId;
  final DateTime savedAt;
  final bool catalogPublished;
  final String? title;
  final String? artist;
  final String? languageCode;
  final int? durationMs;

  factory LibraryFavorite.fromJson(Map<String, dynamic> json) {
    final published = json['catalog_published'] as bool;
    return LibraryFavorite(
      trackId: json['track_id'] as String,
      savedAt: DateTime.parse(json['saved_at'] as String).toUtc(),
      catalogPublished: published,
      title: published ? json['title'] as String? : null,
      artist: published ? json['artist'] as String? : null,
      languageCode: published ? json['language_code'] as String? : null,
      durationMs: published ? json['duration_ms'] as int? : null,
    );
  }
}

class LibraryPage {
  LibraryPage(List<LibraryFavorite> items, this.hasMore)
      : items = List.unmodifiable(items);

  final List<LibraryFavorite> items;
  final bool hasMore;
  LibraryFavorite? get cursor => items.isEmpty ? null : items.last;
}

class LibrarySessionChanged implements Exception {
  const LibrarySessionChanged();
}

/// Never persist another user's results or send a client-selected user ID.
class LibraryRepository {
  LibraryRepository(this._client);

  final SupabaseClient _client;

  String _requireUser() {
    final id = _client.auth.currentUser?.id;
    if (id == null) throw const LibrarySessionChanged();
    return id;
  }

  void _verifySession(String userId) {
    if (_client.auth.currentUser?.id != userId) {
      throw const LibrarySessionChanged();
    }
  }

  Future<LibraryPage> listFavorites({
    int pageSize = 30,
    LibraryFavorite? before,
  }) async {
    // Request one extra item to determine whether another page exists.
    if (pageSize < 1 || pageSize > 99) {
      throw RangeError.range(pageSize, 1, 99, 'pageSize');
    }
    final userId = _requireUser();
    final result = await _client.rpc(
      'maker_stars_list_favorites',
      params: {
        'p_limit': pageSize + 1,
        'p_before_created_at': before?.savedAt.toIso8601String(),
        'p_before_track_id': before?.trackId,
      },
    );
    _verifySession(userId);
    final items = (result as List)
        .map((row) => LibraryFavorite.fromJson(
              Map<String, dynamic>.from(row as Map),
            ))
        .toList(growable: false);
    return LibraryPage(items.take(pageSize).toList(), items.length > pageSize);
  }

  /// Idempotent desired-state mutation. The server derives owner from JWT.
  Future<bool> setFavorite(String trackId, bool isFavorite) async {
    final userId = _requireUser();
    final result = await _client.rpc(
      'maker_stars_set_favorite',
      params: {
        'p_track_id': trackId,
        'p_is_favorite': isFavorite,
      },
    );
    _verifySession(userId);
    return result as bool;
  }
}
