import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:maker_stars/features/library/personal_mix_library.dart';
import 'package:maker_stars/features/studio/voice_draft_store.dart';
import 'package:maker_stars/features/studio/voice_mixer.dart';

void main() {
  test('mix stays separate from original and is scoped to the account', () async {
    final root = await Directory.systemTemp.createTemp('ms_mix');
    addTearDown(() => root.delete(recursive: true));
    var active = true;
    final drafts = VoiceDraftStore(
      userId: '00000000-0000-0000-0000-000000000001',
      isCurrentUser: () => active, rootProvider: () async => root);
    final original = Pcm16Audio(8000, Int16List.fromList([1, 2])).encodeWav();
    final source = await File('${root.path}/source.wav').writeAsBytes(original);
    final draft = await drafts.save(source);
    final library = PersonalMixLibrary(drafts, rootProvider: () async => root);
    final mix = Pcm16Audio(8000, Int16List.fromList([3, 4])).encodeWav();
    await library.saveMix(draftId: draft.id, versionId: 'mix1', wav: mix);
    expect(await library.listMixIds(draft.id), ['mix1']);
    expect(await (await drafts.fileFor(draft.id)).readAsBytes(), original);
    await expectLater(library.saveMix(draftId: draft.id, versionId: 'bad',
      wav: Uint8List.fromList([1])), throwsFormatException);
    final other = VoiceDraftStore(
      userId: '00000000-0000-0000-0000-000000000002',
      isCurrentUser: () => true, rootProvider: () async => root);
    await expectLater(PersonalMixLibrary(other, rootProvider: () async => root)
      .listMixIds(draft.id), throwsStateError);
    active = false;
    await expectLater(library.listMixIds(draft.id), throwsStateError);
  });
}
