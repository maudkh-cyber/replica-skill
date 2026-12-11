import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// VIDEO-06: local development-only export of aligned H264 and AAC or PCM16 WAV.
/// Sources must come from the trusted, account-scoped media selection layer
/// (not yet implemented). Do not expose this service to untrusted paths.
class PrivateVideoExport {
  PrivateVideoExport({
    required String userId,
    required this.isCurrentUser,
    MethodChannel? channel,
    Future<Directory> Function()? tempProvider,
    this.enabled = const bool.fromEnvironment('MS_VIDEO_BETA'),
  }) : account = userId.toLowerCase(),
       _channel = channel ?? const MethodChannel('maker_stars/private_video'),
       _tempProvider = tempProvider ?? getTemporaryDirectory;

  static const maxBytes = 256 * 1024 * 1024;
  final String account;
  final bool Function() isCurrentUser;
  final bool enabled;
  final MethodChannel _channel;
  final Future<Directory> Function() _tempProvider;
  String? _job;
  bool _cancelled = false;

  static bool validAccount(String value) => RegExp(
    r'^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$',
  ).hasMatch(value);

  void _guard() {
    if (!enabled || !kDebugMode || !validAccount(account) ||
        !isCurrentUser() || _cancelled) {
      throw StateError('Video export unavailable');
    }
  }

  /// Copies bounded input snapshots rather than letting Android read
  /// caller-supplied paths. The returned directory is owned by the caller
  /// and must be cleaned up or moved into a future private clip repository.
  Future<File> export({required File video, required File audio, bool audioIsWav = false}) async {
    if (_job != null) throw StateError('Export already running');
    _cancelled = false;
    _guard();
    final random = Random.secure();
    final id = List.generate(16, (_) =>
        random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
    _job = id;
    Directory? workspace;
    var ready = false;
    try {
      final cache = await _tempProvider();
      _guard();
      final root = await cache.resolveSymbolicLinks();
      final path = '$root/maker_stars_video/$account/$id';
      final dir = Directory(path);
      if (await dir.exists()) throw StateError('Job already exists');
      await dir.create(recursive: true);
      workspace = dir;
      if (await dir.resolveSymbolicLinks() != path) {
        workspace = null; // Never recursively delete an unexpected alias.
        throw StateError('Invalid workspace');
      }
      await _snapshot(video, File('$path/video.mp4'));
      final audioName = audioIsWav ? 'audio.wav' : 'audio.m4a';
      await _snapshot(audio, File('$path/$audioName'), limit: audioIsWav ? 32 * 1024 * 1024 : maxBytes);
      _guard();
      final result = await _channel.invokeMethod<String>('export',
        {'account': account, 'job': id});
      _guard();
      if (result != 'clip.mp4') throw StateError('Invalid export result');
      final output = File('$path/clip.mp4');
      if (await FileSystemEntity.type(output.path, followLinks: false) !=
          FileSystemEntityType.file || await output.length() == 0) {
        throw StateError('Missing export');
      }
      _guard();
      await File('$path/video.mp4').delete();
      for (final name in ['audio.wav', 'audio.m4a']) {
        final staged = File('$path/$name');
        if (await staged.exists()) await staged.delete();
      }
      _guard();
      ready = true;
      return output;
    } finally {
      try {
        if (!ready && workspace != null && await workspace.exists()) {
          await workspace.delete(recursive: true);
        }
      } finally {
        _job = null;
      }
    }
  }

  Future<void> _snapshot(File source, File target, {int limit = maxBytes}) async {
    _guard();
    if (await FileSystemEntity.type(source.path, followLinks: false) !=
        FileSystemEntityType.file) throw StateError('Invalid media');
    final size = await source.length();
    if (size < 1 || size > limit) throw StateError('Invalid media size');
    final writer = await target.open(mode: FileMode.writeOnly);
    var count = 0;
    try {
      await for (final chunk in source.openRead()) {
        _guard();
        count += chunk.length;
        if (count > size) throw StateError('Media changed');
        await writer.writeFrom(chunk);
      }
      if (count != size) throw StateError('Media changed');
      await writer.flush();
    } finally {
      await writer.close();
    }
    _guard();
  }

  Future<void> cancel() async {
    final id = _job;
    _cancelled = true;
    if (id != null) {
      await _channel.invokeMethod<bool>('cancel', {'account': account, 'job': id});
    }
  }
}
