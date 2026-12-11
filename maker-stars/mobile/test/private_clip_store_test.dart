import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:maker_stars/features/library/private_clip_store.dart';

void main() {
  const accountA = 'a0000000-0000-4000-8000-000000000001';
  const accountB = 'a0000000-0000-4000-8000-000000000002';
  late Directory root;
  late File source;
  late bool active;
  late PrivateClipStore store;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('ms_clips_');
    source = await File(root.path + '/source.mp4').writeAsBytes([1, 2, 3]);
    active = true;
    store = PrivateClipStore(userId: accountA, isCurrentUser: () => active,
      rootProvider: () async => root);
  });
  tearDown(() async { await root.delete(recursive: true); });

  test('saved clip persists across store instances, source is untouched', () async {
    final clip = await store.save(source);
    final reopened = PrivateClipStore(userId: accountA, isCurrentUser: () => true,
      rootProvider: () async => root);
    expect((await reopened.list()).single.id, clip.id);
    expect(await (await reopened.fileFor(clip.id)).readAsBytes(), [1, 2, 3]);
    await reopened.delete(clip.id);
    expect(await reopened.list(), isEmpty);
    expect(await source.readAsBytes(), [1, 2, 3]);
  });

  test('different accounts cannot resolve each other clips', () async {
    final clip = await store.save(source);
    final other = PrivateClipStore(userId: accountB, isCurrentUser: () => true,
      rootProvider: () async => root);
    expect(await other.list(), isEmpty);
    await expectLater(other.fileFor(clip.id), throwsStateError);
  });

  test('inactive session cannot save, list or delete', () async {
    final clip = await store.save(source);
    active = false;
    await expectLater(store.save(source), throwsStateError);
    await expectLater(store.list(), throwsStateError);
    await expectLater(store.delete(clip.id), throwsStateError);
  });

  test('empty source and traversal are rejected', () async {
    await source.writeAsBytes([]);
    await expectLater(store.save(source), throwsStateError);
    await expectLater(store.fileFor('../source'), throwsArgumentError);
    expect(await store.list(), isEmpty);
  });

  test('concurrent saves have distinct IDs and preserve both copies', () async {
    final clips = await Future.wait([store.save(source), store.save(source)]);
    expect(clips.first.id, isNot(clips.last.id));
    expect((await store.list()).length, 2);
  });
}
