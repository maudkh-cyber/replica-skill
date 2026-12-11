import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:maker_stars/features/studio/voice_mixer.dart';
import 'package:maker_stars/features/studio/karaoke_mix.dart';

void main() {
  const rate = 8000;
  test('five-minute WAV round trip preserves final sample', () {
    final samples = Int16List(rate * 300);
    samples[samples.length - 1] = 1234;
    final audio = Pcm16Audio.decodeWav(Pcm16Audio(rate, samples).encodeWav());
    expect(audio.frameCount, rate * 300);
    expect(audio.samples.last, 1234);
  });

  test('mix beyond old 60-second limit preserves end of song', () {
    final samples = Int16List(rate * 61);
    samples[samples.length - 1] = 2000;
    final output = VoiceMixer.mix(
      backing: Pcm16Audio(rate, Int16List(samples.length)),
      voice: Pcm16Audio(rate, samples),
      backingGain: 0, voiceGain: 1,
    );
    expect(output.frameCount, samples.length);
    expect(output.samples.last, 2000);
  });

  test('duration beyond five minutes is rejected', () {
    expect(() => Pcm16Audio(rate, Int16List(rate * 300 + 1)),
      throwsFormatException);
  });

  test('long render accepts WAV above old 6 MiB limit and preserves inputs', () async {
    final dir = await Directory.systemTemp.createTemp('ms_long_render');
    try {
      const highRate = 48000;
      final samples = Int16List(highRate * 70);
      samples[samples.length - 1] = 1000;
      final voice = File('${dir.path}/voice.wav');
      final backing = File('${dir.path}/backing.wav');
      final destination = File('${dir.path}/mix.wav');
      await voice.writeAsBytes(Pcm16Audio(highRate, samples).encodeWav());
      await backing.writeAsBytes(Pcm16Audio(highRate, Int16List(1)).encodeWav());
      final length = await voice.length();
      expect(length, greaterThan(6 * 1024 * 1024));
      final result = await renderKaraokeMix(backing: backing, voice: voice,
        destination: destination, backingGain: 0, voiceGain: 1,
        echoAmount: 0, voiceOffsetMs: 0, isActive: () => true);
      expect(Pcm16Audio.decodeWav(await result.readAsBytes()).samples.last, 1000);
      expect(await voice.length(), length);
      await expectLater(renderKaraokeMix(backing: backing, voice: voice,
        destination: destination, backingGain: 0, voiceGain: 0,
        echoAmount: 0, voiceOffsetMs: 0, isActive: () => true), throwsStateError);
      expect(Pcm16Audio.decodeWav(await result.readAsBytes()).samples.last, 1000);
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
