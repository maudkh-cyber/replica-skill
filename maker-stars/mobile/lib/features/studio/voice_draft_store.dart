import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

class VoiceDraft {
  const VoiceDraft(this.id, this.createdAt, this.sizeBytes);
  final String id;
  final DateTime createdAt;
  final int sizeBytes;
}

/// App-private, device-local drafts. No cloud sync, no media sharing.
/// Account partitioning is enforced by the caller's live auth session.
/// App sandbox isolation is not encryption or protection on a rooted device.
class VoiceDraftStore {
  VoiceDraftStore({required this.userId, required this.isCurrentUser,
    Future<Directory> Function()? rootProvider})
      : _rootProvider = rootProvider ?? getApplicationSupportDirectory;

  final String userId;
  final bool Function() isCurrentUser;
  final Future<Directory> Function() _rootProvider;
  static final _uuid = RegExp(r'^[a-fA-F0-9]{8}-[a-fA-F0-9]{4}-[a-fA-F0-9]{4}-[a-fA-F0-9]{4}-[a-fA-F0-9]{12}$');
  static final _id = RegExp(r'^([0-9]{13})-([a-f0-9]{32})$');
  static const maxBytes = 50 * 1024 * 1024;
  static const maxDrafts = 50;
  // Serialize saves across store instances in the same app isolate/account.
  static final _saveQueues = <String, Future<void>>{};

  void _guard() {
    if (!_uuid.hasMatch(userId) || !isCurrentUser()) {
      throw StateError('Session unavailable');
    }
  }

  Future<Directory> _folder() async {
    _guard();
    final root = await _rootProvider();
    _guard();
    final dir = Directory('${root.path}/maker_stars_voice/${userId.toLowerCase()}');
    await dir.create(recursive: true);
    _guard();
    return dir;
  }

  Future<List<VoiceDraft>> list() async {
    final folder = await _folder();
    final result = <VoiceDraft>[];
    await for (final entity in folder.list(followLinks: false)) {
      _guard();
      if (entity is! File) continue;
      final name = entity.uri.pathSegments.last;
      if (!name.endsWith('.m4a') && !name.endsWith('.wav')) continue;
      final id = name.substring(0, name.length - 4);
      final match = _id.firstMatch(id);
      if (match == null) continue;
      final bytes = await entity.length();
      if (bytes < 1 || bytes > maxBytes) continue;
      result.add(VoiceDraft(id,
        DateTime.fromMillisecondsSinceEpoch(int.parse(match.group(1)!), isUtc: true),
        bytes));
    }
    _guard();
    result.sort((a,b) => b.id.compareTo(a.id));
    return List.unmodifiable(result);
  }

  Future<VoiceDraft> save(File source) async {
    _guard();
    final key = userId.toLowerCase();
    final previous = _saveQueues[key] ?? Future<void>.value();
    final done = Completer<void>();
    final completion = done.future;
    _saveQueues[key] = completion;
    try {
      await previous;
      _guard();
      return await _saveSerially(source);
    } finally {
      done.complete();
      if (identical(_saveQueues[key], completion)) _saveQueues.remove(key);
    }
  }

