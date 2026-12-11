// ignore: deprecated_member_use
import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'private_video_import.dart';
import 'private_camera_screen.dart';
import '../library/private_clip_store.dart';

/// Local beta preview, camera rehearsal and explicit private clip save.
class PrivateVideoStudio extends StatefulWidget {
  const PrivateVideoStudio({super.key, required this.importer, required this.onBack, this.clipStore});
  final PrivateVideoImport importer;
  final VoidCallback onBack;
  final PrivateClipStore? clipStore;

  @override
  State<PrivateVideoStudio> createState() => _PrivateVideoStudioState();
}

class _PrivateVideoStudioState extends State<PrivateVideoStudio>
    with WidgetsBindingObserver {
  VideoPlayerController? _player;
  File? _file;
  bool _saved = false;
  bool _busy = false;
  bool _closed = false;
  bool _foreground = true;
  bool _showCamera = false;
  String? _error;
  Future<void> _pending = Future<void>.value();

  bool get _active => mounted && !_closed &&
      widget.importer.enabled && kDebugMode && widget.importer.isCurrentUser();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _foreground = WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  }

  void _run(Future<void> Function() task) {
    if (!_active || !_foreground || _busy) return;
    setState(() { _busy = true; _error = null; });
    _pending = _execute(task);
  }

  Future<void> _execute(Future<void> Function() task) async {
    try {
      await task();
    } catch (_) {
      if (_active) setState(() => _error = 'Vidéo indisponible ou format incompatible.');
    } finally {
      if (_active) setState(() => _busy = false);
    }
  }

  Future<void> _clear() async {
    final old = _player;
    final file = _file;
    _player = null;
    _file = null;
    _saved = false;
    if (_active) setState(() {});
    try {
      await old?.dispose();
    } finally {
      if (file != null && await file.parent.exists()) {
        await file.parent.delete(recursive: true);
      }
    }
  }

  Future<void> _pick() async {
    await _clear();
    if (!_active) return;
    final file = await widget.importer.pick();
    if (file == null) return;
    await _preview(file);
  }

  Future<void> _capture() async {
    await _clear();
    if (!_active || !_foreground) return;
    // Keep camera inside the account-scoped widget tree so logout removes it.
    setState(() => _showCamera = true);
  }

  Future<void> _preview(File file) async {
    _file = file;
    if (!_active) return; // Closing waits for this operation before cleanup.
    final controller = VideoPlayerController.file(file);
    _player = controller;
    try {
      await controller.initialize();
      if (!_active) return;
      final duration = controller.value.duration;
      if (duration <= Duration.zero || duration > const Duration(minutes: 5)) {
        throw StateError('Unsupported duration');
      }
      await controller.setLooping(false);
    } catch (_) {
      await _clear();
      rethrow;
    }
  }

  Future<void> _saveClip() async {
    final file = _file;
    final player = _player;
    final store = widget.clipStore;
    if (!_active || !_foreground || _saved || file == null || store == null ||
        player == null || !player.value.isInitialized || player.value.hasError) return;
    await player.pause();
    if (!_active || !_foreground) return;
    await store.save(file);
    if (_active) setState(() => _saved = true);
  }

  Future<void> _toggle() async {
    final controller = _player;
    if (!_active || !_foreground || controller == null ||
        !controller.value.isInitialized) return;
    if (controller.value.isPlaying) {
      await controller.pause();
    } else {
      if (controller.value.position >= controller.value.duration) {
        await controller.seekTo(Duration.zero);
      }
      if (_active && _foreground) await controller.play();
      if (!_active || !_foreground) await controller.pause();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    // The system picker temporarily leaves this activity; do not cancel it
    // merely for opening. Never automatically resume video playback.
    if (!_foreground) {
      final player = _player;
      if (player != null) unawaited(player.pause().catchError((Object _) {}));
    }
    if (mounted && !_closed) setState(() {});
  }

  Future<void> _shutdown() async {
    try { await widget.importer.cancel(); } catch (_) {}
    await _pending;
    try { await _clear(); } catch (_) {}
  }

  @override
  void dispose() {
    _closed = true;
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_shutdown());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_showCamera && _active) {
      return PrivateCameraScreen(
        isCurrentUser: widget.importer.isCurrentUser,
        onBack: () => setState(() => _showCamera = false),
        onCompleted: (file) async {
          if (!_active) throw StateError('Session ended');
          setState(() => _showCamera = false);
          _run(() => _preview(file));
          if (!_busy) throw StateError('Preview unavailable');
        },
      );
    }
    final player = _player;
    return Scaffold(
      appBar: AppBar(leading: BackButton(onPressed: widget.onBack),
        title: const Text('Studio vidéo — essai')),
      body: SafeArea(child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Prévisualisation privée. Aucun envoi ni publication.'),
          const SizedBox(height: 16),
          if (!_active) const Text('Session terminée.')
          else ...[
            FilledButton.icon(onPressed: _busy || !_foreground ? null : () => _run(_pick),
              icon: const Icon(Icons.video_library_outlined),
              label: const Text('Choisir une vidéo MP4')),
            OutlinedButton.icon(onPressed: _busy || !_foreground ? null : () => _run(_capture),
              icon: const Icon(Icons.videocam_outlined),
              label: const Text('Filmer une performance')),
            if (_busy) const LinearProgressIndicator(),
            if (_error != null) Text(_error!),
            if (player != null && player.value.isInitialized && !_busy)
              ValueListenableBuilder<VideoPlayerValue>(
                valueListenable: player,
                builder: (context, value, _) => Column(children: [
                  if (value.hasError) const Text('Lecture interrompue.')
                  else AspectRatio(aspectRatio: value.aspectRatio,
                    child: VideoPlayer(player)),
                  Slider(value: value.position.inMilliseconds.toDouble()
                      .clamp(0, value.duration.inMilliseconds.toDouble()).toDouble(),
                    max: value.duration.inMilliseconds.toDouble(),
                    onChanged: !_foreground || value.hasError ? null : (ms) {
                      _run(() => player.seekTo(Duration(milliseconds: ms.round())));
                    }),
                  FilledButton.icon(
                    onPressed: !_foreground || value.hasError ? null : () => _run(_toggle),
                    icon: Icon(value.isPlaying ? Icons.pause : Icons.play_arrow),
                    label: Text(value.isPlaying ? 'Pause' : 'Lire')),
                  if (widget.clipStore != null)
                    FilledButton.icon(
                      onPressed: _saved || !_foreground || value.hasError ? null : () => _run(_saveClip),
                      icon: Icon(_saved ? Icons.check : Icons.save_outlined),
                      label: Text(_saved ? 'Clip enregistré dans Mes chansons' : 'Enregistrer mon clip')),
                  OutlinedButton(onPressed: () => _run(_clear),
                    child: const Text('Retirer la copie temporaire')),
                ]),
              ),
          ],
        ],
      )),
    );
  }
}
