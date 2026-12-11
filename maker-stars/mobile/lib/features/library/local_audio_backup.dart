import 'dart:io';
import 'dart:typed_data';

/// Local immutable audio versions. Pass an app-private, account-scoped
/// directory; never expose this directory via a public storage provider.
/// Serialize calls per version in the application controller.
class LocalAudioBackup {
  LocalAudioBackup(this.root);
  final Directory root;

  static void _validate(String value) {
    if (!RegExp(r'^[a-zA-Z0-9_-]{1,80}$').hasMatch(value)) {
      throw ArgumentError('Invalid identifier');
    }
  }

  Future<File> saveVersion({
    required String recordingId,
    required String versionId,
    required Uint8List wav,
  }) async {
    _validate(recordingId);
    _validate(versionId);
    if (wav.isEmpty) throw ArgumentError('Empty audio');
    final dir = Directory('${root.path}/$recordingId');
    await dir.create(recursive: true);
    // Exclusive directory creation is not guaranteed by Dart create().
    // The controller must serialize writes; this lock also protects
    // cooperating callers across instances.
    final lock = await File('${dir.path}/.write.lock').open(mode: FileMode.append);
    try {
      await lock.lock(FileLock.exclusive);
      final target = File('${dir.path}/$versionId.wav');
      if (await target.exists()) {
        throw StateError('Version already exists');
      }
      final temp = File('${dir.path}/$versionId.partial');
      try {
        await temp.writeAsBytes(wav, flush: true);
        return await temp.rename(target.path);
      } catch (_) {
        if (await temp.exists()) await temp.delete();
        rethrow;
      }
    } finally {
      await lock.close();
    }
  }

  Future<List<File>> listVersions(String recordingId) async {
    _validate(recordingId);
    final dir = Directory('${root.path}/$recordingId');
    if (!await dir.exists()) return [];
    final files = await dir.list(followLinks: false)
        .where((entry) => entry is File && entry.path.endsWith('.wav'))
        .cast<File>().toList();
    files.sort((a, b) => a.path.compareTo(b.path));
    return files;
  }
}
