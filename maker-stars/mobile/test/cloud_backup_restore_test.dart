import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maker_stars/features/library/cloud_backup_repository.dart';
import 'package:maker_stars/features/studio/voice_draft_store.dart';

void main() {
  const user = 'a0000000-0000-4000-8000-000000000001';
  const id = '1797000000000-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
  final bytes = Uint8List.fromList([1, 2, 3, 4]);
  final hash = sha256.convert(bytes).toString();
  late Directory root;
  late VoiceDraftStore store;
  late bool active;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('ms_restore');
    active = true;
    store = VoiceDraftStore(userId: user, isCurrentUser: () => active,
        rootProvider: () async => root);
  });
  tearDown(() async { await root.delete(recursive: true); });

  Future<VoiceDraft> restore(Uint8List data, String digest) =>
      store.restoreVerified(id: id, format: 'wav', bytes: data,
        expectedSize: data.length, expectedHash: digest);

  test('restore retains ID and repeated restore does not duplicate', () async {
    expect((await restore(bytes, hash)).id, id);
    await restore(bytes, hash);
    expect((await store.list()).length, 1);
    expect(await (await store.fileFor(id)).readAsBytes(), bytes);
  });

  test('reject corrupt data without creating a local draft', () async {
    await expectLater(restore(Uint8List.fromList([9]), hash), throwsStateError);
    expect(await store.list(), isEmpty);
  });

  test('reject replacement of original', () async {
    await restore(bytes, hash);
    final other = Uint8List.fromList([9, 8, 7, 6]);
    await expectLater(restore(other, sha256.convert(other).toString()), throwsStateError);
    expect(await (await store.fileFor(id)).readAsBytes(), bytes);
  });

  test('restore refuses inactive session', () async {
    active = false;
    await expectLater(restore(bytes, hash), throwsStateError);
  });

  test('manifest validates path, format, size and digest', () {
    final row = <String, dynamic>{'draft_id': id, 'file_format': 'wav',
      'size_bytes': bytes.length, 'sha256': hash};
    expect(BackupManifest.fromJson(row).matches(bytes), isTrue);
    expect(BackupManifest.fromJson(row).matches(Uint8List.fromList([1])), isFalse);
    expect(() => BackupManifest.fromJson({...row, 'draft_id': '../other'}),
      throwsFormatException);
  });
}