  Future<VoiceDraft> _saveSerially(File source) async {
    _guard();
    final size = await source.length();
    if (size < 1 || size > maxBytes) throw StateError('Invalid audio size');
    if ((await list()).length >= maxDrafts) throw StateError('Draft limit');
    final folder = await _folder();
    final now = DateTime.now().toUtc();
    final random = Random.secure();
    final nonce = List.generate(16, (_) => random.nextInt(256)
      .toRadixString(16).padLeft(2, '0')).join();
    final id = '${now.millisecondsSinceEpoch}-$nonce';
    final temporary = File('${folder.path}/$id.part');
    final extension = source.path.toLowerCase().endsWith('.wav') ? 'wav' : 'm4a';
    final finalFile = File('${folder.path}/$id.$extension');
    try {
      // Bound the copy even if the recorder changes the source after stat.
      final writer = await temporary.open(mode: FileMode.writeOnly);
      try {
        var copied = 0;
        await for (final chunk in source.openRead()) {
          _guard();
          copied += chunk.length;
          if (copied > size) throw StateError('Source changed');
          await writer.writeFrom(chunk);
        }
        if (copied != size) throw StateError('Incomplete copy');
        await writer.flush();
      } finally {
        await writer.close();
      }
      _guard();
      if (await temporary.length() != size) throw StateError('Incomplete copy');
      await temporary.rename(finalFile.path);
      _guard();
      return VoiceDraft(id, now, size);
    } catch (_) {
      if (await temporary.exists()) await temporary.delete();
      if (await finalFile.exists()) await finalFile.delete();
      rethrow;
    }
  }

  /// Restore a verified original under its original ID, never overwriting
  /// local audio. Use the same account queue as ordinary recording saves.
  Future<VoiceDraft> restoreVerified({
    required String id, required String format, required Uint8List bytes,
    required int expectedSize, required String expectedHash,
  }) async {
    _guard();
    final match = _id.firstMatch(id);
    if (match == null || !['wav', 'm4a'].contains(format) ||
        expectedSize < 1 || expectedSize > maxBytes || bytes.length != expectedSize ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(expectedHash)) {
      throw ArgumentError('Invalid restore metadata');
    }
    final snapshot = Uint8List.fromList(bytes);
    if (sha256.convert(snapshot).toString() != expectedHash) {
      throw StateError('Backup integrity failed');
    }
    final key = userId.toLowerCase();
    final previous = _saveQueues[key] ?? Future<void>.value();
    final done = Completer<void>();
    final completion = done.future;
    _saveQueues[key] = completion;
    try {
      await previous;
      _guard();
      final folder = await _folder();
      final target = File('${folder.path}/$id.$format');
      final draft = VoiceDraft(id,
        DateTime.fromMillisecondsSinceEpoch(int.parse(match.group(1)!), isUtc: true),
        expectedSize);
      for (final ext in ['wav', 'm4a']) {
        final existing = File('${folder.path}/$id.$ext');
        final type = await FileSystemEntity.type(existing.path, followLinks: false);
        _guard();
        if (type == FileSystemEntityType.notFound) continue;
        if (type == FileSystemEntityType.file && ext == format &&
            await existing.length() == expectedSize &&
            (await sha256.bind(existing.openRead()).first).toString() == expectedHash) {
          _guard();
          return draft;
        }
        throw StateError('Existing original differs');
      }
      if ((await list()).length >= maxDrafts) throw StateError('Draft limit');
      _guard();
      final temporary = File('${folder.path}/$id.restore.part');
      try {
        await temporary.writeAsBytes(snapshot, flush: true);
        _guard();
        if (await temporary.length() != expectedSize ||
            (await sha256.bind(temporary.openRead()).first).toString() != expectedHash) {
          throw StateError('Incomplete restore');
        }
        _guard();
        await temporary.rename(target.path);
        _guard();
        return draft;
      } finally {
        if (await temporary.exists()) await temporary.delete();
      }
    } finally {
      done.complete();
      if (identical(_saveQueues[key], completion)) _saveQueues.remove(key);
    }
  }

  Future<File> fileFor(String id) async {
    if (!_id.hasMatch(id)) throw ArgumentError('Invalid draft identifier');
    final folder = await _folder();
    for (final extension in ['m4a', 'wav']) {
      final file = File('${folder.path}/$id.$extension');
      final type = await FileSystemEntity.type(file.path, followLinks: false);
      _guard();
      if (type == FileSystemEntityType.file) return file;
    }
    throw StateError('Draft unavailable');
  }

  Future<void> delete(String id) async {
    final file = await fileFor(id);
    _guard();
    await file.delete();
  }
}
