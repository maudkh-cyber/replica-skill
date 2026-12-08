import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:maker_stars/features/library/local_audio_backup.dart';

void main() {
  late Directory root;
  late LocalAudioBackup backup;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('ms_backup_test');
    backup = LocalAudioBackup(root);
  });
  tearDown(() async { await root.delete(recursive: true); });

  test('original survives a separate version and repository restart', () async {
    final original = Uint8List.fromList([1, 2, 3]);
    await backup.saveVersion(recordingId: 'song', versionId: 'original', wav: original);
    await backup.saveVersion(recordingId: 'song', versionId: 'mix1', wav: Uint8List.fromList([4]));
    final reopened = LocalAudioBackup(root);
    final versions = await reopened.listVersions('song');
    expect(versions.length, 2);
    expect(await File('${root.path}/song/original.wav').readAsBytes(), original);
  });

  test('existing version cannot be overwritten', () async {
    final file = await backup.saveVersion(recordingId: 'song', versionId: 'v1', wav: Uint8List.fromList([1]));
    await expectLater(backup.saveVersion(recordingId: 'song', versionId: 'v1', wav: Uint8List.fromList([2])), throwsStateError);
    expect(await file.readAsBytes(), [1]);
  });

  test('partial files are not listed', () async {
    final dir = await Directory('${root.path}/song').create();
    await File('${dir.path}/v1.partial').writeAsBytes([1]);
    expect(await backup.listVersions('song'), isEmpty);
  });

  test('invalid identifiers and empty payloads are rejected', () async {
    await expectLater(backup.saveVersion(recordingId: '../other', versionId: 'v1', wav: Uint8List.fromList([1])), throwsArgumentError);
    await expectLater(backup.saveVersion(recordingId: 'song', versionId: 'v1', wav: Uint8List(0)), throwsArgumentError);
  });
}
