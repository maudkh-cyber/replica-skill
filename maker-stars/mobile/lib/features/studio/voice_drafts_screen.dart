// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'dart:async';
import 'package:just_audio/just_audio.dart';
import 'package:video_player/video_player.dart';
import '../library/private_clip_store.dart';
import 'voice_draft_store.dart';
import 'vocal_edit_session.dart';
import 'private_audio_decoder.dart';
import 'vocal_edit_screen.dart';
import '../library/cloud_backup_repository.dart';
import '../library/personal_mix_library.dart';
import '../library/personal_songs_repository.dart';

class VoiceDraftsScreen extends StatefulWidget {
  const VoiceDraftsScreen({super.key, required this.store, required this.onBack,
    this.cloudBackup, this.clipStore});
  final VoiceDraftStore store;
  final VoidCallback onBack;
  final CloudBackupRepository? cloudBackup;
  final PrivateClipStore? clipStore;

  @override
  State<VoiceDraftsScreen> createState() => _VoiceDraftsScreenState();
}

class _VoiceDraftsScreenState extends State<VoiceDraftsScreen>
    with WidgetsBindingObserver {
  final _player = AudioPlayer();
  late final PersonalMixLibrary _mixes = PersonalMixLibrary(widget.store);
  late final PersonalSongsRepository _songs = PersonalSongsRepository(_mixes);
  List<PersonalSong> _items = [];
  VocalEditSession? _editor;
  static const _effectsBeta = kDebugMode && bool.fromEnvironment('MS_AUDIO_FX_BETA');
  bool get _effectsAvailable => _effectsBeta && defaultTargetPlatform == TargetPlatform.android;
  List<PrivateClip> _clips = [];
  VideoPlayerController? _clipPlayer;
  String? _clipId;
  final _backupStates = <String, BackupStatus>{};
  List<BackupManifest> _remote = [];
  bool _remoteLoaded = false;
  bool _hasMore = false;
  String? _syncing;
  bool get _cloudEnabled => widget.cloudBackup?.enabled == true;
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
    final store = widget.clipStore;
    if (store != null && _active) {
      final clips = await store.list();
      if (_active) setState(() => _clips = clips);
    }
  }

  Future<void> _closeClip() async {
    final old = _clipPlayer;
    _clipPlayer = null;
    _clipId = null;
    if (_active) setState(() {});
    await old?.dispose();
  }

  Future<void> _openClip(PrivateClip clip) async {
    final store = widget.clipStore;
    if (store == null || !_active) return;
    await _player.pause();
    await _closeClip();
    if (!_active) return;
    final file = await store.fileFor(clip.id);
    if (!_active) return;
    final controller = VideoPlayerController.file(file);
    _clipPlayer = controller;
    try {
      await controller.initialize();
      if (!_active) return;
      if (controller.value.duration <= Duration.zero ||
          controller.value.duration > const Duration(minutes: 5)) {
        throw StateError('Unsupported clip duration');
      }
      setState(() => _clipId = clip.id);
    } catch (_) {
      await _closeClip();
      rethrow;
    }
  }

  Future<void> _deleteClip(PrivateClip clip) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Supprimer ce clip ?'),
        content: const Text('La copie locale Maker Stars sera supprimée. Les fichiers sources ne sont pas modifiés.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Supprimer')),
        ],
      ),
    );
    if (confirmed != true || !_active) return;
    if (_clipId == clip.id) await _closeClip();
    if (!_active) return;
    await widget.clipStore!.delete(clip.id);
    await _refresh();
  }

  Future<void> _edit(VoiceDraft draft) async {
    await _player.stop();
    await _closeClip();
    if (!_active) return;
    final decoder = PrivateAudioDecoder(account: widget.store.userId.toLowerCase(),
      isActive: () => _active && _effectsAvailable);
    final session = VocalEditSession(_mixes, draft.id, decodeM4a: decoder.decode);
    try {
      await session.original();
    } on FormatException {
      if (_active) setState(() => _error = 'Format non compatible avec cet éditeur. Les originaux restent conservés.');
      return;
    }
    if (_active) setState(() { _selected = null; _editor = session; });
  }

  String _backupLabel(String id) {
    if (_syncing == id) return 'Sauvegarde en cours…';
    switch (_backupStates[id]) {
      case BackupStatus.verified: return 'Original sauvegardé (vérifié)';
      case BackupStatus.pending: return 'Sauvegarde à terminer';
      case BackupStatus.retry: return 'Sauvegarde à réessayer';
      case BackupStatus.offline: return 'Connexion indisponible';
      case BackupStatus.disabled: return 'Cloud désactivé';
      case BackupStatus.local: return 'Original sur cet appareil';
      case null: return 'État cloud non vérifié';
    }
  }

  Future<void> _sync(VoiceDraft draft) async {
    if (!_cloudEnabled || !_active) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sauvegarder cet original ?'),
        content: const Text('Une copie privée de ta voix sera envoyée au cloud. Les montages restent sur cet appareil.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Sauvegarder')),
        ],
      ),
    );
    if (confirmed != true || !_active) return;
    await _player.pause();
    if (!_active) return;
    setState(() => _syncing = draft.id);
    try {
      final result = await widget.cloudBackup!.backup(draft.id);
      if (_active) setState(() => _backupStates[draft.id] = result);
    } catch (_) {
      if (_active) setState(() => _backupStates[draft.id] = BackupStatus.retry);
    } finally {
      if (_active) setState(() => _syncing = null);
    }
  }

  Future<void> _checkBackup(VoiceDraft draft) async {
    if (!_cloudEnabled || !_active) return;
    try {
      final result = await widget.cloudBackup!.status(draft.id);
      if (_active) setState(() => _backupStates[draft.id] = result);
    } catch (_) {
      if (_active) setState(() => _backupStates.remove(draft.id));
      rethrow;
    }
  }

  Future<void> _loadRemote({bool reset = true}) async {
    if (!_cloudEnabled || !_active) return;
    final page = await widget.cloudBackup!.listVerified(
      after: reset || _remote.isEmpty ? null : _remote.last.draftId);
    if (!_active) return;
    setState(() {
      _remote = [...if (!reset) ..._remote, ...page];
      _hasMore = page.length == 30;
      _remoteLoaded = true;
    });
  }

  Future<void> _restore(BackupManifest manifest) async {
    if (!_cloudEnabled || !_active) return;
    await _player.pause();
    if (!_active) return;
    final draft = await widget.cloudBackup!.restore(manifest);
    if (!_active) return;
    setState(() => _backupStates[draft.id] = BackupStatus.verified);
    await _refresh();
  }

  Future<void> _play(VoiceDraft draft, {String? versionId}) async {
    await _closeClip();
    if (!_active) return;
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
    try { await _closeClip(); } catch (_) {}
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
    final editor = _editor;
    if (editor != null && widget.store.isCurrentUser()) {
      return VocalEditScreen(session: editor, onBack: () {
        setState(() => _editor = null);
        if (_closed) widget.onBack();
        else _run(_refresh);
      });
    }
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: widget.onBack),
        title: const Text('Mes chansons'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(_cloudEnabled
                ? 'Sauvegarde cloud facultative des originaux. Les montages restent locaux.'
                : 'Originaux et montages privés sur cet appareil. Sauvegarde cloud non disponible.'),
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
                            if (_effectsAvailable)
                              OutlinedButton.icon(onPressed: _busy ? null : () => _run(() => _edit(song.original)),
                                icon: const Icon(Icons.tune), label: const Text('Effets vocaux — essai')),
                            if (_cloudEnabled) ...[
                              ListTile(
                                leading: const Icon(Icons.cloud_outlined),
                                title: Text(_backupLabel(song.original.id)),
                                trailing: IconButton(
                                  tooltip: 'Vérifier la sauvegarde',
                                  onPressed: _busy ? null : () => _run(() => _checkBackup(song.original)),
                                  icon: const Icon(Icons.refresh),
                                ),
                              ),
                              OutlinedButton.icon(
                                onPressed: _busy || _backupStates[song.original.id] == BackupStatus.verified
                                    ? null : () => _run(() => _sync(song.original)),
                                icon: const Icon(Icons.cloud_upload_outlined),
                                label: const Text('Sauvegarder l’original'),
                              ),
                            ],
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
              if (widget.clipStore != null) ...[
                const SizedBox(height: 16),
                Text('Mes clips vidéo', style: Theme.of(context).textTheme.titleLarge),
                if (_clips.isEmpty) const Text('Aucun clip enregistré sur cet appareil.'),
                for (final clip in _clips)
                  Card(child: ListTile(
                    leading: const Icon(Icons.movie_outlined),
                    title: Text('Clip du ${clip.createdAt.toLocal()}'.split('.').first),
                    subtitle: Text('${(clip.sizeBytes / 1024 / 1024).toStringAsFixed(1)} Mio · Privé, local'),
                    onTap: _busy ? null : () => _run(() => _openClip(clip)),
                    trailing: IconButton(
                      tooltip: 'Supprimer le clip',
                      onPressed: _busy ? null : () => _run(() => _deleteClip(clip)),
                      icon: const Icon(Icons.delete_outline),
                    ),
                  )),
                if (_clipId != null && _clipPlayer != null && !_busy)
                  ValueListenableBuilder<VideoPlayerValue>(
                    valueListenable: _clipPlayer!,
                    builder: (context, value, _) {
                      final controller = _clipPlayer;
                      if (controller == null || !value.isInitialized || value.hasError) {
                        return const Text('Lecture vidéo indisponible.');
                      }
                      return Column(children: [
                        AspectRatio(aspectRatio: value.aspectRatio, child: VideoPlayer(controller)),
                        OutlinedButton.icon(
                          onPressed: () => _run(() async {
                            if (value.isPlaying) {
                              await controller.pause();
                            } else {
                              if (value.position >= value.duration) await controller.seekTo(Duration.zero);
                              if (_active) await controller.play();
                            }
                          }),
                          icon: Icon(value.isPlaying ? Icons.pause : Icons.play_arrow),
                          label: Text(value.isPlaying ? 'Pause' : 'Lire le clip'),
                        ),
                        TextButton(onPressed: () => _run(_closeClip), child: const Text('Fermer la vidéo')),
                      ]);
                    },
                  ),
              ],
              if (_cloudEnabled) ...[
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _run(_loadRemote),
                  icon: const Icon(Icons.cloud_download_outlined),
                  label: const Text('Retrouver mes sauvegardes'),
                ),
                if (_remoteLoaded && _remote.isEmpty)
                  const Text('Aucune sauvegarde vérifiée disponible.'),
                for (final manifest in _remote)
                  ListTile(
                    title: Text('Original du ${DateTime.fromMillisecondsSinceEpoch(int.parse(manifest.draftId.substring(0, 13)), isUtc: true).toLocal()}'.split('.').first),
                    subtitle: Text('${(manifest.sizeBytes / 1024).round()} Ko · Original uniquement'),
                    trailing: TextButton(
                      onPressed: _busy ? null : () => _run(() => _restore(manifest)),
                      child: const Text('Restaurer'),
                    ),
                  ),
                if (_hasMore)
                  TextButton(
                    onPressed: _busy ? null : () => _run(() => _loadRemote(reset: false)),
                    child: const Text('Afficher plus'),
                  ),
              ],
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
