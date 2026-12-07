// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'dart:async';
import 'dart:io';
import 'package:record/record.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'voice_draft_store.dart';
import '../../maker_stars_theme.dart';

enum _TakeState { idle, recording, paused, ready }

/// Private, temporary, voice-only rehearsal. No upload or background recording.
/// Explicit saves create a private device-local draft.
class StudioScreen extends StatefulWidget {
  const StudioScreen({super.key, required this.onBack, required this.store});
  final VoidCallback onBack;
  final VoiceDraftStore store;

  @override
  State<StudioScreen> createState() => _StudioScreenState();
}

class _StudioScreenState extends State<StudioScreen>
    with WidgetsBindingObserver {
  final _recorder = AudioRecorder();
  final _player = AudioPlayer();
  _TakeState _state = _TakeState.idle;
  Directory? _directory;
  String? _path;
  Timer? _limit;
  Timer? _clock;
  final _elapsed = Stopwatch();
  Future<void> _pending = Future<void>.value();
  bool _busy = false;
  bool _closed = false;
  bool _saved = false;
  bool _requestingPermission = false;
  bool _permissionConfirmed = false;
  bool _awaitingForeground = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _awaitingForeground = false;
      if (mounted && !_closed) setState(() {});
      return;
    }
    // A permission-only operation has no active recording. The native
    // permission result may arrive before Android resumes Flutter.
    if (state != AppLifecycleState.detached &&
        (_requestingPermission || _awaitingForeground)) {
      return;
    }
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached ||
        state == AppLifecycleState.inactive) {
      _close();
      if (mounted) setState(() {});
    }
  }

  void _run(Future<void> Function() action) {
    if (_busy || _closed) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    _pending = _execute(action);
  }

  Future<void> _execute(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      if (mounted && !_closed) {
        _error = 'Opération audio interrompue. Retourne à l’accueil puis réessaie.';
        _close();
        setState(() {});
      }
    } finally {
      if (mounted && !_closed) setState(() => _busy = false);
    }
  }

  Future<void> _start() async {
    if (_state != _TakeState.idle ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    final previouslyConfirmed = _permissionConfirmed;
    _requestingPermission = true;
    bool allowed;
    try {
      allowed = await _recorder.hasPermission();
    } finally {
      _requestingPermission = false;
    }
    if (_closed || !widget.store.isCurrentUser()) return;
    _awaitingForeground = WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed;
    _permissionConfirmed = allowed;
    if (!allowed) {
      setState(() => _error = 'Autorise le microphone dans les réglages pour enregistrer.');
      return;
    }
    // Never start recording automatically after a permission dialog.
    if (!previouslyConfirmed || _awaitingForeground) {
      setState(() => _error = 'Microphone autorisé. Appuie sur Enregistrer ma voix pour commencer.');
      return;
    }
    final root = await getTemporaryDirectory();
    _directory = await root.createTemp('maker_stars_take_');
    _path = '${_directory!.path}/voice.m4a';
    if (_closed || !widget.store.isCurrentUser() ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    await _recorder.start(
      const RecordConfig(encoder: AudioEncoder.aacLc),
      path: _path!,
    );
    if (_closed) return;
    _elapsed.reset();
    _elapsed.start();
    _clock = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (mounted && !_closed && _state == _TakeState.recording) setState(() {});
    });
    setState(() => _state = _TakeState.recording);
    // Cap the whole take, including pauses, at five minutes.
    _limit = Timer(const Duration(minutes: 5), () {
      if (!mounted || _closed) return;
      // Preserve a normally completed take at the limit. If a native command
      // is outstanding, fail closed rather than overlap recorder operations.
      if (_busy || !widget.store.isCurrentUser()) {
        _close();
        setState(() {});
        return;
      }
      _run(_finish);
    });
  }

  Future<void> _pause() async {
    await _recorder.pause();
    _elapsed.stop();
    if (mounted && !_closed) setState(() => _state = _TakeState.paused);
  }

  Future<void> _resume() async {
    await _recorder.resume();
    if (!_closed) _elapsed.start();
    if (mounted && !_closed) setState(() => _state = _TakeState.recording);
  }

  Future<void> _finish() async {
    _limit?.cancel();
    _clock?.cancel();
    _elapsed.stop();
    final result = await _recorder.stop();
    if (_closed) return;
    final path = _path;
    if (path == null || result != path || !await File(path).exists() ||
        await File(path).length() == 0) {
      await _discard();
      throw StateError('Empty or invalid recording');
    }
    if (_closed) return;
    await _player.setFilePath(path);
    if (mounted && !_closed) setState(() => _state = _TakeState.ready);
  }

  Future<void> _play() async {
    if (_player.processingState == ProcessingState.completed) {
      await _player.seek(Duration.zero);
    }
    if (_closed) return;
    // play() completes at the end of playback; do not lock the pause button.
    unawaited(_player.play().catchError((Object error) {
      if (mounted && !_closed) {
        setState(() => _error = 'Lecture impossible.');
      }
    }));
  }

  Future<void> _save() async {
    final path = _path;
    if (_saved || path == null || _closed || _state != _TakeState.ready) return;
    try {
      await widget.store.save(File(path));
      if (mounted && !_closed) setState(() => _saved = true);
    } catch (_) {
      if (mounted && !_closed) {
        setState(() => _error = 'Sauvegarde impossible. Vérifie l’espace libre ou le nombre de brouillons.');
      }
    }
  }

  Future<void> _discard() async {
    await _player.stop();
    final dir = _directory;
    if (dir != null && await dir.exists()) {
      await dir.delete(recursive: true);
    }
    _directory = null;
    _path = null;
    if (mounted && !_closed) {
      setState(() {
        _state = _TakeState.idle;
        _saved = false;
      });
    }
  }

  Future<void> _cleanup() async {
    // Wait for any permission prompt or outstanding native command before
    // disposal, so a late start cannot keep the microphone open.
    await _pending;
    try {
      await _recorder.cancel();
    } catch (_) {
      // Dispose is attempted regardless.
    }
    try {
      await _recorder.dispose();
    } catch (_) {}
    try {
      await _player.dispose();
    } catch (_) {}
    final dir = _directory;
    try {
      if (dir != null && await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } catch (_) {}
  }

  void _close() {
    if (_closed) return;
    _closed = true;
    _limit?.cancel();
    _clock?.cancel();
    _elapsed.stop();
    unawaited(_cleanup());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _close();
    super.dispose();
  }

  String _format(Duration value) => '${value.inMinutes.toString().padLeft(2, '0')}:${(value.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final active = !_busy && !_closed;
    final recording = _state == _TakeState.recording;
    final paused = _state == _TakeState.paused;
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: widget.onBack),
        title: const Text('Studio de chant'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const Icon(Icons.mic, size: 72, color: MakerStarsTheme.gold),
            const SizedBox(height: 16),
            Text('Répétition libre', textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 12),
            const Text('Ta voix seule, sur cet appareil. Tu peux conserver la prise sur cet appareil avec le bouton Sauvegarder. Sinon sa suppression est demandée à la sortie. Aucun accompagnement ni envoi en ligne.'),
            const SizedBox(height: 24),
            if (_closed)
              Text(_error ?? 'Session terminée ou interrompue. Retourne à l’accueil pour recommencer.'),
            if (_busy && !_closed) const LinearProgressIndicator(),
            if (_error != null && !_closed) Text(_error!),
            if (_state == _TakeState.idle && !_closed)
              FilledButton.icon(
                onPressed: active && !_awaitingForeground ? () => _run(_start) : null,
                icon: const Icon(Icons.fiber_manual_record),
                label: Text(_permissionConfirmed ? 'Enregistrer ma voix' : 'Autoriser le microphone'),
              ),
            if ((recording || paused) && !_closed) ...[
              Text(recording ? 'Enregistrement en cours' : 'En pause',
                textAlign: TextAlign.center),
              const SizedBox(height: 8),
              Text(_format(_elapsed.elapsed),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.displaySmall),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: active ? () => _run(recording ? _pause : _resume) : null,
                icon: Icon(recording ? Icons.pause : Icons.play_arrow),
                label: Text(recording ? 'Pause' : 'Reprendre'),
              ),
              OutlinedButton(
                onPressed: active ? () => _run(_finish) : null,
                child: const Text('Terminer'),
              ),
            ],
            if (_state == _TakeState.ready && !_closed) ...[
              StreamBuilder<Duration>(
                stream: _player.positionStream,
                builder: (context, snapshot) {
                  final position = snapshot.data ?? Duration.zero;
                  final duration = _player.duration ?? Duration.zero;
                  final ratio = duration.inMilliseconds > 0
                      ? (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0).toDouble()
                      : 0.0;
                  return Column(children: [
                    LinearProgressIndicator(value: ratio),
                    const SizedBox(height: 8),
                    Text('${_format(position)} / ${_format(duration)}'),
                  ]);
                },
              ),
              StreamBuilder<PlayerState>(
                stream: _player.playerStateStream,
                builder: (context, snapshot) {
                  final playing = (snapshot.data?.playing ?? false) &&
                      snapshot.data?.processingState != ProcessingState.completed;
                  return FilledButton.icon(
                    onPressed: active ? () => _run(playing ? _player.pause : _play) : null,
                    icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                    label: Text(playing ? 'Pause lecture' : 'Réécouter'),
                  );
                },
              ),
              FilledButton.icon(
                onPressed: active && !_saved ? () => _run(_save) : null,
                icon: const Icon(Icons.save_outlined),
                label: Text(_saved ? 'Brouillon sauvegardé' : 'Sauvegarder dans mes créations'),
              ),
              OutlinedButton.icon(
                onPressed: active ? () => _run(_discard) : null,
                icon: const Icon(Icons.delete_outline),
                label: const Text('Effacer la prise temporaire'),
              ),
            ],
            const SizedBox(height: 16),
            const Text('Au bout de 5 minutes (pauses incluses), la prise s’arrête automatiquement et peut être réécoutée si elle est valide. Une interruption ou une opération audio en cours peut entraîner sa suppression.'),
          ],
        ),
      ),
    );
  }
}
