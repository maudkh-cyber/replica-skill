import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'voice_mixer.dart';

const _maxWavBytes = 6 * 1024 * 1024;

Future<Uint8List> _readBounded(File file) async {
  final length = await file.length();
  if (length < 44 || length > _maxWavBytes) {
    throw const FormatException('Invalid WAV size');
  }
  final bytes = await file.readAsBytes();
  if (bytes.length != length) throw const FormatException('Changed WAV file');
  return bytes;
}

Uint8List _mix(Map<String, Object> input) => VoiceMixer.mix(
  backing: Pcm16Audio.decodeWav(input['backing']! as Uint8List),
  voice: Pcm16Audio.decodeWav(input['voice']! as Uint8List),
  backingGain: input['backingGain']! as double,
  voiceGain: input['voiceGain']! as double,
  echoAmount: input['echoAmount']! as double,
  voiceOffsetMs: input['voiceOffsetMs']! as int,
).encodeWav();

/// Renders a device-local rehearsal off the UI isolate; never edits the inputs.
/// The caller serializes native playback and recording and owns the temp folder.
Future<File> renderKaraokeMix({
  required File backing, required File voice, required File destination,
  required double backingGain, required double voiceGain,
  required double echoAmount, required int voiceOffsetMs,
  required bool Function() isActive,
}) async {
  void guard() {
    if (!isActive()) throw StateError('Session ended');
  }
  guard();
  if (destination.absolute.path == backing.absolute.path ||
      destination.absolute.path == voice.absolute.path) {
    throw ArgumentError('Destination must differ from sources');
  }
  final backingBytes = await _readBounded(backing);
  final voiceBytes = await _readBounded(voice);
  guard();
  final bytes = await compute(_mix, <String, Object>{
    'backing': backingBytes, 'voice': voiceBytes,
    'backingGain': backingGain, 'voiceGain': voiceGain,
    'echoAmount': echoAmount, 'voiceOffsetMs': voiceOffsetMs,
  });
  guard();
  final temporary = File('${destination.path}.part');
  try {
    await temporary.writeAsBytes(bytes, flush: true);
    guard();
    await temporary.rename(destination.path);
    guard();
    return destination;
  } finally {
    if (await temporary.exists()) await temporary.delete();
  }
}
