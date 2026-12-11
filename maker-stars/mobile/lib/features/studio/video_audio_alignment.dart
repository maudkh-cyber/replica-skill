import 'dart:typed_data';
import 'voice_mixer.dart';

/// Explicit offline alignment to the measured video timeline.
/// Positive offsets delay audio; negative offsets advance it.
/// Only silence is added. Trimming audible material requires caller approval.
/// This does not estimate microphone latency or compensate clock drift.
Pcm16Audio alignAudioToVideo({
  required Pcm16Audio audio,
  required Duration videoDuration,
  int offsetMs = 0,
  bool allowTrim = false,
}) {
  final us = videoDuration.inMicroseconds;
  if (us <= 0 || us > Pcm16Audio.maxDurationSeconds * 1000000 ||
      offsetMs < -500 || offsetMs > 500) {
    throw ArgumentError('Invalid alignment');
  }
  final rate = audio.sampleRate;
  final frames = (us * rate / 1000000).round();
  if (frames < 1) throw ArgumentError('Empty video timeline');
  final shift = (offsetMs * rate / 1000).round();
  final start = shift < 0 ? -shift : 0;
  final end = frames - shift;
  if (start >= audio.frameCount || end <= start) {
    throw ArgumentError('No overlapping audio');
  }
  if (!allowTrim && (start > 0 || end < audio.frameCount)) {
    throw StateError('Audio trim requires approval');
  }
  final samples = audio.samples;
  final result = Int16List(frames);
  final stop = end < samples.length ? end : samples.length;
  result.setRange(start + shift, stop + shift, samples, start);
  return Pcm16Audio(rate, result);
}
