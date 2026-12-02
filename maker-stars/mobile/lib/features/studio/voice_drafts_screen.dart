// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'dart:async';
import 'package:just_audio/just_audio.dart';
import 'voice_draft_store.dart';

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
  List<VoiceDraft> _items = [];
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
    final drafts = await widget.store.list();
    if (_active) setState(() => _items = drafts);
  }

  Future<void> _play(VoiceDraft draft) async {
    if (_selected != draft.id) {
      await _player.stop();
      if (!_active) return;
      setState(() => _selected = null);
      final file = await widget.store.fileFor(draft.id);
      if (!_active) return;
      await _player.setFilePath(file.path);
      if (!_active) return;
      setState(() => _selected = draft.id);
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: widget.onBack),
        title: const Text('Mes créations vocales'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text('Brouillons privés sur cet appareil uniquement.'),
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
                    for (final item in _items)
                      ListTile(
                        leading: const Icon(Icons.mic_none),
                        title: Text('Prise du ${item.createdAt.toLocal()}'.split('.').first),
                        subtitle: Text('${(item.sizeBytes / 1024).round()} Ko'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Écouter ou mettre en pause',
                              icon: Icon(_selected == item.id &&
                                  snapshot.data?.playing == true &&
                                  snapshot.data?.processingState != ProcessingState.completed
                                  ? Icons.pause : Icons.play_arrow),
                              onPressed: _busy ? null : () {
                                final playing = _selected == item.id &&
                                    _player.playing &&
                                    _player.processingState != ProcessingState.completed;
                                _run(playing ? _player.pause : () => _play(item));
                              },
                            ),
                            IconButton(
                              tooltip: 'Supprimer',
                              icon: const Icon(Icons.delete_outline),
                              onPressed: _busy ? null : () => _run(() => _remove(item)),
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
