import 'dart:typed_data';
import 'dart:io';
import 'package:maker_stars/features/studio/karaoke_mix.dart';
import 'package:maker_stars/features/studio/voice_draft_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maker_stars/features/studio/voice_mixer.dart';

Pcm16Audio pcm(List<int> values, {int rate = 8000}) =>
    Pcm16Audio(rate, Int16List.fromList(values));

void main() {
  test('karaoke render and local draft preserve both tracks and legacy drafts', () async {
    final dir = await Directory.systemTemp.createTemp('maker_stars_mix_test_');
    try {
      final backing = File('${dir.path}/backing.wav');
      final voice = File('${dir.path}/voice.wav');
      final destination = File('${dir.path}/mix.wav');
      await backing.writeAsBytes(pcm([1000, 1000], rate: 16000).encodeWav());
      await voice.writeAsBytes(pcm([2000, -2000], rate: 16000).encodeWav());
      final original = await voice.readAsBytes();
      final result = await renderKaraokeMix(backing: backing, voice: voice,
        destination: destination, backingGain: 0.5, voiceGain: 0.5,
        echoAmount: 0.5, voiceOffsetMs: 0, isActive: () => true);
      final mixed = Pcm16Audio.decodeWav(await result.readAsBytes());
      expect(mixed.samples[0], 1500);
      expect(mixed.samples[1], -500);
      expect(mixed.samples[2880], 500);
      expect(await voice.readAsBytes(), original);
      final store = VoiceDraftStore(
        userId: 'a0000000-0000-4000-8000-000000000001',
        isCurrentUser: () => true, rootProvider: () async => dir);
      final item = await store.save(result);
      final legacy = File('${dir.path}/old.m4a');
      await legacy.writeAsBytes([1, 2, 3]);
      final old = await store.save(legacy);
      expect((await store.list()).length, 2);
      expect((await store.fileFor(item.id)).path, endsWith('.wav'));
      expect(await (await store.fileFor(item.id)).readAsBytes(), await result.readAsBytes());
      expect((await store.fileFor(old.id)).path, endsWith('.m4a'));
      await store.delete(item.id);
      expect((await store.list()).single.id, old.id);
      await expectLater(renderKaraokeMix(backing: backing, voice: voice,
        destination: File('${dir.path}/blocked.wav'), backingGain: 1,
        voiceGain: 1, echoAmount: 0, voiceOffsetMs: 0,
        isActive: () => false), throwsStateError);
      expect(await File('${dir.path}/blocked.wav').exists(), isFalse);
    } finally {
      await dir.delete(recursive: true);
    }
  });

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
