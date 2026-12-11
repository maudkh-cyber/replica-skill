import 'dart:math' as math;
import 'dart:typed_data';

/// Offline vocal effects, not a medical or professional noise restoration tool.
/// All controls are neutral at zero (clarity may also be negative).
class VocalEffects {
  const VocalEffects({this.reverb = 0, this.clarity = 0,
    this.compression = 0, this.noiseGate = 0});

  final double reverb;
  final double clarity;
  final double compression;
  final double noiseGate;

  static const natural = VocalEffects();
  static const warm = VocalEffects(reverb: 0.18, clarity: -0.15, compression: 0.25);
  static const studio = VocalEffects(reverb: 0.12, clarity: 0.22,
    compression: 0.45, noiseGate: 0.1);
  static const spacious = VocalEffects(reverb: 0.5, clarity: 0.1, compression: 0.2);

  bool get neutral => reverb == 0 && clarity == 0 &&
      compression == 0 && noiseGate == 0;

  void validate() {
    for (final value in [reverb, compression, noiseGate]) {
      if (!value.isFinite || value < 0 || value > 1) {
        throw ArgumentError('Invalid effect amount');
      }
    }
    if (!clarity.isFinite || clarity < -1 || clarity > 1) {
      throw ArgumentError('Invalid clarity');
    }
  }
}

/// One-pole tonal shaping, envelope compressor, soft downward expander
/// and short multi-tap ambience. Bounded scratch memory, no feedback loop.
/// Preserves frame count; ambience tail is deliberately truncated.
class VocalProcessor {
  static Int16List process(Int16List input, int rate, VocalEffects effects) {
    effects.validate();
    if (rate < 8000 || rate > 48000 || input.isEmpty ||
        input.length > rate * 300) throw ArgumentError('Invalid PCM');
    if (effects.neutral) return Int16List.fromList(input);
    final output = Int16List(input.length);
    final delays = [29, 47, 71, 113, 149]
        .map((ms) => (rate * ms / 1000).round()).toList();
    const weights = [0.26, 0.19, 0.13, 0.09, 0.06];
    final ring = Float64List(delays.last + 1);
    final tonalAlpha = 1 - math.exp(-2 * math.pi * 1400 / rate);
    final attack = math.exp(-1 / (0.008 * rate));
    final release = math.exp(-1 / (0.12 * rate));
    final gainSmoothing = math.exp(-1 / (0.015 * rate));
    final gateThreshold = 0.002 + 0.018 * effects.noiseGate;
    const compressorThreshold = 0.18;
    final ratio = 1 + 5 * effects.compression;
    var low = 0.0;
    var envelope = 0.0;
    var gateGain = 1.0;
    var compressionGain = 1.0;

    for (var i = 0; i < input.length; i++) {
      final dry = input[i] / 32768.0;
      final magnitude = dry.abs();
      final coefficient = magnitude > envelope ? attack : release;
      envelope = coefficient * envelope + (1 - coefficient) * magnitude;
      final gateTarget = effects.noiseGate == 0 ? 1.0 :
          1 - effects.noiseGate * (1 - (envelope / gateThreshold).clamp(0.0, 1.0));
      gateGain = gainSmoothing * gateGain + (1 - gainSmoothing) * gateTarget;
      final gated = dry * gateGain;
      low += tonalAlpha * (gated - low);
      final shaped = gated + effects.clarity * 0.65 * (gated - low);
      final level = envelope * gateGain;
      final target = effects.compression == 0 || level <= compressorThreshold
          ? 1.0 : (compressorThreshold *
              math.pow(level / compressorThreshold, 1 / ratio)) / level;
      compressionGain = gainSmoothing * compressionGain +
          (1 - gainSmoothing) * target;
      final vocal = shaped * compressionGain;
      var ambience = 0.0;
      for (var j = 0; j < delays.length; j++) {
        if (i >= delays[j]) {
          ambience += ring[(i - delays[j]) % ring.length] * weights[j];
        }
      }
      ring[i % ring.length] = vocal;
      final mixed = vocal * (1 - 0.2 * effects.reverb) + ambience * effects.reverb;
      // Smooth peak protection above 0.8 full scale, continuous at threshold.
      final absolute = mixed.abs();
      final safe = absolute <= 0.8 ? mixed : mixed.sign *
          (0.8 + 0.2 * (1 - math.exp(-(absolute - 0.8) / 0.2)));
      output[i] = (safe * 32768).round().clamp(-32768, 32767).toInt();
    }
    return output;
  }
}
