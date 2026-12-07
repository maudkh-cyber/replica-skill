import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import '../studio/voice_draft_store.dart';
import '../studio/karaoke_mix.dart';

// Each line starts on a four-second musical phrase. Negative and end positions are clamped.
int karaokeLyricIndex(Duration position) => (position.inMilliseconds ~/ 4000).clamp(0, 3).toInt();

/// A short original practice song generated locally. No network is required.
class KaraokeScreen extends StatefulWidget {
  const KaraokeScreen({super.key, required this.onBack, required this.store});
  final VoidCallback onBack;
  final VoiceDraftStore store;

  @override
  State<KaraokeScreen> createState() => _KaraokeScreenState();
}

class _KaraokeScreenState extends State<KaraokeScreen> with WidgetsBindingObserver {
  final AudioPlayer _player = AudioPlayer();
  Directory? _directory;
  AudioRecorder? _recorder;
  AudioPlayer? _voicePlayer;
  String? _voicePath;
  Timer? _recordingLimit;
  Future<void> _pending = Future<void>.value();
  bool _ready = false;
  bool _recording = false;
  bool _takeReady = false;
  bool _saved = false;
  bool _busy = false;
  bool _closed = false;
  bool _permissionPrompt = false;
  double _backingVolume = 0.65;
  double _voiceVolume = 0.85;
  double _echo = 0.0;
  int _offsetMs = 0;
  bool get _active => mounted && !_closed && widget.store.isCurrentUser();
  String? _error;

  static const _lyrics = [
    'Une étoile au creux de ma voix',
    'Un nouveau chemin devant moi',
    'Je chante et la lumière vient',
    'Ensemble on ira plus loin',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _pending = _prepare();
  }

  Future<void> _prepare() async {
    try {
      final root = await getTemporaryDirectory();
      final directory = await root.createTemp('maker_stars_karaoke_');
      _directory = directory;
      if (!_active) return;
      const sampleRate = 16000;
      const seconds = 16;
      const sampleCount = sampleRate * seconds;
      final wave = ByteData(44 + sampleCount * 2);
      void text(int offset, String value) {
        for (var i = 0; i < value.length; i++) {
          wave.setUint8(offset + i, value.codeUnitAt(i));
        }
      }
      text(0, 'RIFF');
      wave.setUint32(4, 36 + sampleCount * 2, Endian.little);
      text(8, 'WAVE');
      text(12, 'fmt ');
      wave.setUint32(16, 16, Endian.little);
      wave.setUint16(20, 1, Endian.little);
      wave.setUint16(22, 1, Endian.little);
      wave.setUint32(24, sampleRate, Endian.little);
      wave.setUint32(28, sampleRate * 2, Endian.little);
      wave.setUint16(32, 2, Endian.little);
      wave.setUint16(34, 16, Endian.little);
      text(36, 'data');
      wave.setUint32(40, sampleCount * 2, Endian.little);
      const chords = [261.63, 220.0, 174.61, 196.0];
      for (var i = 0; i < sampleCount; i++) {
        final time = i / sampleRate;
        final frequency = chords[(time ~/ 4) % chords.length];
        final beat = time % 0.5;
        final envelope = math.exp(-beat * 4) * 0.22;
        final sample = (math.sin(2 * math.pi * frequency * time) +
                0.5 * math.sin(2 * math.pi * frequency * 1.5 * time)) *
            envelope;
        wave.setInt16(44 + i * 2, (sample * 32767).round(), Endian.little);
      }
      final file = File('${directory.path}/accompagnement.wav');
      await file.writeAsBytes(wave.buffer.asUint8List());
      if (!_active) return;
      await _player.setFilePath(file.path);
      await _player.setVolume(_backingVolume);
      if (_active) setState(() => _ready = true);
    } catch (_) {
      if (_active) setState(() => _error = 'Impossible de préparer la musique.');
    }
  }

