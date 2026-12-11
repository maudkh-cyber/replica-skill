import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:maker_stars/features/library/personal_mix_library.dart';
import 'package:maker_stars/features/studio/voice_draft_store.dart';
import 'package:maker_stars/features/studio/voice_mixer.dart';
import 'package:maker_stars/features/studio/vocal_edit_session.dart';
import 'package:maker_stars/features/studio/vocal_effects.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const account = 'a0000000-0000-4000-8000-000000000001';
  late Directory root;
  late VoiceDraftStore drafts;
  late PersonalMixLibrary library;
  late bool active;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('ms_vocal_edit_test_');
    active = true;
    drafts = VoiceDraftStore(userId: account, isCurrentUser: () => active,
      rootProvider: () async => root);
    library = PersonalMixLibrary(drafts, rootProvider: () async => root);
  });
  tearDown(() async { await root.delete(recursive: true); });
  Future<VoiceDraft> wavDraft() async {
    final bytes = Pcm16Audio(8000, Int16List.fromList(List.filled(8000, 9000))).encodeWav();
    final file = await File(root.path + '/source.wav').writeAsBytes(bytes);
    return drafts.save(file);
  }

  test('render and save two distinct versions, preserve original', () async {
    final draft = await wavDraft();
    final session = VocalEditSession(library, draft.id, tempProvider: () async => root);
    final original = await (await session.original()).readAsBytes();
    await session.render(VocalEffects.natural);
    final first = await session.save();
    await session.render(VocalEffects.studio);
    final second = await session.save();
    expect(second, isNot(first));
    expect(await library.listMixIds(draft.id), unorderedEquals([first, second]));
    expect(await (await library.fileForMix(draft.id, first)).readAsBytes(), original);
    expect(await (await library.fileForMix(draft.id, second)).readAsBytes(), isNot(original));
    expect(await (await session.original()).readAsBytes(), original);
    await session.close();
    expect(await root.list().any((e) => e.path.contains('/ms_vocal_edit_')), isFalse);
  });

  test('save before render and inactive session are rejected', () async {
    final draft = await wavDraft();
    final session = VocalEditSession(library, draft.id, tempProvider: () async => root);
    await expectLater(session.save(), throwsStateError);
    active = false;
    await expectLater(session.render(VocalEffects.studio), throwsStateError);
    await session.close();
  });

  test('injected AAC decoder creates a version without replacing M4A', () async {
    final original = await File(root.path + '/legacy_input.m4a').writeAsBytes([1, 2, 3]);
    final draft = await drafts.save(original);
    var calls = 0;
    final session = VocalEditSession(library, draft.id,
      tempProvider: () async => root,
      decodeM4a: (source, destination) async {
        calls++;
        expect(await source.readAsBytes(), [1, 2, 3]);
        await destination.writeAsBytes(
          Pcm16Audio(8000, Int16List.fromList(List.filled(8000, 9000))).encodeWav());
      });
    await session.render(VocalEffects.studio);
    final version = await session.save();
    expect(calls, 1);
    expect(await (await drafts.fileFor(draft.id)).readAsBytes(), [1, 2, 3]);
    expect(Pcm16Audio.decodeWav(await (await library.fileForMix(draft.id, version)).readAsBytes()).frameCount, 8000);
    await session.close();
  });

  test('legacy M4A draft cannot be rendered as WAV and is not deleted', () async {
    final file = await File(root.path + '/legacy.m4a').writeAsBytes([1, 2, 3]);
    final draft = await drafts.save(file);
    final session = VocalEditSession(library, draft.id, tempProvider: () async => root);
    await expectLater(session.render(VocalEffects.studio), throwsFormatException);
    expect(await (await drafts.fileFor(draft.id)).readAsBytes(), [1, 2, 3]);
    await session.close();
  });
}
