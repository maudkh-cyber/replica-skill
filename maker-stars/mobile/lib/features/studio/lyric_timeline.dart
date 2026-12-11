import 'dart:typed_data';
import 'dart:math' as math;
import 'voice_mixer.dart';

class LyricCue {
  const LyricCue(this.start, this.text);
  final Duration start;
  final String text;
}

/// Immutable timeline; active line is driven by actual player position.
class LyricTimeline {
  LyricTimeline(List<LyricCue> cues, this.duration)
      : cues = List.unmodifiable(cues) {
    if (duration <= Duration.zero || duration > const Duration(minutes: 5) ||
        cues.length > 1000) throw ArgumentError('Invalid timeline');
    var previous = -1;
    for (final cue in cues) {
      final time = cue.start.inMicroseconds;
      if (time <= previous || time >= duration.inMicroseconds ||
          cue.text.trim().isEmpty || cue.text.length > 500) {
        throw ArgumentError('Invalid lyric cue');
      }
      previous = time;
    }
  }

  final List<LyricCue> cues;
  final Duration duration;

  int activeIndex(Duration position) {
    if (position < Duration.zero || position >= duration) return -1;
    var lo = 0;
    var hi = cues.length;
    while (lo < hi) {
      final mid = (lo + hi) ~/ 2;
      if (cues[mid].start <= position) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo - 1;
  }
}

/// Original synthetic exercise, no third-party recording or lyrics.
/// Four bars at 100 BPM, repeated four times (38.4 seconds).
class RehearsalDemo {
  static const beatMs = 600;
  static const beats = 64;
  static const duration = Duration(milliseconds: beatMs * beats);

  static LyricTimeline timeline() => LyricTimeline(
    List.generate(16, (i) => LyricCue(
      Duration(milliseconds: i * beatMs * 4),
      const ['La la la — inspire', 'Chante à ton rythme',
        'Une note après l’autre', 'Laisse ta voix résonner'][i % 4])),
    duration,
  );

  static Uint8List buildWav() {
    const rate = 16000;
    const beat = rate * beatMs ~/ 1000;
    final samples = Int16List(beat * beats);
    const notes = [130.81, 164.81, 196.00, 164.81, 146.83, 174.61, 220.00, 174.61];
    for (var i = 0; i < samples.length; i++) {
      final b = i ~/ beat;
      final t = (i % beat) / rate;
      final envelope = math.min(1.0, t * 80) * math.exp(-t * 6);
      final note = notes[b % notes.length];
      final tone = math.sin(2 * math.pi * note * t) +
          0.3 * math.sin(4 * math.pi * note * t);
      samples[i] = (4500 * envelope * tone).round();
    }
    return Pcm16Audio(rate, samples).encodeWav();
  }
}