  void _run(Future<void> Function() action) {
    if (!_active || _busy || !_ready) return;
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
      if (_active) {
        _error = 'Opération audio interrompue. Retourne à l’accueil puis réessaie.';
        _close();
        setState(() {});
      }
    } finally {
      if (_active) setState(() => _busy = false);
    }
  }

  Future<void> _listen() async {
    if (_recording || _takeReady) return;
    if (_player.playing && _player.processingState != ProcessingState.completed) {
      await _player.pause();
      return;
    }
    if (_player.processingState == ProcessingState.completed) {
      await _player.seek(Duration.zero);
    }
    if (!_active) return;
    await _player.setVolume(_backingVolume);
    if (!_active) return;
    _playBacking();
  }

  void _playBacking() {
    unawaited(_player.play().then<void>((_) {
      if (_active && _recording &&
          _player.processingState == ProcessingState.completed) {
        if (_busy) {
          _close();
          setState(() {});
        } else {
          _run(_finishTake);
        }
      }
    }).catchError((Object error) {
      if (_active) {
        _error = 'Lecture de l’accompagnement impossible.';
        _close();
        setState(() {});
      }
    }));
  }

  Future<void> _startTake() async {
    if (_recording || _takeReady || _saved) return;
    await _player.pause();
    await _player.seek(Duration.zero);
    await _player.setVolume(_backingVolume);
    if (!_active) return;
    final recorder = _recorder ??= AudioRecorder();
    _permissionPrompt = true;
    bool allowed;
    try {
      allowed = await recorder.hasPermission();
    } finally {
      _permissionPrompt = false;
    }
    if (!_active) return;
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      _close();
      if (mounted) setState(() {});
      return;
    }
    if (!allowed) {
      setState(() => _error = 'Autorise le microphone pour enregistrer ta voix.');
      return;
    }
    final dir = _directory;
    if (dir == null) throw StateError('Audio directory unavailable');
    _voicePath = '${dir.path}/voice.wav';
    await recorder.start(const RecordConfig(encoder: AudioEncoder.wav,
      sampleRate: 16000, numChannels: 1),
      path: _voicePath!);
    if (!_active) return;
    setState(() => _recording = true);
    // Safety cap even if playback stalls or a completion event is missed.
    _recordingLimit = Timer(const Duration(seconds: 25), () {
      if (!_active || !_recording) return;
      if (_busy) {
        _close();
        setState(() {});
      } else {
        _run(_finishTake);
      }
    });
    _playBacking();
  }

  Future<void> _finishTake() async {
    if (!_recording) return;
    setState(() => _recording = false);
    _recordingLimit?.cancel();
    await _player.stop();
    final result = await _recorder!.stop();
    if (!_active) return;
    final path = _voicePath;
    if (path == null || result != path || !await File(path).exists() ||
        await File(path).length() == 0) {
      throw StateError('Empty recording');
    }
    if (!_active) return;
    _voicePlayer ??= AudioPlayer();
    if (_active) setState(() => _takeReady = true);
  }

  Future<void> _listenVoice() async {
    final voice = _voicePlayer;
    if (!_takeReady || voice == null) return;
    if (voice.playing && voice.processingState != ProcessingState.completed) {
      await voice.pause();
      return;
    }
    final mixed = await _renderMix();
    if (!_active || mixed == null) return;
    await voice.setFilePath(mixed.path);
    await voice.setVolume(1.0);
    if (!_active) return;
    unawaited(voice.play().catchError((Object error) {
      if (_active) setState(() => _error = 'Réécoute impossible.');
    }));
  }

  Future<File?> _renderMix() async {
    final dir = _directory;
    final path = _voicePath;
    if (!_active || dir == null || path == null) return null;
    // Stop playback before replacing the rendered file. Raw take stays intact.
    await _voicePlayer?.stop();
    if (!_active) return null;
    try {
      final result = await renderKaraokeMix(
        backing: File('${dir.path}/accompagnement.wav'),
        voice: File(path),
        destination: File('${dir.path}/mix.wav'),
        backingGain: _backingVolume, voiceGain: _voiceVolume,
        echoAmount: _echo, voiceOffsetMs: _offsetMs,
        isActive: () => _active,
      );
      return _active ? result : null;
    } catch (_) {
      if (_active) {
        setState(() => _error =
          'Mixage impossible : format WAV mono 16 kHz attendu. Essaie une nouvelle prise.');
      }
      return null;
    }
  }

  Future<void> _saveTake() async {
    if (!_takeReady || _saved || !_active) return;
    try {
      final mixed = await _renderMix();
      if (!_active || mixed == null) return;
      await widget.store.save(mixed);
      if (_active) setState(() => _saved = true);
    } catch (_) {
      if (_active) setState(() => _error = 'Sauvegarde impossible. Vérifie l’espace libre.');
    }
  }

  Future<void> _newTake() async {
    if (!_saved) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Effacer cette prise ?'),
          content: const Text('Ta prise n’a pas encore été sauvegardée.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Garder ma prise'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Effacer'),
            ),
          ],
        ),
      );
      if (discard != true || !_active) return;
    }
    await _voicePlayer?.stop();
    final path = _voicePath;
    if (path != null && await File(path).exists()) {
      await File(path).delete();
    }
    if (!_active) return;
    await _player.seek(Duration.zero);
    if (_active) {
      setState(() {
        _takeReady = false;
        _saved = false;
        _voicePath = null;
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_permissionPrompt) return;
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _close();
      if (mounted) setState(() {});
    }
  }

  void _close() {
    if (_closed) return;
    _closed = true;
    _recordingLimit?.cancel();
    unawaited(_cleanup());
  }

  Future<void> _cleanup() async {
    await _pending;
    try {
      await _recorder?.cancel();
    } catch (_) {}
    try {
      await _recorder?.dispose();
    } catch (_) {}
    try {
      await _player.dispose();
    } catch (_) {}
    try {
      await _voicePlayer?.dispose();
    } catch (_) {}
    try {
      final dir = _directory;
      if (dir != null && await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(leading: BackButton(onPressed: widget.onBack),
      title: const Text('Karaoké')),
    body: SafeArea(child: ListView(padding: const EdgeInsets.all(24), children: [
      Text('Une étoile', style: Theme.of(context).textTheme.headlineSmall),
      const Text('Chanson originale de démonstration · 16 secondes'),
      const SizedBox(height: 12),
      const Text('Utilise des écouteurs. Après la prise, règle la voix, la musique, '
        'l’écho et la synchronisation, puis écoute et sauvegarde le mixage local.'),
      const SizedBox(height: 16),
      if (_error != null) Text(_error!),
      if (_closed)
        const Text('Session terminée. Retourne à l’accueil pour recommencer.')
      else ...[
        if ((!_ready || _busy) && _error == null) const LinearProgressIndicator(),
        StreamBuilder<Duration>(
          stream: _player.positionStream,
          builder: (context, snapshot) {
            final position = snapshot.data ?? Duration.zero;
            final current = karaokeLyricIndex(position);
            return Column(children: [
              for (var i = 0; i < _lyrics.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(_lyrics[i], textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 20,
                      fontWeight: i == current ? FontWeight.bold : FontWeight.normal,
                      color: i == current ? Theme.of(context).colorScheme.primary : null)),
                ),
              const SizedBox(height: 12),
              LinearProgressIndicator(
                value: (position.inMilliseconds / 16000).clamp(0.0, 1.0).toDouble()),
            ]);
          },
        ),
        const SizedBox(height: 24),
        if (!_recording && !_takeReady) ...[
          StreamBuilder<PlayerState>(
            stream: _player.playerStateStream,
            builder: (context, snapshot) {
              final playing = (snapshot.data?.playing ?? false) &&
                snapshot.data?.processingState != ProcessingState.completed;
              return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Volume musique : ${(_backingVolume * 100).round()} %'),
                Slider(
                  value: _backingVolume,
                  divisions: 20,
                  label: '${(_backingVolume * 100).round()} %',
                  onChanged: !_ready || _busy || playing ? null : (value) {
                    setState(() => _backingVolume = value);
                  },
                ),
                const Text('À régler avant de lancer la musique ou l’enregistrement.'),
              ]);
            },
          ),
          StreamBuilder<PlayerState>(
            stream: _player.playerStateStream,
            builder: (context, snapshot) {
              final playing = (snapshot.data?.playing ?? false) &&
                snapshot.data?.processingState != ProcessingState.completed;
              return OutlinedButton.icon(
                onPressed: !_ready || _busy ? null : () => _run(_listen),
                icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                label: Text(playing ? 'Pause' : 'Écouter et chanter'),
              );
            },
          ),
          FilledButton.icon(
            onPressed: !_ready || _busy ? null : () => _run(_startTake),
            icon: const Icon(Icons.mic),
            label: const Text('Enregistrer avec l’accompagnement'),
          ),
        ],
        if (_recording) ...[
          const Text('Enregistrement vocal en cours', textAlign: TextAlign.center),
          FilledButton.icon(onPressed: _busy ? null : () => _run(_finishTake),
            icon: const Icon(Icons.stop), label: const Text('Terminer la prise')),
        ],
        if (_takeReady && _voicePlayer != null) ...[
          StreamBuilder<PlayerState>(
            stream: _voicePlayer!.playerStateStream,
            builder: (context, snapshot) {
              final playing = (snapshot.data?.playing ?? false) &&
                snapshot.data?.processingState != ProcessingState.completed;
              return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Volume voix : ${(_voiceVolume * 100).round()} %'),
                Slider(
                  value: _voiceVolume,
                  divisions: 20,
                  label: '${(_voiceVolume * 100).round()} %',
                  onChanged: _busy || playing || _saved ? null : (value) {
                    setState(() => _voiceVolume = value);
                  },
                ),
                Text('Volume musique : ${(_backingVolume * 100).round()} %'),
                Slider(value: _backingVolume, divisions: 20,
                  onChanged: _busy || playing || _saved ? null : (value) {
                    setState(() => _backingVolume = value);
                  }),
                Text('Écho vocal : ${(_echo * 100).round()} %'),
                Slider(value: _echo, divisions: 20,
                  onChanged: _busy || playing || _saved ? null : (value) {
                    setState(() => _echo = value);
                  }),
                Text('Décalage voix : $_offsetMs ms'),
                Slider(value: _offsetMs.toDouble(), min: -500, max: 500,
                  divisions: 40,
                  onChanged: _busy || playing || _saved ? null : (value) {
                    setState(() => _offsetMs = value.round());
                  }),
                const Text('Valeur négative : avance la voix. Positive : retarde la voix. '
                  'Le mixage est recalculé avec ces réglages à chaque écoute ou sauvegarde.'),
              ]);
            },
          ),
          StreamBuilder<PlayerState>(
            stream: _voicePlayer!.playerStateStream,
            builder: (context, snapshot) {
              final playing = (snapshot.data?.playing ?? false) &&
                snapshot.data?.processingState != ProcessingState.completed;
              return OutlinedButton.icon(
                onPressed: _busy ? null : () => _run(_listenVoice),
                icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                label: Text(playing ? 'Pause lecture' : 'Réécouter le mixage'),
              );
            },
          ),
          FilledButton.icon(
            onPressed: _busy || _saved ? null : () => _run(_saveTake),
            icon: const Icon(Icons.save_outlined),
            label: Text(_saved ? 'Brouillon sauvegardé' : 'Sauvegarder le mixage dans mes créations'),
          ),
          TextButton(onPressed: _busy ? null : () => _run(_newTake),
            child: Text(_saved ? 'Nouvelle prise' : 'Effacer la prise et recommencer')),
        ],
        const SizedBox(height: 12),
        const Text('Aucun envoi en ligne. Termine la prise avant de quitter cet écran.'),
      ],
    ])),
  );
}
