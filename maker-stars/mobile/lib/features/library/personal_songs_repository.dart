import '../studio/voice_draft_store.dart';
import 'personal_mix_library.dart';

class PersonalSong {
  PersonalSong(this.original, Iterable<String> versions)
      : versionIds = List.unmodifiable(versions);
  final VoiceDraft original;
  final List<String> versionIds;
}

/// Local read model for Mes chansons. No catalog or cloud dependency.
class PersonalSongsRepository {
  PersonalSongsRepository(this.library);
  final PersonalMixLibrary library;

  void _guard() {
    if (!library.drafts.isCurrentUser()) {
      throw StateError('Session unavailable');
    }
  }

  Future<List<PersonalSong>> list() async {
    _guard();
    final drafts = await library.drafts.list();
    final songs = <PersonalSong>[];
    for (final draft in drafts) {
      _guard();
      final versions = await library.listMixIds(draft.id);
      songs.add(PersonalSong(draft, versions));
    }
    _guard();
    return List.unmodifiable(songs);
  }
}
