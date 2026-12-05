import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:maker_stars/features/studio/voice_mixer.dart';

Pcm16Audio pcm(List<int> values, {int rate = 8000}) =>
    Pcm16Audio(rate, Int16List.fromList(values));

void main() {
  test('WAV round trip preserves signed samples and sample rate', () {
    final audio = pcm([-32768, -1, 0, 1, 32767]);
    final decoded = Pcm16Audio.decodeWav(audio.encodeWav());
    expect(decoded.sampleRate, 8000);
    expect(decoded.samples, audio.samples);
  });

  test('invalid WAV and stereo are rejected', () {
    expect(() => Pcm16Audio.decodeWav(Uint8List(20)), throwsFormatException);
    final bytes = pcm([1, 2]).encodeWav();
    ByteData.sublistView(bytes).setUint16(22, 2, Endian.little);
    expect(() => Pcm16Audio.decodeWav(bytes), throwsFormatException);
  });

  test('independent levels preserve expected relative contribution', () {
    final result = VoiceMixer.mix(
      backing: pcm([1000, 2000, 3000]),
      voice: pcm([4000, -4000, 0]),
      backingGain: 0.5,
      voiceGain: 0.25,
    );
    expect(result.samples, [1500, 0, 1500]);
  });

  test('positive and negative voice offsets move samples in time', () {
    final backing = pcm(List.filled(20, 0));
    final delayed = VoiceMixer.mix(backing: backing, voice: pcm([1000]),
      voiceGain: 1, voiceOffsetMs: 1);
    expect(delayed.samples[8], 1000);
    expect(delayed.samples[0], 0);
    final advanced = VoiceMixer.mix(backing: backing,
      voice: pcm([...List.filled(8, 0), 1000]),
      voiceGain: 1, voiceOffsetMs: -1);
    expect(advanced.samples[0], 1000);
  });

  test('vocal echo adds a delayed tap without changing the source', () {
    final voice = pcm([2000]);
    final mixed = VoiceMixer.mix(backing: pcm([0]), voice: voice,
      voiceGain: 1, echoAmount: 0.5, echoDelayMs: 40);
    expect(mixed.samples[0], 2000);
    expect(mixed.samples[320], 1000);
    expect(voice.samples, [2000]);
  });

  test('loud mix keeps headroom', () {
    final mixed = VoiceMixer.mix(backing: pcm([32767, -32768]),
      voice: pcm([32767, -32768]), backingGain: 1, voiceGain: 1);
    expect(mixed.samples[0], closeTo(29000, 1));
    expect(mixed.samples[1], -29000);
  });

  test('rejects invalid gain, rate mismatch and out-of-range timing', () {
    final a = pcm([1]);
    expect(() => VoiceMixer.mix(backing: a, voice: a,
      voiceGain: double.nan), throwsArgumentError);
    expect(() => VoiceMixer.mix(backing: a, voice: pcm([1], rate: 16000)),
      throwsArgumentError);
    expect(() => VoiceMixer.mix(backing: a, voice: a,
      voiceOffsetMs: 501), throwsArgumentError);
  });
}
