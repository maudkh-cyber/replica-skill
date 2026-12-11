import 'dart:io';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';
import '../studio/voice_draft_store.dart';
import '../studio/voice_mixer.dart';
import 'local_audio_backup.dart';

/// The draft store remains the source of truth for original recordings.
/// This adapter stores rendered WAV versions separately, per account.
class PersonalMixLibrary {
  PersonalMixLibrary(this.drafts, {Future<Directory> Function()? rootProvider})
      : _rootProvider = rootProvider ?? getApplicationSupportDirectory;

  final VoiceDraftStore drafts;
  final Future<Directory> Function() _rootProvider;

  void _guard() {
    if (!RegExp(r'^[a-fA-F0-9]{8}-[a-fA-F0-9]{4}-[a-fA-F0-9]{4}-[a-fA-F0-9]{4}-[a-fA-F0-9]{12}$').hasMatch(drafts.userId) ||
        !drafts.isCurrentUser()) {
      throw StateError('Session unavailable');
    }
  }

  Future<LocalAudioBackup> _backup() async {
    _guard();
    final root = await _rootProvider();
    _guard();
    return LocalAudioBackup(Directory(
      '${root.path}/maker_stars_mixes/${drafts.userId.toLowerCase()}',
    ));
  }

  Future<void> saveMix({
    required String draftId,
    required String versionId,
    required Uint8List wav,
  }) async {
    _guard();
    await drafts.fileFor(draftId);
    _guard();
    // Reject malformed or unsupported audio before writing.
    final snapshot = Uint8List.fromList(wav);
    Pcm16Audio.decodeWav(snapshot);
    final backup = await _backup();
    _guard();
    await backup.saveVersion(recordingId: draftId, versionId: versionId, wav: snapshot);
    _guard();
  }

  /// Resolve only a listed, account-owned version; never accept a path.
  Future<File> fileForMix(String draftId, String versionId) async {
    _guard();
    if (!RegExp(r'^[a-zA-Z0-9_-]{1,80}(String draftId) async {
    _guard();
    await drafts.fileFor(draftId);
    final backup = await _backup();
    final files = await backup.listVersions(draftId);
    _guard();
    return List.unmodifiable(files.map((file) {
      final name = file.uri.pathSegments.last;
      return name.substring(0, name.length - 4);
    }));
  }
}
).hasMatch(versionId)) {
      throw ArgumentError('Invalid version identifier');
    }
    await drafts.fileFor(draftId);
    final backup = await _backup();
    final files = await backup.listVersions(draftId);
    _guard();
    for (final file in files) {
      if (file.uri.pathSegments.last == '$versionId.wav') {
        final type = await FileSystemEntity.type(file.path, followLinks: false);
        _guard();
        if (type == FileSystemEntityType.file) return file;
      }
    }
    throw StateError('Version unavailable');
  }

  Future<List<String>> listMixIds(String draftId) async {
    _guard();
    await drafts.fileFor(draftId);
    final backup = await _backup();
    final files = await backup.listVersions(draftId);
    _guard();
    return List.unmodifiable(files.map((file) {
      final name = file.uri.pathSegments.last;
      return name.substring(0, name.length - 4);
    }));
  }
}
