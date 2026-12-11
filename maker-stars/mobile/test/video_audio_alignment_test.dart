import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:maker_stars/features/studio/voice_mixer.dart';
import 'package:maker_stars/features/studio/video_audio_alignment.dart';

void main() {
  Pcm16Audio pcm(List<int> samples) => Pcm16Audio(8000, Int16List.fromList(samples));

  test('positive delay adds silence and retains exact timeline length', () {
    final original = pcm([100, 200]);
    final output = alignAudioToVideo(audio: original,
      videoDuration: const Duration(milliseconds: 2), offsetMs: 1);
    expect(output.frameCount, 16);
    expect(output.samples.sublist(0, 8), List.filled(8, 0));
    expect(output.samples.sublist(8, 10), [100, 200]);
    expect(original.samples, [100, 200]);
  });

  test('negative offset requires explicit trimming permission', () {
    final audio = pcm([...List.filled(8, 1), 200, 300]);
    expect(() => alignAudioToVideo(audio: audio,
      videoDuration: const Duration(milliseconds: 2), offsetMs: -1),
      throwsStateError);
    final output = alignAudioToVideo(audio: audio,
      videoDuration: const Duration(milliseconds: 2), offsetMs: -1, allowTrim: true);
    expect(output.samples.take(2), [200, 300]);
  });

  test('short timeline cannot silently discard audio', () {
    final audio = pcm(List.filled(16, 10));
    expect(() => alignAudioToVideo(audio: audio,
      videoDuration: const Duration(milliseconds: 1)), throwsStateError);
  });

  test('invalid duration and offset rejected', () {
    final audio = pcm([1]);
    expect(() => alignAudioToVideo(audio: audio,
      videoDuration: Duration.zero), throwsArgumentError);
    expect(() => alignAudioToVideo(audio: audio,
      videoDuration: const Duration(minutes: 6)), throwsArgumentError);
    expect(() => alignAudioToVideo(audio: audio,
      videoDuration: const Duration(seconds: 1), offsetMs: 501), throwsArgumentError);
  });
}
