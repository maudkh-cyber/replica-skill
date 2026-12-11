import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'private_video_export.dart';

/// VIDEO-03: explicitly selected MP4 only. No broad gallery permission.
/// The caller owns the temporary copy and must release it after use.
/// No camera, playback, persistent media catalogue or cloud transfer yet.
class PrivateVideoImport {
  PrivateVideoImport({
    required String userId,
    required this.isCurrentUser,
    MethodChannel? channel,
    Future<Directory> Function()? tempProvider,
    this.enabled = const bool.fromEnvironment('MS_VIDEO_BETA'),
  }) : account = userId.toLowerCase(),
       _channel = channel ?? const MethodChannel('maker_stars/private_video_picker'),
       _tempProvider = tempProvider ?? getTemporaryDirectory;

  final String account;
  final bool Function() isCurrentUser;
  final bool enabled;
  final MethodChannel _channel;
  final Future<Directory> Function() _tempProvider;
  String? _job;
  bool _cancelled = false;

  bool get _active => enabled && kDebugMode &&
      PrivateVideoExport.validAccount(account) && isCurrentUser() && !_cancelled;

  Future<File?> pick() async {
    if (_job != null) throw StateError('Import already running');
    _cancelled = false;
    if (!_active) throw StateError('Video import unavailable');
    final random = Random.secure();
    final id = List.generate(16, (_) =>
        random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
    _job = id;
    Directory? workspace;
    var ready = false;
    try {
      final cache = await _tempProvider();
      final root = await cache.resolveSymbolicLinks();
      if (!_active) return null;
      final path = '$root/maker_stars_video_import/$account/$id';
      workspace = Directory(path);
      if (await workspace.exists()) {
        workspace = null;
        throw StateError('Import already exists');
      }
      final result = await _channel.invokeMethod<String>('pick',
        {'account': account, 'job': id});
      if (!_active || result == null) return null;
      if (result != 'video.mp4' ||
          await workspace.resolveSymbolicLinks() != path) {
        throw StateError('Invalid import result');
      }
      final output = File('$path/video.mp4');
      if (await FileSystemEntity.type(output.path, followLinks: false) !=
          FileSystemEntityType.file) throw StateError('Missing video');
      final size = await output.length();
      if (size < 1 || size > PrivateVideoExport.maxBytes) {
        throw StateError('Invalid video size');
      }
      if (!_active) return null;
      ready = true;
      return output;
    } finally {
      try {
        if (!ready && workspace != null && await workspace.exists() &&
            await workspace.resolveSymbolicLinks() == workspace.path) {
          await workspace.delete(recursive: true);
        }
      } finally {
        _job = null;
      }
    }
  }

  Future<void> cancel() async {
    final id = _job;
    _cancelled = true;
    if (id != null) {
      await _channel.invokeMethod<bool>('cancel', {'account': account, 'job': id});
    }
  }
}
