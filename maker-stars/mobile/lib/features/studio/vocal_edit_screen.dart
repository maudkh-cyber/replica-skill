// ignore: deprecated_member_use
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'vocal_edit_session.dart';
import 'vocal_effects.dart';

class VocalEditScreen extends StatefulWidget {
  const VocalEditScreen({super.key, required this.session, required this.onBack});
  final VocalEditSession session;
  final VoidCallback onBack;
  @override
  State<VocalEditScreen> createState() => _VocalEditScreenState();
}

class _VocalEditScreenState extends State<VocalEditScreen> with WidgetsBindingObserver {
  final _player = AudioPlayer();
  VocalEffects _effects = VocalEffects.studio;
  bool _busy = false;
  bool _closed = false;
  bool _rendered = false;
  bool _saved = false;
  String? _message;
  String? _previewPath;
  Future<void> _pending = Future<void>.value();
  bool get _active => mounted && !_closed && widget.session.library.drafts.isCurrentUser();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  void _run(Future<void> Function() task) {
    if (!_active || _busy) return;
    setState(() { _busy = true; _message = null; });
    _pending = _execute(task);
  }

  Future<void> _execute(Future<void> Function() task) async {
    try { await task(); }
    catch (_) {
      if (_active) setState(() => _message = 'Opération impossible. Vérifie le format de la prise et réessaie.');
    } finally {
      if (_active) setState(() => _busy = false);
    }
  }

  void _change(VocalEffects effects) {
    if (!_active || _busy) return;
    _run(() async {
      await _player.stop();
      if (_active) setState(() {
        _effects = effects; _rendered = false; _saved = false; _previewPath = null;
      });
    });
  }

  Future<void> _render() async {
    await _player.stop();
    if (!_active) return;
    setState(() { _rendered = false; _saved = false; _previewPath = null; });
    final file = await widget.session.render(_effects);
    if (_active) setState(() { _previewPath = file.path; _rendered = true; });
  }

  Future<void> _listen(bool processed) async {
    await _player.stop();
    if (!_active) return;
    final path = processed ? _previewPath : (await widget.session.original()).path;
    if (path == null || !_active) return;
    await _player.setFilePath(path);
    if (!_active) return;
    // Do not await playback completion: the pause button stays available.
    unawaited(_player.play().catchError((Object _) {
      if (_active) setState(() => _message = 'Lecture impossible.');
    }));
  }

  Future<void> _save() async {
    await _player.stop();
    if (!_active || !_rendered || _saved) return;
    await widget.session.save();
    if (_active) setState(() { _saved = true; _message = 'Montage enregistré. Original conservé.'; });
  }

  void _close() {
    if (_closed) return;
    _closed = true;
    unawaited(_cleanup());
  }

  Future<void> _cleanup() async {
    try { await _player.stop(); } catch (_) {}
    await _pending;
    try { await _player.dispose(); } catch (_) {}
    try { await widget.session.close(); } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _close();
      if (mounted) setState(() {});
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _close();
    super.dispose();
  }

  Widget _slider(String label, double value, ValueChanged<double> change, {double min = 0}) =>
    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label + ' : ' + (value * 100).round().toString() + '%'),
      Slider(value: value, min: min, max: 1, divisions: min < 0 ? 40 : 20,
        onChanged: _busy ? null : change),
    ]);

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(leading: BackButton(onPressed: widget.onBack),
      title: const Text('Effets vocaux — essai')),
    body: SafeArea(child: ListView(padding: const EdgeInsets.all(16), children: [
      const Text('Montage vocal local. La prise originale est conservée.'),
      if (!_active) const Text('Session terminée. Retourne à Mes chansons.')
      else ...[
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final preset in [
            ('Naturel', VocalEffects.natural), ('Chaleur', VocalEffects.warm),
            ('Studio', VocalEffects.studio), ('Grande scène', VocalEffects.spacious),
          ])
            OutlinedButton(onPressed: _busy ? null : () => _change(preset.$2),
              child: Text(preset.$1)),
        ]),
        _slider('Réverbération', _effects.reverb, (v) => _change(VocalEffects(
          reverb: v, clarity: _effects.clarity, compression: _effects.compression, noiseGate: _effects.noiseGate))),
        _slider('Clarté', _effects.clarity, (v) => _change(VocalEffects(
          reverb: _effects.reverb, clarity: v, compression: _effects.compression, noiseGate: _effects.noiseGate)), min: -1),
        _slider('Compression', _effects.compression, (v) => _change(VocalEffects(
          reverb: _effects.reverb, clarity: _effects.clarity, compression: v, noiseGate: _effects.noiseGate))),
        _slider('Atténuation des bruits faibles', _effects.noiseGate, (v) => _change(VocalEffects(
          reverb: _effects.reverb, clarity: _effects.clarity, compression: _effects.compression, noiseGate: v))),
        if (_busy) const LinearProgressIndicator(),
        if (_message != null) Text(_message!),
        FilledButton(onPressed: _busy ? null : () => _run(_render),
          child: const Text('Préparer le montage')),
        OutlinedButton(onPressed: _busy ? null : () => _run(() => _listen(false)),
          child: const Text('Écouter avant')),
        OutlinedButton(onPressed: _busy || !_rendered ? null : () => _run(() => _listen(true)),
          child: const Text('Écouter après')),
        OutlinedButton(onPressed: _busy ? null : () => _run(_player.pause),
          child: const Text('Pause')),
        FilledButton.icon(onPressed: _busy || !_rendered || _saved ? null : () => _run(_save),
          icon: const Icon(Icons.save_outlined),
          label: const Text('Conserver une nouvelle version')),
      ],
    ])),
  );
}
