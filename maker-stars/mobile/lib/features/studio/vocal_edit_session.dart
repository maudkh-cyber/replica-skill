import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import '../library/personal_mix_library.dart';
import 'voice_mixer.dart';
import 'vocal_effects.dart';

/// Render an owned draft without modifying it. M4A requires an injected decoder.
class VocalEditSession {
  VocalEditSession(this.library, this.draftId,
      {Future<Directory> Function()? tempProvider, this.decodeM4a})
      : _tempProvider = tempProvider ?? getTemporaryDirectory;
  final PersonalMixLibrary library;
  final String draftId;
  final Future<void> Function(File, File)? decodeM4a;
  final Future<Directory> Function() _tempProvider;
  Directory? _workspace;
  File? _preview;
  bool _closed = false;
  bool _busy = false;

  void _guard() {
    if (_closed || !library.drafts.isCurrentUser()) throw StateError('Session ended');
  }

  Future<File> original() async {
    _guard();
    final file = await library.drafts.fileFor(draftId);
    _guard();
    if (!file.path.toLowerCase().endsWith('.wav') &&
        !(decodeM4a != null && file.path.toLowerCase().endsWith('.m4a'))) {
      throw const FormatException('WAV original required');
    }
    return file;
  }

  static Future<Uint8List> _read(File file) async {
    final length = await file.length();
    if (length < 44 || length > Pcm16Audio.maxWavBytes) {
      throw const FormatException('Invalid WAV size');
    }
    final reader = await file.open();
    try {
      final bytes = await reader.read(length);
      if (bytes.length != length || (await reader.read(1)).isNotEmpty) {
        throw const FormatException('Changed WAV file');
      }
      return bytes;
    } finally { await reader.close(); }
  }

  static Future<Uint8List> _render(Map<String, Object> input) async {
    final source = Pcm16Audio.decodeWav(await _read(File(input['path']! as String)));
    final effects = VocalEffects(
      reverb: input['reverb']! as double, clarity: input['clarity']! as double,
      compression: input['compression']! as double, noiseGate: input['noiseGate']! as double);
    final processed = VocalProcessor.process(source.samples, source.sampleRate, effects);
    return Pcm16Audio(source.sampleRate, processed).encodeWav();
  }

  Future<File> render(VocalEffects effects) async {
    _guard();
    if (_busy) throw StateError('Edit busy');
    effects.validate();
    _busy = true;
    _preview = null;
    try {
      var source = await original();
      if (source.path.toLowerCase().endsWith('.m4a')) {
        final root = await _tempProvider();
        _workspace ??= await root.createTemp('ms_vocal_edit_');
        _guard();
        final decoded = File(_workspace!.path + '/decoded.wav');
        if (await decoded.exists()) await decoded.delete();
        await decodeM4a!(source, decoded);
        _guard();
        source = decoded;
      }
      final bytes = await compute(_render, <String,Object>{
        'path': source.path, 'reverb': effects.reverb, 'clarity': effects.clarity,
        'compression': effects.compression, 'noiseGate': effects.noiseGate,
      });
      _guard();
      final root = await _tempProvider();
      _workspace ??= await root.createTemp('ms_vocal_edit_');
      _guard();
      final file = File(_workspace!.path + '/preview.wav');
      await file.writeAsBytes(bytes, flush: true);
      _guard();
      _preview = file;
      return file;
    } finally { _busy = false; }
  }

  Future<String> save() async {
    _guard();
    final file = _preview;
    if (_busy || file == null) throw StateError('Render first');
    _busy = true;
    try {
      final bytes = await _read(file);
      _guard();
      final random = Random.secure();
      final id = 'fx-' + DateTime.now().millisecondsSinceEpoch.toString() + '-' +
        List.generate(8, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
      await library.saveMix(draftId: draftId, versionId: id, wav: bytes);
      _guard();
      return id;
    } finally { _busy = false; }
  }

  /// Caller waits for pending render/save and disposes playback before cleanup.
  Future<void> close() async {
    _closed = true;
    if (_busy) throw StateError('Wait for pending edit');
    final dir = _workspace;
    if (dir != null && await dir.exists()) await dir.delete(recursive: true);
    _workspace = null;
    _preview = null;
  }
}
