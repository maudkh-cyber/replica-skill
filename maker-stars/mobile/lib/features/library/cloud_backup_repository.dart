import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../studio/voice_draft_store.dart';

enum BackupStatus { local, pending, verified, retry, offline, disabled }

class BackupManifest {
  BackupManifest.fromJson(Map<String, dynamic> row)
      : draftId = row['draft_id'] as String,
        format = row['file_format'] as String,
        sizeBytes = row['size_bytes'] as int,
        digest = row['sha256'] as String {
    if (!RegExp(r'^[0-9]{13}-[a-f0-9]{32}$').hasMatch(draftId) ||
        !['wav', 'm4a'].contains(format) ||
        sizeBytes < 1 || sizeBytes > VoiceDraftStore.maxBytes ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(digest)) {
      throw const FormatException('Invalid backup metadata');
    }
  }

  final String draftId, format, digest;
  final int sizeBytes;

  bool matches(Uint8List bytes) =>
      bytes.length == sizeBytes && sha256.convert(bytes).toString() == digest;
}

/// Explicitly opt-in, disabled in normal builds until staging tests pass.
/// No service credentials or arbitrary object paths are accepted.
class CloudBackupRepository {
  CloudBackupRepository(this.client, this.store, {this.enabled = false});
  final SupabaseClient client;
  final VoiceDraftStore store;
  final bool enabled;
  static const bucket = 'maker-stars-voice-backups';
  bool _busy = false;

  void _guard() {
    if (!enabled || !store.isCurrentUser() ||
        client.auth.currentUser?.id != store.userId ||
        client.auth.currentSession == null) {
      throw StateError('Backup unavailable');
    }
  }

  Future<BackupStatus> status(String draftId) async {
    if (!enabled) return BackupStatus.disabled;
    _guard();
    if (!RegExp(r'^[0-9]{13}-[a-f0-9]{32}$').hasMatch(draftId)) {
      throw ArgumentError('Invalid draft ID');
    }
    final rows = await client.rpc('maker_stars_backup_details',
        params: {'p_draft_id': draftId}) as List;
    _guard();
    if (rows.isEmpty) return BackupStatus.local;
    return (rows.single as Map)['verified_at'] == null
        ? BackupStatus.pending : BackupStatus.verified;
  }

  Future<BackupStatus> backup(String draftId) async {
    if (!enabled) return BackupStatus.disabled;
    _guard();
    if (_busy) throw StateError('Backup already running');
    _busy = true;
    try {
      final file = await store.fileFor(draftId);
      _guard();
      final size = await file.length();
      if (size < 1 || size > VoiceDraftStore.maxBytes) {
        throw StateError('Invalid audio size');
      }
      final bytes = await file.readAsBytes();
      _guard();
      if (bytes.length != size) throw StateError('Changed audio');
      final format = file.path.endsWith('.wav') ? 'wav' : 'm4a';
      final hash = sha256.convert(bytes).toString();
      final reservation = await client.rpc('maker_stars_reserve_backup',
        params: {'p_draft_id': draftId, 'p_file_format': format,
          'p_size_bytes': size, 'p_sha256': hash});
      _guard();
      if (reservation == 'verified') return BackupStatus.verified;
      if (reservation != 'pending') throw StateError('Invalid reservation');

      // Try verification first: an earlier transfer may have completed
      // before its response reached the device. Never overwrite an original.
      if (await _verify(draftId)) return BackupStatus.verified;
      _guard();
      try {
        await client.functions.invoke('upload-personal-backup',
          queryParameters: {'draft_id': draftId},
          body: bytes,
          headers: {'Content-Type': 'application/octet-stream',
            'Authorization': 'Bearer ${client.auth.currentSession!.accessToken}'});
      } on FunctionException {
        // A conflict or a lost response must still be independently verified.
      }
      _guard();
      return await _verify(draftId) ? BackupStatus.verified : BackupStatus.retry;
    } finally {
      _busy = false;
    }
  }

  Future<bool> _verify(String draftId) async {
    _guard();
    try {
      final result = await client.functions.invoke('verify-personal-backup',
        queryParameters: {'draft_id': draftId},
        headers: {'Authorization': 'Bearer ${client.auth.currentSession!.accessToken}'});
      _guard();
      return result.status == 200 && result.data is Map &&
          (result.data as Map)['status'] == 'verified';
    } on FunctionException {
      _guard();
      return false;
    }
  }

  Future<List<BackupManifest>> listVerified({String? after}) async {
    _guard();
    final rows = await client.rpc('maker_stars_list_verified_backups',
      params: {'p_after_draft_id': after, 'p_limit': 30}) as List;
    _guard();
    return List.unmodifiable(rows.map((row) =>
        BackupManifest.fromJson(Map<String, dynamic>.from(row as Map))));
  }

  /// Returns verified bytes only. The caller must commit them atomically to
  /// the account's private draft store without overwriting an existing ID.
  Future<Uint8List> downloadVerified(BackupManifest manifest) async {
    _guard();
    final path = '${store.userId.toLowerCase()}/${manifest.draftId}.${manifest.format}';
    final bytes = await client.storage.from(bucket).download(path);
    _guard();
    if (!manifest.matches(bytes)) throw StateError('Backup integrity failed');
    return bytes;
  }
  Future<VoiceDraft> restore(BackupManifest manifest) async {
    _guard();
    if (_busy) throw StateError('Backup already running');
    _busy = true;
    try {
      final bytes = await downloadVerified(manifest);
      _guard();
      final draft = await store.restoreVerified(id: manifest.draftId,
        format: manifest.format, bytes: bytes, expectedSize: manifest.sizeBytes,
        expectedHash: manifest.digest);
      _guard();
      return draft;
    } finally {
      _busy = false;
    }
  }

}
