import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:maker_stars/features/studio/voice_draft_store.dart';
import 'package:maker_stars/features/studio/voice_mixer.dart';
import 'package:maker_stars/features/library/personal_mix_library.dart';
import 'package:maker_stars/features/library/personal_songs_repository.dart';

void main() {
  test('local songs expose original and mix, then reject logout', () async {
    final root = await Directory.systemTemp.createTemp('ms_songs');
    addTearDown(() => root.delete(recursive: true));
    var active = true;
    final drafts = VoiceDraftStore(
      userId: '12345678-1234-1234-1234-123456789abc',
      isCurrentUser: () => active,
      rootProvider: () async => root,
    );
    final mix = PersonalMixLibrary(drafts, rootProvider: () async => root);
    final repo = PersonalSongsRepository(mix);
    expect(await repo.list(), isEmpty);
    final wav = Pcm16Audio(8000, Int16List.fromList([1, 2, 3])).encodeWav();
    final source = await File('${root.path}/source.wav').writeAsBytes(wav);
    final draft = await drafts.save(source);
    await mix.saveMix(draftId: draft.id, versionId: 'mix1', wav: wav);
    final songs = await repo.list();
    expect(songs.single.original.id, draft.id);
    expect(songs.single.versionIds, ['mix1']);
    active = false;
    await expectLater(repo.list(), throwsStateError);
  });
}
