import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

/// A small, original practice song generated locally. No network is required.
class KaraokeScreen extends StatefulWidget {
  const KaraokeScreen({super.key, required this.onBack});
  final VoidCallback onBack;

  @override
  State<KaraokeScreen> createState() => _KaraokeScreenState();
}

class _KaraokeScreenState extends State<KaraokeScreen> {
  final AudioPlayer _player = AudioPlayer();
  Directory? _directory;
  bool _ready = false;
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
    unawaited(_prepare());
  }

  Future<void> _prepare() async {
    try {
      final root = await getTemporaryDirectory();
      final directory = await root.createTemp('maker_stars_karaoke_');
      _directory = directory;
      if (!mounted) {
        await directory.delete(recursive: true);
        return;
      }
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
      if (!mounted) return;
      await _player.setFilePath(file.path);
      if (mounted) setState(() => _ready = true);
    } catch (_) {
      if (mounted) setState(() => _error = 'Impossible de préparer la musique.');
    }
  }

  @override
  void dispose() {
    final directory = _directory;
    unawaited(_player.dispose().whenComplete(() async {
      if (directory != null && await directory.exists()) {
        await directory.delete(recursive: true);
      }
    }));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(leading: BackButton(onPressed: widget.onBack), title: const Text('Karaoké')),
        body: SafeArea(child: ListView(padding: const EdgeInsets.all(24), children: [
          Text('Une étoile', style: Theme.of(context).textTheme.headlineSmall),
          const Text('Chanson originale de démonstration · 16 secondes'),
          const SizedBox(height: 24),
          if (_error != null) Text(_error!),
          if (!_ready && _error == null) const LinearProgressIndicator(),
          StreamBuilder<Duration>(
            stream: _player.positionStream,
            builder: (context, snapshot) {
              final seconds = (snapshot.data ?? Duration.zero).inSeconds;
              final current = (seconds ~/ 4).clamp(0, _lyrics.length - 1);
              return Column(children: [
                for (var i = 0; i < _lyrics.length; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(_lyrics[i], textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 20, fontWeight: i == current ? FontWeight.bold : FontWeight.normal,
                        color: i == current ? Theme.of(context).colorScheme.primary : null)),
                  ),
              ]);
            },
          ),
          const SizedBox(height: 24),
          StreamBuilder<PlayerState>(
            stream: _player.playerStateStream,
            builder: (context, snapshot) {
              final playing = snapshot.data?.playing ?? false;
              return FilledButton.icon(
                onPressed: !_ready ? null : () async {
                  try {
                    if (playing) {
                      await _player.pause();
                    } else {
                      if (_player.processingState == ProcessingState.completed) await _player.seek(Duration.zero);
                      unawaited(_player.play().catchError((Object error) {
                        if (mounted) setState(() => _error = 'Lecture impossible.');
                      }));
                    }
                  } catch (_) {
                    if (mounted) setState(() => _error = 'Lecture impossible.');
                  }
                },
                icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                label: Text(playing ? 'Pause' : 'Écouter et chanter'),
              );
            },
          ),
          const SizedBox(height: 16),
          const Text('Chante avec la musique. L’enregistrement pendant l’accompagnement n’est pas encore disponible.'),
        ])),
      );
}

