import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'private_video_export.dart';

/// Debug-only decoder for an owned M4A draft. Caller validates ownership.
class PrivateAudioDecoder {
  PrivateAudioDecoder({required this.account, required this.isActive,
    MethodChannel? channel, Future<Directory> Function()? tempProvider})
    : _channel = channel ?? const MethodChannel('maker_stars/private_video'),
      _tempProvider = tempProvider ?? getTemporaryDirectory;
  final String account;
  final bool Function() isActive;
  final MethodChannel _channel;
  final Future<Directory> Function() _tempProvider;

  void _guard() {
    if (!kDebugMode || !PrivateVideoExport.validAccount(account) || !isActive()) {
      throw StateError('Decoder unavailable');
    }
  }

  /// Destination is a fresh file in the edit session's private workspace.
  Future<void> decode(File source, File destination) async {
    _guard();
    final root = await (await _tempProvider()).resolveSymbolicLinks();
    final random = Random.secure();
    final id = List.generate(16, (_) => random.nextInt(256)
      .toRadixString(16).padLeft(2, '0')).join();
    final path = '$root/maker_stars_video/$account/$id';
    final folder = Directory(path);
    if (await folder.exists() || await destination.exists()) {
      throw StateError('Destination exists');
    }
    await folder.create(recursive: true);
    if (await folder.resolveSymbolicLinks() != path) {
      throw StateError('Unexpected workspace');
    }
    try {
      final size = await source.length();
      if (size < 1 || size > 50 * 1024 * 1024) throw StateError('Invalid input size');
      final writer = await File('$path/audio.m4a').open(mode: FileMode.writeOnly);
      try {
        var count = 0;
        await for (final chunk in source.openRead()) {
          _guard();
          count += chunk.length;
          if (count > size) throw StateError('Input changed');
          await writer.writeFrom(chunk);
        }
        if (count != size) throw StateError('Input changed');
        await writer.flush();
      } finally { await writer.close(); }
      _guard();
      final result = await _channel.invokeMethod<String>('decode', {'account': account, 'job': id});
      _guard();
      final wav = File('$path/decoded.wav');
      if (result != 'decoded.wav' ||
          await FileSystemEntity.type(wav.path, followLinks: false) != FileSystemEntityType.file ||
          await wav.length() > 32 * 1024 * 1024 || await wav.length() < 44) {
        throw StateError('Invalid decoded file');
      }
      await wav.copy(destination.path);
      _guard();
    } finally {
      if (await folder.exists()) await folder.delete(recursive: true);
    }
  }
}
