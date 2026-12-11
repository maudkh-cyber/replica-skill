import 'package:flutter_test/flutter_test.dart';
import 'package:maker_stars/features/studio/lyric_timeline.dart';
import 'package:maker_stars/features/studio/voice_mixer.dart';

void main() {
  test('lyric cues follow playback and backward seeking', () {
    final timeline = LyricTimeline([
      const LyricCue(Duration(seconds: 1), 'First'),
      const LyricCue(Duration(seconds: 3), 'Second'),
    ], const Duration(seconds: 5));
    expect(timeline.activeIndex(Duration.zero), -1);
    expect(timeline.activeIndex(const Duration(seconds: 1)), 0);
    expect(timeline.activeIndex(const Duration(milliseconds: 2999)), 0);
    expect(timeline.activeIndex(const Duration(seconds: 3)), 1);
    expect(timeline.activeIndex(const Duration(seconds: 2)), 0);
    expect(timeline.activeIndex(const Duration(seconds: 5)), -1);
  });

  test('reject duplicate, negative and out-of-range cues', () {
    for (final cues in [
      [const LyricCue(Duration.zero, 'A'), const LyricCue(Duration.zero, 'B')],
      [const LyricCue(Duration(milliseconds: -1), 'A')],
      [const LyricCue(Duration(seconds: 5), 'A')],
    ]) {
      expect(() => LyricTimeline(cues, const Duration(seconds: 5)), throwsArgumentError);
    }
  });

  test('original rehearsal audio and lyrics use identical timeline duration', () {
    final audio = Pcm16Audio.decodeWav(RehearsalDemo.buildWav());
    final timeline = RehearsalDemo.timeline();
    expect(audio.sampleRate, 16000);
    expect(audio.frameCount * 1000000 ~/ audio.sampleRate, timeline.duration.inMicroseconds);
    expect(timeline.cues.length, 16);
    expect(audio.samples.any((sample) => sample != 0), isTrue);
    expect(timeline.activeIndex(const Duration(milliseconds: 2400)), 1);
  });
}
