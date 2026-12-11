import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:path_provider/path_provider.dart';

class PrivateClip {
  const PrivateClip(this.id, this.createdAt, this.sizeBytes);
  final String id;
  final DateTime createdAt;
  final int sizeBytes;
}

/// Account-scoped local clips. Never uses the gallery or cloud.
/// The caller must validate playable MP4 and duration before saving.
/// Stored media remains private to the application sandbox, not encrypted.
class PrivateClipStore {
  PrivateClipStore({required String userId, required this.isCurrentUser,
    Future<Directory> Function()? rootProvider})
      : account = userId.toLowerCase(),
        _rootProvider = rootProvider ?? getApplicationSupportDirectory;

  final String account;
  final bool Function() isCurrentUser;
  final Future<Directory> Function() _rootProvider;
  static const maxBytes = 256 * 1024 * 1024;
  static const maxTotalBytes = 1024 * 1024 * 1024;
  static const maxClips = 30;
  static final _id = RegExp(r'^([0-9]{13})-([a-f0-9]{32})$');
  static final _account = RegExp(r'^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$');
  static final _queues = <String, Future<void>>{};

  void _guard() {
    if (!_account.hasMatch(account) || !isCurrentUser()) {
      throw StateError('Session unavailable');
    }
  }

  Future<Directory> _folder() async {
    _guard();
    final root = await _rootProvider();
    final base = await root.resolveSymbolicLinks();
    _guard();
    final folder = Directory('$base/maker_stars_clips/$account');
    await folder.create(recursive: true);
    if (await folder.resolveSymbolicLinks() != folder.path) {
      throw StateError('Unexpected clip directory');
    }
    _guard();
    return folder;
  }

  Future<List<PrivateClip>> list() async {
    final folder = await _folder();
    final items = <PrivateClip>[];
    await for (final entity in folder.list(followLinks: false)) {
      _guard();
      if (entity is! File) continue;
      final name = entity.uri.pathSegments.last;
      if (!name.endsWith('.mp4')) continue;
      final id = name.substring(0, name.length - 4);
      final match = _id.firstMatch(id);
      if (match == null) continue;
      final size = await entity.length();
      if (size < 1 || size > maxBytes) continue;
      items.add(PrivateClip(id, DateTime.fromMillisecondsSinceEpoch(
        int.parse(match.group(1)!), isUtc: true), size));
    }
    _guard();
    items.sort((a,b) => b.id.compareTo(a.id));
    return List.unmodifiable(items);
  }

  Future<T> _serial<T>(Future<T> Function() action) async {
    _guard();
    final previous = _queues[account] ?? Future<void>.value();
    final done = Completer<void>();
    final completion = done.future;
    _queues[account] = completion;
    try {
      await previous;
      _guard();
      return await action();
    } finally {
      done.complete();
      if (identical(_queues[account], completion)) _queues.remove(account);
    }
  }

  Future<PrivateClip> save(File source) => _serial(() async {
    if (await FileSystemEntity.type(source.path, followLinks: false) !=
        FileSystemEntityType.file) throw StateError('Invalid source');
    final size = await source.length();
    if (size < 1 || size > maxBytes) throw StateError('Invalid clip size');
    final clips = await list();
    if (clips.length >= maxClips ||
        clips.fold<int>(0, (total, clip) => total + clip.sizeBytes) + size > maxTotalBytes) {
      throw StateError('Clip quota reached');
    }
    final folder = await _folder();
    final now = DateTime.now().toUtc();
    final random = Random.secure();
    final nonce = List.generate(16, (_) =>
      random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
    final id = '${now.millisecondsSinceEpoch}-$nonce';
    final target = File('${folder.path}/$id.mp4');
    final part = File('${folder.path}/$id.part');
    if (await target.exists() || await part.exists()) throw StateError('Clip exists');
    var count = 0;
    try {
      final writer = await part.open(mode: FileMode.writeOnly);
      try {
        await for (final chunk in source.openRead()) {
          _guard();
          count += chunk.length;
          if (count > size) throw StateError('Source changed');
          await writer.writeFrom(chunk);
        }
        if (count != size) throw StateError('Source changed');
        await writer.flush();
      } finally {
        await writer.close();
      }
      _guard();
      if (await target.exists()) throw StateError('Clip exists');
      _guard();
      await part.rename(target.path);
      return PrivateClip(id, now, size);
    } finally {
      if (await part.exists()) await part.delete();
    }
  });

  Future<File> fileFor(String id) async {
    if (!_id.hasMatch(id)) throw ArgumentError('Invalid clip ID');
    final folder = await _folder();
    final file = File('${folder.path}/$id.mp4');
    if (await FileSystemEntity.type(file.path, followLinks: false) !=
        FileSystemEntityType.file) throw StateError('Clip unavailable');
    _guard();
    return file;
  }

  Future<void> delete(String id) => _serial(() async {
    final file = await fileFor(id);
    _guard();
    await file.delete();
  });
}
