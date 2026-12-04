import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:maker_stars/features/studio/voice_draft_store.dart';

void main() {
  test('concurrent saves cannot exceed the account draft limit', () async {
    final root = await Directory.systemTemp.createTemp('maker_stars_limit_');
    try {
      const user = 'a0000000-0000-4000-8000-000000000003';
      final source = File('${root.path}/fixture.m4a');
      await source.writeAsBytes([1, 2, 3]);
      VoiceDraftStore makeStore() => VoiceDraftStore(userId: user,
        isCurrentUser: () => true, rootProvider: () async => root);
      final first = makeStore();
      final second = makeStore();
      for (var i = 0; i < VoiceDraftStore.maxDrafts - 1; i++) {
        await first.save(source);
      }
      Future<bool> attempt(VoiceDraftStore store) async {
        try {
          await store.save(source);
          return true;
        } on StateError {
          return false;
        }
      }
      final outcomes = await Future.wait([attempt(first), attempt(second)]);
      expect(outcomes.where((value) => value).length, 1);
      expect((await first.list()).length, VoiceDraftStore.maxDrafts);
      final item = (await first.list()).first;
      await first.delete(item.id);
      expect(await attempt(second), isTrue);
    } finally {
      await root.delete(recursive: true);
    }
  });

  test('drafts stay separated by account and reject stale session', () async {
    final root = await Directory.systemTemp.createTemp('maker_stars_test_');
    try {
      final source = File('${root.path}/fixture.m4a');
      // Synthetic bytes: storage tests do not claim to validate audio codecs.
      await source.writeAsBytes([1, 2, 3]);
      const a = 'a0000000-0000-4000-8000-000000000001';
      const b = 'a0000000-0000-4000-8000-000000000002';
      var current = a;
      final storeA = VoiceDraftStore(userId: a,
        isCurrentUser: () => current == a, rootProvider: () async => root);
      final storeB = VoiceDraftStore(userId: b,
        isCurrentUser: () => current == b, rootProvider: () async => root);
      final item = await storeA.save(source);
      expect((await storeA.list()).single.id, item.id);
      expect(await (await storeA.fileFor(item.id)).readAsBytes(), [1,2,3]);
      current = b;
      await expectLater(storeA.list(), throwsStateError);
      expect(await storeB.list(), isEmpty);
      await expectLater(storeB.fileFor(item.id), throwsStateError);
      await expectLater(storeB.fileFor('../voice'), throwsArgumentError);
      current = a;
      await storeA.delete(item.id);
      expect(await storeA.list(), isEmpty);
    } finally {
      await root.delete(recursive: true);
    }
  });
}
