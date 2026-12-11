// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'dart:async';
import 'package:just_audio/just_audio.dart';
import 'voice_draft_store.dart';
import '../library/personal_mix_library.dart';
import '../library/personal_songs_repository.dart';

class VoiceDraftsScreen extends StatefulWidget {
  const VoiceDraftsScreen({super.key, required this.store, required this.onBack});
  final VoiceDraftStore store;
  final VoidCallback onBack;

  @override
  State<VoiceDraftsScreen> createState() => _VoiceDraftsScreenState();
}

class _VoiceDraftsScreenState extends State<VoiceDraftsScreen>
    with WidgetsBindingObserver {
  final _player = AudioPlayer();
  late final PersonalMixLibrary _mixes = PersonalMixLibrary(widget.store);
  late final PersonalSongsRepository _songs = PersonalSongsRepository(_mixes);
  List<PersonalSong> _items = [];
  String? _selected;
  String? _error;
  bool _busy = false;
  bool _closed = false;
  Future<void> _pending = Future<void>.value();

  bool get _active => mounted && !_closed && widget.store.isCurrentUser();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _run(_refresh);
  }

  void _run(Future<void> Function() action) {
    if (!_active || _busy) return;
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
      if (_active) setState(() => _error = 'Opération impossible. Réessaie.');
    } finally {
      if (_active) setState(() => _busy = false);
    }
  }

  Future<void> _refresh() async {
    final drafts = await _songs.list();
    if (_active) setState(() => _items = drafts);
  }

  Future<void> _play(VoiceDraft draft, {String? versionId}) async {
    final selection = versionId == null ? draft.id : '${draft.id}/$versionId';
    if (_selected != selection) {
      await _player.stop();
      if (!_active) return;
      setState(() => _selected = null);
      final file = versionId == null
          ? await widget.store.fileFor(draft.id)
          : await _mixes.fileForMix(draft.id, versionId);
      if (!_active) return;
      await _player.setFilePath(file.path);
      if (!_active) return;
      setState(() => _selected = selection);
    } else if (_player.processingState == ProcessingState.completed) {
      await _player.seek(Duration.zero);
    }
    if (!_active) return;
    unawaited(_player.play().catchError((Object error) {
      if (_active) setState(() => _error = 'Lecture impossible.');
    }));
  }

  Future<void> _remove(VoiceDraft draft) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Effacer cette création ?'),
        content: const Text('Cette action supprime la copie de cet appareil.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler')),
          TextButton(onPressed: () => Navigator.pop(context, true),
            child: const Text('Effacer')),
        ],
      ),
    );
    if (confirmed != true || !_active) return;
    await _player.stop();
    if (!_active) return;
    if ((await _mixes.listMixIds(draft.id)).isNotEmpty) {
      if (_active) setState(() => _error = 'Conserve cet original : des montages y sont associés.');
      return;
    }
    if (!_active) return;
    await widget.store.delete(draft.id);
    if (!_active) return;
    setState(() => _selected = null);
    await _refresh();
  }

  void _close() {
    if (_closed) return;
    _closed = true;
    unawaited(_disposePlayer());
  }

  Future<void> _disposePlayer() async {
    await _pending;
    try {
      await _player.dispose();
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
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

  Widget _audioRow(VoiceDraft draft, PlayerState? state, {String? versionId}) {
    final selection = versionId == null ? draft.id : '${draft.id}/$versionId';
    final playing = _selected == selection && state?.playing == true &&
        state?.processingState != ProcessingState.completed;
    return ListTile(
      leading: Icon(versionId == null ? Icons.mic_none : Icons.music_note),
      title: Text(versionId == null ? 'Original vocal' : 'Montage $versionId'),
      subtitle: versionId == null ? Text('${(draft.sizeBytes / 1024).round()} Ko') : null,
      trailing: IconButton(
        tooltip: playing ? 'Mettre en pause' : 'Écouter',
        icon: Icon(playing ? Icons.pause : Icons.play_arrow),
        onPressed: _busy ? null : () => _run(
          playing ? _player.pause : () => _play(draft, versionId: versionId),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: widget.onBack),
        title: const Text('Mes chansons'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text('Originaux et montages privés sur cet appareil. Sauvegarde cloud non disponible.'),
            if (!_active)
              const Text('Session terminée. Retourne à l’accueil.')
            else ...[
              if (_busy) const LinearProgressIndicator(),
              if (_error != null) Text(_error!),
              if (!_busy && _items.isEmpty)
                const Text('Tes prises sauvegardées dans le studio apparaîtront ici.'),
              StreamBuilder<PlayerState>(
                stream: _player.playerStateStream,
                builder: (context, snapshot) => Column(
                  children: [
                    for (final song in _items)
                      Card(
                        child: ExpansionTile(
                          leading: const Icon(Icons.library_music),
                          title: Text('Prise du ${song.original.createdAt.toLocal()}'.split('.').first),
                          subtitle: Text('${song.versionIds.length} montage(s)'),
                          children: [
                            _audioRow(song.original, snapshot.data),
                            for (final version in song.versionIds)
                              _audioRow(song.original, snapshot.data, versionId: version),
                            if (song.versionIds.isEmpty)
                              TextButton.icon(
                                onPressed: _busy ? null : () => _run(() => _remove(song.original)),
                                icon: const Icon(Icons.delete_outline),
                                label: const Text('Supprimer la prise'),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              OutlinedButton(
                onPressed: _busy ? null : () => _run(_refresh),
                child: const Text('Actualiser'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
