import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:maker_stars/features/studio/vocal_effects.dart';
import 'package:maker_stars/features/studio/voice_mixer.dart';

void main() {
  const rate = 8000;
  test('neutral is sample-identical and returns an independent copy', () {
    final original = Int16List.fromList([-32768, 0, 1000, 32767]);
    final result = VocalProcessor.process(original, rate, VocalEffects.natural);
    expect(result, original);
    result[0] = 0;
    expect(original.first, -32768);
  });

  test('ambience adds delayed energy without changing source or duration', () {
    final input = Int16List(rate);
    input[0] = 10000;
    final result = VocalProcessor.process(input, rate, const VocalEffects(reverb: 1));
    expect(result.length, input.length);
    expect(result[232], greaterThan(0));
    expect(input[232], 0);
  });

  test('compressor reduces sustained loud signal', () {
    final input = Int16List.fromList(List.filled(rate, 22000));
    final result = VocalProcessor.process(input, rate, const VocalEffects(compression: 1));
    expect(result.last, lessThan(15000));
    expect(result.last, greaterThan(0));
  });

  test('soft gate attenuates quiet constant noise without changing input', () {
    final input = Int16List.fromList(List.filled(rate, 100));
    final result = VocalProcessor.process(input, rate, const VocalEffects(noiseGate: 1));
    expect(result.last.abs(), lessThan(30));
    expect(input.last, 100);
  });

  test('clarity changes high-frequency tone level', () {
    final input = Int16List.fromList(List.generate(rate,
      (i) => (3000 * math.sin(2 * math.pi * 3000 * i / rate)).round()));
    final result = VocalProcessor.process(input, rate, const VocalEffects(clarity: 0.8));
    int energy(Int16List samples) => samples.fold<int>(0, (a,b) => a + b*b);
    expect(energy(result), greaterThan(energy(input)));
  });

  test('effects keep mixed output bounded and do not process backing', () {
    final backing = Pcm16Audio(rate, Int16List.fromList(List.filled(rate, 32767)));
    final voice = Pcm16Audio(rate, Int16List.fromList(List.filled(rate, 32767)));
    final dry = VoiceMixer.mix(backing: backing, voice: voice, voiceGain: 0);
    final wet = VoiceMixer.mix(backing: backing, voice: voice, voiceGain: 0,
      effects: VocalEffects.spacious);
    expect(wet.samples, dry.samples);
    final loud = VoiceMixer.mix(backing: backing, voice: voice, backingGain: 1,
      voiceGain: 1, echoAmount: 1, effects: VocalEffects.studio);
    expect(loud.samples.every((x) => x.abs() <= 29000), isTrue);
    expect(voice.samples.first, 32767);
  });

  test('invalid settings fail before rendering', () {
    for (final effects in [
      const VocalEffects(reverb: -1), const VocalEffects(clarity: 2),
      const VocalEffects(compression: double.nan), const VocalEffects(noiseGate: 2),
    ]) {
      expect(() => VocalProcessor.process(Int16List(1), rate, effects), throwsArgumentError);
    }
  });
}
