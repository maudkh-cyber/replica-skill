import 'dart:io';

import 'package:flutter/foundation.dart';
import 'voice_mixer.dart';
import 'vocal_effects.dart';

const _maxWavBytes = Pcm16Audio.maxWavBytes;

Future<Uint8List> _readBounded(File file) async {
  final length = await file.length();
  if (length < 44 || length > _maxWavBytes) {
    throw const FormatException('Invalid WAV size');
  }
  // Bound the read even if the source changes size while being read.
  final reader = await file.open();
  try {
    final bytes = await reader.read(length);
    if (bytes.length != length || (await reader.read(1)).isNotEmpty) {
      throw const FormatException('Changed WAV file');
    }
    return bytes;
  } finally {
    await reader.close();
  }
}

Future<Uint8List> _mix(Map<String, Object> input) async => VoiceMixer.mix(
  backing: Pcm16Audio.decodeWav(await _readBounded(File(input['backing']! as String))),
  voice: Pcm16Audio.decodeWav(await _readBounded(File(input['voice']! as String))),
  backingGain: input['backingGain']! as double,
  voiceGain: input['voiceGain']! as double,
  echoAmount: input['echoAmount']! as double,
  voiceOffsetMs: input['voiceOffsetMs']! as int,
  effects: VocalEffects(reverb: input['reverb']! as double,
    clarity: input['clarity']! as double, compression: input['compression']! as double,
    noiseGate: input['noiseGate']! as double),
).encodeWav();

/// Renders a device-local rehearsal off the UI isolate; never edits the inputs.
/// The caller serializes native playback and recording and owns the temp folder.
Future<File> renderKaraokeMix({
  required File backing, required File voice, required File destination,
  required double backingGain, required double voiceGain,
  required double echoAmount, required int voiceOffsetMs,
  required bool Function() isActive,
  VocalEffects effects = VocalEffects.natural,
}) async {
  void guard() {
    if (!isActive()) throw StateError('Session ended');
  }
  guard();
  effects.validate();
  if (destination.absolute.path == backing.absolute.path ||
      destination.absolute.path == voice.absolute.path) {
    throw ArgumentError('Destination must differ from sources');
  }
  if (await destination.exists()) throw StateError('Destination already exists');
  guard();
  // Read and decode in the worker, rather than copying both WAV buffers
  // from the UI isolate before rendering.
  final bytes = await compute(_mix, <String, Object>{
    'backing': backing.absolute.path, 'voice': voice.absolute.path,
    'backingGain': backingGain, 'voiceGain': voiceGain,
    'echoAmount': echoAmount, 'voiceOffsetMs': voiceOffsetMs,
    'reverb': effects.reverb, 'clarity': effects.clarity,
    'compression': effects.compression, 'noiseGate': effects.noiseGate,
  });
  guard();
  final temporary = File('${destination.path}.part');
  try {
    await temporary.writeAsBytes(bytes, flush: true);
    guard();
    if (await destination.exists()) throw StateError('Destination already exists');
    guard();
    await temporary.rename(destination.path);
    guard();
    return destination;
  } finally {
    if (await temporary.exists()) await temporary.delete();
  }
}
