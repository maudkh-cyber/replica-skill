// Flutter 3.50 deprecates this import; retain the compatible Material API
// until the replacement package is migrated and tested on both platforms.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef ProfileHomeBuilder = Widget Function(String displayName);

/// Gate the private app until the authenticated member has a server profile.
/// A parent key based on the auth user ID discards old UI on account change.
class ProfileGate extends StatefulWidget {
  const ProfileGate({
    super.key,
    required this.client,
    required this.userId,
    required this.homeBuilder,
  });

  final SupabaseClient client;
  final String userId;
  final ProfileHomeBuilder homeBuilder;

  @override
  State<ProfileGate> createState() => _ProfileGateState();
}

class _ProfileGateState extends State<ProfileGate> {
  final _name = TextEditingController();
  String? _displayName;
  String? _error;
  bool _loading = true;
  bool _loadFailed = false;
  bool _saving = false;

  bool get _sameUser => widget.client.auth.currentUser?.id == widget.userId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!_sameUser) return;
    setState(() {
      _loading = true;
      _loadFailed = false;
      _error = null;
    });
    try {
      final result = await widget.client.rpc('maker_stars_get_profile');
      if (!mounted || !_sameUser) return;
      setState(() => _displayName = result as String?);
    } catch (_) {
      if (mounted && _sameUser) {
        setState(() {
          _loadFailed = true;
          _error = 'Impossible de vérifier ton profil. Réessaie.';
        });
      }
    } finally {
      if (mounted && _sameUser) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    if (_saving || _loading || _loadFailed || !_sameUser) return;
    final value = _name.text.trim();
    if (value.isEmpty || value.runes.length > 80 ||
        RegExp(r'[\x00-\x1f\x7f]').hasMatch(value)) {
      setState(() => _error = 'Choisis un pseudo de 1 à 80 caractères.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final result = await widget.client.rpc(
        'maker_stars_save_profile',
        params: {'p_display_name': value},
      );
      if (!mounted || !_sameUser) return;
      setState(() => _displayName = result as String);
    } catch (_) {
      if (mounted && _sameUser) {
        setState(() => _error = 'Impossible de créer ton profil. Vérifie ton pseudo et réessaie.');
      }
    } finally {
      if (mounted && _sameUser) setState(() => _saving = false);
    }
  }

  Future<void> _signOut() async {
    try {
      await widget.client.auth.signOut();
    } catch (_) {
      if (mounted && _sameUser) {
        setState(() => _error = 'Déconnexion impossible. Réessaie.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_sameUser) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!_loading && !_loadFailed && _displayName != null) {
      return widget.homeBuilder(_displayName!);
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ton profil Maker Stars'),
        actions: [
          IconButton(
            tooltip: 'Se déconnecter',
            onPressed: _saving ? null : _signOut,
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.music_note, size: 56, color: Color(0xFFFFCF78)),
                  const SizedBox(height: 16),
                  if (_loading) const LinearProgressIndicator(),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(_error!),
                    ),
                  if (_loadFailed)
                    FilledButton(
                      onPressed: _loading ? null : _load,
                      child: const Text('Réessayer'),
                    ),
                  if (!_loading && !_loadFailed) ...[
                    Text('Choisis ton nom de scène',
                      style: Theme.of(context).textTheme.headlineSmall),
                    const SizedBox(height: 8),
                    const Text('Ce pseudo pourra être visible dans la communauté. Évite les informations personnelles.'),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _name,
                      enabled: !_saving,
                      maxLength: 80,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(labelText: 'Pseudo'),
                    ),
                    FilledButton(
                      onPressed: _saving ? null : _save,
                      child: Text(_saving ? 'Enregistrement…' : 'Créer mon profil'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
