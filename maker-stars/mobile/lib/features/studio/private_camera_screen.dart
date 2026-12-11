// ignore: deprecated_member_use
import 'dart:async';
import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:just_audio/just_audio.dart';
import 'lyric_timeline.dart';

/// Explicit local rehearsal with optional original synthetic backing. No remote transfer.
/// A completed take is a temporary private file owned by the caller.
class PrivateCameraScreen extends StatefulWidget {
  const PrivateCameraScreen({super.key, required this.isCurrentUser,
    required this.onCompleted, required this.onBack});
  final bool Function() isCurrentUser;
  final Future<void> Function(File) onCompleted;
  final VoidCallback onBack;

  @override
  State<PrivateCameraScreen> createState() => _PrivateCameraScreenState();
}

class _PrivateCameraScreenState extends State<PrivateCameraScreen>
    with WidgetsBindingObserver {
  CameraController? _camera;
  Timer? _timer;
  final _backing = AudioPlayer();
  final _timeline = RehearsalDemo.timeline();
  Directory? _demoDirectory;
  bool _withMusic = false;
  double _musicVolume = 0.35;
  bool _busy = false;
  bool _closed = false;
  bool _requesting = false;
  bool _recording = false;
  String? _error;
  Future<void> _pending = Future<void>.value();

  bool get _active => mounted && !_closed && widget.isCurrentUser() &&
      kDebugMode && const bool.fromEnvironment('MS_VIDEO_BETA') &&
      defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  void _run(Future<void> Function() task) {
    if (!_active || _busy) return;
    setState(() { _busy = true; _error = null; });
    _pending = _execute(task);
  }

  Future<void> _execute(Future<void> Function() task) async {
    try {
      await task();
    } catch (_) {
      // Release a partially initialized controller or interrupted recording.
      try { await _release(); } catch (_) {}
      if (_active) setState(() => _error = 'Caméra indisponible. Vérifie les autorisations.');
    } finally {
      if (_active) setState(() => _busy = false);
    }
  }

  Future<void> _open(CameraLensDirection direction) async {
    if (_recording) return;
    await _release();
    if (!_active) return;
    _requesting = true;
    try {
      final cameras = await availableCameras();
      if (!_active) return;
      final matches = cameras.where((camera) => camera.lensDirection == direction);
      if (matches.isEmpty) throw StateError('Camera unavailable');
      final camera = CameraController(matches.first, ResolutionPreset.medium,
        enableAudio: true);
      _camera = camera;
      await camera.initialize();
      if (!_active || WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        await _release();
      }
    } finally {
      _requesting = false;
    }
  }

  Future<void> _prepareMusic() async {
    if (!_withMusic) return;
    if (_demoDirectory == null) {
      final root = await getTemporaryDirectory();
      _demoDirectory = await root.createTemp('ms_demo_audio_');
      final wav = await compute(_generateDemo, 0);
      if (!_active) throw StateError('Session ended');
      final file = File(_demoDirectory!.path + '/exercise.wav');
      await file.writeAsBytes(wav, flush: true);
      await _backing.setFilePath(file.path);
    }
    await _backing.seek(Duration.zero);
    await _backing.setVolume(_musicVolume);
  }

  static Uint8List _generateDemo(int _) => RehearsalDemo.buildWav();

  Future<void> _start() async {
    final camera = _camera;
    if (camera == null || !camera.value.isInitialized || !_active) return;
    await _prepareMusic();
    if (!_active) return;
    await camera.startVideoRecording(enablePersistentRecording: false);
    _recording = true;
    if (!_active) return;
    if (_withMusic) {
      // Player completion is asynchronous; do not block recording controls.
      unawaited(_backing.play().catchError((Object _) {
        if (_active) {
          setState(() => _error = 'Accompagnement interrompu. Recommence la prise.');
          _close();
        }
      }));
    }
    _timer = Timer(const Duration(minutes: 5), () {
      if (!_active) return;
      if (_busy) {
        _close();
      } else {
        _run(_finish);
      }
    });
  }

  Future<File> _checkedFile(String path) async {
    final root = await getTemporaryDirectory();
    final base = await root.resolveSymbolicLinks();
    final file = File(path);
    final resolved = await file.resolveSymbolicLinks();
    if (!resolved.startsWith(base + Platform.pathSeparator) ||
        await FileSystemEntity.type(path, followLinks: false) != FileSystemEntityType.file) {
      throw StateError('Unexpected camera output');
    }
    return File(resolved);
  }

  Future<void> _finish() async {
    final camera = _camera;
    if (camera == null || !_recording) return;
    _timer?.cancel();
    await _backing.pause();
    final take = await camera.stopVideoRecording();
    _recording = false;
    final source = await _checkedFile(take.path);
    Directory? workspace;
    var handedOff = false;
    try {
      if (!_active) return;
      final size = await source.length();
      if (size < 1 || size > 256 * 1024 * 1024) throw StateError('Invalid video size');
      final root = await getTemporaryDirectory();
      workspace = await root.createTemp('ms_camera_take_');
      final copy = File(workspace.path + '/video.mp4');
      await source.copy(copy.path);
      if (!_active || await copy.length() != size) return;
      await _release();
      if (!_active) return;
      await widget.onCompleted(copy);
      handedOff = true;
    } finally {
      if (await source.exists()) await source.delete();
      if (!handedOff && workspace != null && await workspace.exists()) {
        await workspace.delete(recursive: true);
      }
    }
  }

  Future<void> _release() async {
    _timer?.cancel();
    try { await _backing.stop(); } catch (_) {}
    final camera = _camera;
    _camera = null;
    _recording = false;
    if (camera == null) return;
    try {
      if (camera.value.isRecordingVideo) {
        final take = await camera.stopVideoRecording();
        final file = await _checkedFile(take.path);
        await file.delete();
      }
    } finally {
      await camera.dispose();
    }
  }

  void _close() {
    if (_closed) return;
    _closed = true;
    _timer?.cancel();
    unawaited(_cleanup());
    if (mounted) setState(() {});
  }

  Future<void> _cleanup() async {
    await _pending;
    try { await _release(); } catch (_) {}
    try { await _backing.dispose(); } catch (_) {}
    final dir = _demoDirectory;
    if (dir != null && await dir.exists()) {
      try { await dir.delete(recursive: true); } catch (_) {}
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_requesting) return; // Permission dialogs can make the activity inactive.
    if (state != AppLifecycleState.resumed) _close();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (!_closed) {
      _closed = true;
      _timer?.cancel();
      unawaited(_cleanup());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final camera = _camera;
    return Scaffold(
      appBar: AppBar(leading: BackButton(onPressed: widget.onBack),
        title: const Text('Caméra — essai privé')),
      body: SafeArea(child: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('Vidéo et voix en direct. Aucun envoi. Durée maximale : 5 minutes.'),
        const Text('Exercice musical original facultatif. Utilise un casque pour limiter le son repris par le micro.'),
        if (!_active) const Text('Capture fermée. Retourne au studio vidéo.')
        else ...[
          if (_busy) const LinearProgressIndicator(),
          if (_error != null) Text(_error!),
          if (!_recording) ...[
            SwitchListTile(title: const Text('Accompagnement instrumental d’essai'),
              value: _withMusic, onChanged: _busy ? null : (value) => setState(() => _withMusic = value)),
            if (_withMusic) ...[
              const Text('Volume de l’accompagnement'),
              Slider(value: _musicVolume, onChanged: _busy ? null : (value) => setState(() => _musicVolume = value)),
            ],
            OutlinedButton(onPressed: _busy ? null : () => _run(() => _open(CameraLensDirection.front)),
              child: const Text('Caméra avant')),
            OutlinedButton(onPressed: _busy ? null : () => _run(() => _open(CameraLensDirection.back)),
              child: const Text('Caméra arrière')),
          ],
          if (camera != null && camera.value.isInitialized) ...[
            CameraPreview(camera),
            if (_recording && _withMusic)
              StreamBuilder<Duration>(
                stream: _backing.positionStream,
                builder: (context, snapshot) {
                  final position = snapshot.data ?? Duration.zero;
                  final index = _timeline.activeIndex(position);
                  return Column(children: [
                    Text(index < 0 ? 'Exercice terminé ou en attente' : _timeline.cues[index].text,
                      textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
                    if (index >= 0 && index + 1 < _timeline.cues.length)
                      Text(_timeline.cues[index + 1].text, textAlign: TextAlign.center),
                  ]);
                },
              ),
            FilledButton.icon(onPressed: _busy ? null : () => _run(_recording ? _finish : _start),
              icon: Icon(_recording ? Icons.stop : Icons.fiber_manual_record),
              label: Text(_recording ? 'Terminer' : 'Enregistrer')),
          ],
        ],
      ])),
    );
  }
}
