// Flutter 3.50 deprecates this import; retain the compatible Material API
// until the replacement package is migrated and tested on both platforms.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'maker_stars_theme.dart';
import 'widgets/maker_stars_hero.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'features/auth/auth_screen.dart';
import 'features/auth/profile_gate.dart';
import 'features/library/library_screen.dart';
import 'features/library/cloud_backup_repository.dart';
import 'features/library/private_clip_store.dart';
import 'features/catalog/catalog_screen.dart';
import 'features/studio/studio_screen.dart';
import 'features/studio/private_video_import.dart';
import 'features/studio/private_video_studio.dart';
import 'features/studio/voice_draft_store.dart';
import 'features/studio/voice_drafts_screen.dart';

class MakerStarsApp extends StatelessWidget {
  const MakerStarsApp({super.key, required this.client});
  final SupabaseClient client;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Maker Stars',
      debugShowCheckedModeBanner: false,
      theme: MakerStarsTheme.dark,
      home: StreamBuilder<AuthState>(
        stream: client.auth.onAuthStateChange,
        builder: (context, snapshot) {
          final user = client.auth.currentUser;
          if (user == null) return AuthScreen(client: client);
          return ProfileGate(
            key: ValueKey(user.id),
            client: client,
            userId: user.id,
            homeBuilder: (name) => MakerStarsHome(
              client: client, displayName: name,
            ),
          );
        },
      ),
    );
  }
}

class MakerStarsHome extends StatefulWidget {
  const MakerStarsHome({super.key, required this.client, required this.displayName});
  final SupabaseClient client;
  final String displayName;

  @override
  State<MakerStarsHome> createState() => _MakerStarsHomeState();
}

class _MakerStarsHomeState extends State<MakerStarsHome> {
  bool _showLibrary = false;
  bool _showCatalog = false;
  bool _showStudio = false;
  bool _showDrafts = false;
  bool _showVideo = false;
  static const _videoBeta = kDebugMode && bool.fromEnvironment('MS_VIDEO_BETA');
  bool get _videoAvailable => _videoBeta && defaultTargetPlatform == TargetPlatform.android;
  late final PrivateVideoImport _videoImporter;
  late final VoiceDraftStore _draftStore;
  late final PrivateClipStore _clipStore;
  late final CloudBackupRepository _cloudBackup;

  @override
  void initState() {
    super.initState();
    final userId = widget.client.auth.currentUser?.id ?? '';
    _draftStore = VoiceDraftStore(
      userId: userId,
      isCurrentUser: () => widget.client.auth.currentUser?.id == userId,
    );
    _clipStore = PrivateClipStore(userId: userId, isCurrentUser: _draftStore.isCurrentUser);
    _videoImporter = PrivateVideoImport(userId: userId,
      isCurrentUser: _draftStore.isCurrentUser, enabled: _videoAvailable);
    _cloudBackup = CloudBackupRepository(widget.client, _draftStore,
      enabled: const bool.fromEnvironment('MS_BACKUP_BETA', defaultValue: false));
  }

  @override
  Widget build(BuildContext context) {
    if (_videoAvailable && _showVideo) {
      return PrivateVideoStudio(
        importer: _videoImporter,
        clipStore: _clipStore,
        onBack: () => setState(() => _showVideo = false),
      );
    }
    if (_showDrafts) {
      return VoiceDraftsScreen(store: _draftStore, cloudBackup: _cloudBackup,
        clipStore: _videoAvailable ? _clipStore : null, onBack: () {
        setState(() => _showDrafts = false);
      });
    }
    if (_showStudio) {
      return StudioScreen(store: _draftStore, onBack: () {
        setState(() => _showStudio = false);
      });
    }
    if (_showCatalog) {
      return CatalogScreen(client: widget.client, onBack: () {
        setState(() => _showCatalog = false);
      });
    }
    if (_showLibrary) {
      return LibraryScreen(client: widget.client, onBack: () {
        setState(() => _showLibrary = false);
      });
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Maker Stars'),
        actions: [
          IconButton(
            tooltip: 'Se déconnecter',
            onPressed: () async {
              try {
                await widget.client.auth.signOut();
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Déconnexion impossible.')),
                  );
                }
              }
            },
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text('Bienvenue, ${widget.displayName}', textAlign: TextAlign.center),
          const SizedBox(height: 16),
          MakerStarsHero(
            onSing: () => setState(() => _showStudio = true),
            actionLabel: 'Chanter — répétition libre',
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: () => setState(() => _showCatalog = true),
            icon: const Icon(Icons.search),
            label: const Text('Découvrir les chansons'),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () => setState(() => _showLibrary = true),
            icon: const Icon(Icons.library_music),
            label: const Text('Ma bibliothèque'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => setState(() => _showDrafts = true),
            icon: const Icon(Icons.mic_none),
            label: const Text('Mes chansons'),
          ),
          if (_videoAvailable) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => setState(() => _showVideo = true),
              icon: const Icon(Icons.videocam_outlined),
              label: const Text('Studio vidéo — essai'),
            ),
          ],
          const SizedBox(height: 24),
          const Card(child: ListTile(
            leading: Icon(Icons.favorite_outline),
            title: Text('Maker Stars Solidaire'),
            subtitle: Text('Espace en cours de développement.'),
          )),
          Card(child: ListTile(
            leading: const Icon(Icons.mic_none),
            title: const Text('Studio de chant'),
            subtitle: const Text('Répétition privée et réécoute de ta voix.'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => setState(() => _showStudio = true),
          )),
        ],
      ),
    );
  }
}
