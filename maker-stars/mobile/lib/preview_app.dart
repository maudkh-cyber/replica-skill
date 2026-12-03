// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'maker_stars_theme.dart';
import 'features/studio/studio_screen.dart';
import 'features/studio/voice_drafts_screen.dart';
import 'features/studio/voice_draft_store.dart';
import 'features/karaoke/karaoke_screen.dart';

/// Local preview never impersonates an authenticated online account.
class PreviewApp extends StatelessWidget {
  const PreviewApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Maker Stars',
        debugShowCheckedModeBanner: false,
        theme: MakerStarsTheme.dark,
        home: const PreviewHome(),
      );
}

class PreviewHome extends StatefulWidget {
  const PreviewHome({super.key});
  @override
  State<PreviewHome> createState() => _PreviewHomeState();
}

class _PreviewHomeState extends State<PreviewHome> {
  int _screen = 0;
  late final VoiceDraftStore _store = VoiceDraftStore(
    userId: '00000000-0000-0000-0000-000000000000',
    isCurrentUser: () => mounted,
  );

  void _home() => setState(() => _screen = 0);

  @override
  Widget build(BuildContext context) {
    if (_screen == 1) {
      return StudioScreen(store: _store, onBack: _home);
    }
    if (_screen == 2) {
      return VoiceDraftsScreen(store: _store, onBack: _home);
    }
    if (_screen == 3) {
      return KaraokeScreen(onBack: _home);
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Maker Stars')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const Icon(Icons.music_note, size: 72, color: MakerStarsTheme.gold),
            const SizedBox(height: 12),
            Text('Chaque voix mérite de briller',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 16),
            const Card(child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('Version découverte hors ligne. Aucun compte en ligne. '
                'Tes prises restent sur cet appareil, sans synchronisation. '
                'Toute personne ayant accès à cette application peut ouvrir les prises de ce mode. '
                'N’enregistre pas de contenu sensible.'),
            )),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () => setState(() => _screen = 1),
              icon: const Icon(Icons.mic),
              label: const Text('Chanter — répétition libre'),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => setState(() => _screen = 2),
              icon: const Icon(Icons.library_music),
              label: const Text('Mes créations vocales'),
            ),
            const SizedBox(height: 20),
            Card(child: ListTile(
              leading: const Icon(Icons.queue_music),
              title: const Text('Catalogue et karaoké'),
              subtitle: const Text('Découvrir une chanson originale.'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => setState(() => _screen = 3),
            )),
            const Card(child: ListTile(
              leading: Icon(Icons.favorite_outline),
              title: Text('Maker Stars Solidaire'),
              subtitle: Text('À venir : associations, accompagnement et projets solidaires.'),
            )),
            const Card(child: ListTile(
              leading: Icon(Icons.star_outline),
              title: Text('Maker Stars Premium'),
              subtitle: Text('À venir : fonctionnalités avancées. Aucun paiement activé.'),
            )),
          ],
        ),
      ),
    );
  }
}

