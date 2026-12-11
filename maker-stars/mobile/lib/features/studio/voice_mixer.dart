import 'dart:math' as math;
import 'dart:typed_data';
import 'vocal_effects.dart';

/// Bounded, mono PCM16 audio. The mixer intentionally rejects compressed
/// formats and mismatched sample rates rather than silently resampling.
class Pcm16Audio {
  // Match the existing five-minute recording cap. Keep a separate byte cap
  // for WAV containers, including metadata and chunk padding.
  static const maxDurationSeconds = 300;
  static const maxWavBytes = 32 * 1024 * 1024;

  Pcm16Audio(this.sampleRate, Int16List samples)
      : _samples = Int16List.fromList(samples) {
    if (sampleRate < 8000 || sampleRate > 48000 ||
        _samples.isEmpty || _samples.length > sampleRate * maxDurationSeconds) {
      throw const FormatException('Unsupported audio duration or sample rate');
    }
  }

  final int sampleRate;
  final Int16List _samples;
  int get frameCount => _samples.length;
  Int16List get samples => Int16List.fromList(_samples);

  /// Read PCM16 mono WAV, respecting chunk padding and boundaries.
  factory Pcm16Audio.decodeWav(Uint8List bytes) {
    if (bytes.length < 44 || bytes.length > maxWavBytes) {
      throw const FormatException('Invalid WAV size');
    }
    final view = ByteData.sublistView(bytes);
    String tag(int start) => String.fromCharCodes(bytes.sublist(start, start + 4));
    if (tag(0) != 'RIFF' || tag(8) != 'WAVE' ||
        view.getUint32(4, Endian.little) + 8 != bytes.length) {
      throw const FormatException('Invalid WAV header');
    }
    int? rate;
    int? dataOffset;
    int? dataSize;
    var cursor = 12;
    while (cursor + 8 <= bytes.length) {
      final name = tag(cursor);
      final size = view.getUint32(cursor + 4, Endian.little);
      final start = cursor + 8;
      final end = start + size;
      final next = end + (size.isOdd ? 1 : 0);
      if (next > bytes.length) throw const FormatException('Truncated WAV chunk');
      if (name == 'fmt ') {
        if (rate != null || size < 16 ||
            view.getUint16(start, Endian.little) != 1 ||
            view.getUint16(start + 2, Endian.little) != 1 ||
            view.getUint16(start + 12, Endian.little) != 2 ||
            view.getUint16(start + 14, Endian.little) != 16) {
          throw const FormatException('Expected mono PCM16 WAV');
        }
        rate = view.getUint32(start + 4, Endian.little);
        if (rate < 8000 || rate > 48000 ||
            view.getUint32(start + 8, Endian.little) != rate * 2) {
          throw const FormatException('Unsupported sample rate');
        }
      } else if (name == 'data') {
        if (dataOffset != null || size.isOdd || size == 0) {
          throw const FormatException('Invalid audio data');
        }
        dataOffset = start;
        dataSize = size;
      }
      cursor = next;
    }
    if (cursor != bytes.length || rate == null || dataOffset == null ||
        dataSize == null || dataSize ~/ 2 > rate * maxDurationSeconds) {
      throw const FormatException('Missing or oversized audio data');
    }
    final samples = Int16List(dataSize ~/ 2);
    for (var i = 0; i < samples.length; i++) {
      samples[i] = view.getInt16(dataOffset + i * 2, Endian.little);
    }
    return Pcm16Audio(rate, samples);
  }

  Uint8List encodeWav() {
    final byteCount = frameCount * 2;
    final bytes = Uint8List(44 + byteCount);
    final view = ByteData.sublistView(bytes);
    void tag(int offset, String value) =>
        bytes.setRange(offset, offset + 4, value.codeUnits);
    tag(0, 'RIFF');
    view.setUint32(4, 36 + byteCount, Endian.little);
    tag(8, 'WAVE');
    tag(12, 'fmt ');
    view.setUint32(16, 16, Endian.little);
    view.setUint16(20, 1, Endian.little);
    view.setUint16(22, 1, Endian.little);
    view.setUint32(24, sampleRate, Endian.little);
    view.setUint32(28, sampleRate * 2, Endian.little);
    view.setUint16(32, 2, Endian.little);
    view.setUint16(34, 16, Endian.little);
    tag(36, 'data');
    view.setUint32(40, byteCount, Endian.little);
    for (var i = 0; i < frameCount; i++) {
      view.setInt16(44 + i * 2, _samples[i], Endian.little);
    }
    return bytes;
  }
}

/// An offline mix, with independent gains, voice timing correction and a
/// single-tap vocal echo. No automatic pitch correction or real-time monitoring.
class VoiceMixer {
  static Pcm16Audio mix({
    required Pcm16Audio backing,
    required Pcm16Audio voice,
    double backingGain = 0.6,
    double voiceGain = 0.8,
    int voiceOffsetMs = 0,
    double echoAmount = 0,
    int echoDelayMs = 180,
    VocalEffects effects = VocalEffects.natural,
  }) {
    if (backing.sampleRate != voice.sampleRate) {
      throw ArgumentError('Sample rates must match');
    }
    for (final gain in [backingGain, voiceGain, echoAmount]) {
      if (!gain.isFinite || gain < 0 || gain > 1) {
        throw ArgumentError('Gain must be finite and between 0 and 1');
      }
    }
    if (voiceOffsetMs.abs() > 500 || echoDelayMs < 40 || echoDelayMs > 400) {
      throw ArgumentError('Audio offset or delay out of bounds');
    }
    effects.validate();
    final rate = backing.sampleRate;
    final vocal = effects.neutral ? voice._samples :
        VocalProcessor.process(voice._samples, rate, effects);
    final shift = (rate * voiceOffsetMs / 1000).round();
    final delay = (rate * echoDelayMs / 1000).round();
    // Positive offset delays the voice. Negative offset advances it.
    // At the five-minute boundary any offset/echo tail is clipped, not the backing track.
    final frames = math.min(rate * Pcm16Audio.maxDurationSeconds,
        math.max(backing.frameCount,
          voice.frameCount + shift + (echoAmount > 0 ? delay : 0)));
    double sample(Pcm16Audio audio, int i) =>
        i >= 0 && i < audio.frameCount ? audio._samples[i].toDouble() : 0;
    double vocalSample(int i) => i >= 0 && i < vocal.length ? vocal[i].toDouble() : 0;
    double mixedSample(int i) => backingGain * sample(backing, i) +
        voiceGain * (vocalSample(i - shift) +
          echoAmount * vocalSample(i - shift - delay));
    // Two passes avoid the former full-length Float64List (up to 115 MB
    // for a five-minute track at 48 kHz). Both passes use the same samples.
    var peak = 0.0;
    for (var i = 0; i < frames; i++) {
      peak = math.max(peak, mixedSample(i).abs());
    }
    final scale = peak > 29000 ? 29000 / peak : 1.0;
    final result = Int16List(frames);
    for (var i = 0; i < frames; i++) {
      result[i] = (mixedSample(i) * scale).round().clamp(-32768, 32767).toInt();
    }
    return Pcm16Audio(rate, result);
  }
}
