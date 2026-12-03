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

class _ClefPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 64, size.height / 64);
    final ink = Paint()
      ..color = MakerStarsTheme.gold
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final clef = Path()
      ..moveTo(30, 49)
      ..cubicTo(14, 53, 9, 36, 20, 26)
      ..cubicTo(28, 18, 45, 10, 36, 5)
      ..cubicTo(28, 0, 27, 16, 29, 27)
      ..lineTo(36, 53)
      ..cubicTo(39, 65, 20, 65, 22, 56);
    canvas.drawPath(clef, ink);
    canvas.drawPath(Path()..moveTo(30, 39)
      ..cubicTo(19, 34, 30, 23, 40, 30)
      ..cubicTo(50, 37, 43, 48, 32, 48), ink);
    final star = Path()..moveTo(52, 8)..lineTo(54, 14)
      ..lineTo(60, 16)..lineTo(54, 18)..lineTo(52, 24)
      ..lineTo(50, 18)..lineTo(44, 16)..lineTo(50, 14)..close();
    canvas.drawPath(star, Paint()..color = MakerStarsTheme.gold);
    canvas.restore();
  }
  @override
  bool shouldRepaint(covariant _ClefPainter oldDelegate) => false;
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

  void _open(int screen) => setState(() => _screen = screen);

  Widget tile(IconData icon, String title, String detail, int screen,
      {Color accent = MakerStarsTheme.orchid}) => Card(
    color: MakerStarsTheme.surface,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20),
      side: BorderSide(color: accent.withAlpha(55))),
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      leading: Container(width: 44, height: 44,
        decoration: BoxDecoration(color: accent.withAlpha(25),
          borderRadius: BorderRadius.circular(12)),
        child: Icon(icon, color: accent)),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(detail),
      trailing: Icon(Icons.chevron_right, color: accent),
      onTap: () => _open(screen),
    ),
  );

  Widget info(String title, String detail) => Card(
    color: MakerStarsTheme.surface,
    child: ListTile(title: Text(title), subtitle: Text(detail)),
  );

  Widget section(String title) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 8),
    child: Text(title, style: Theme.of(context).textTheme.titleLarge),
  );

  List<Widget> _content() {
    switch (_screen) {
      case 4:
        return [section('Communauté'),
          info('La scène des artistes', 'Les publications et interactions ne sont pas encore activées.'),
          tile(Icons.people_outline, 'Duos', 'Chanter ensemble', 9),
          tile(Icons.emoji_events_outlined, 'Concours Maker Stars', 'Rendez-vous mensuels', 8),
          tile(Icons.favorite_outline, 'Maker Stars Solidaire', 'Musique et entraide', 6, accent: MakerStarsTheme.gold)];
      case 5:
        return [section('Profil'),
          info('Mode découverte', 'Aucun compte connecté.'),
          tile(Icons.library_music_outlined, 'Mes créations vocales', 'Brouillons sur cet appareil', 2),
          info('Maker Stars Premium', 'Aucun paiement activé.')];
      case 6:
        return [section('Maker Stars Solidaire'),
          info('La musique rapproche', 'Le chant, le partage et l’entraide.'),
          info('Associations et accompagnement', 'Partenariats et ateliers à venir. Aucun renseignement de santé demandé.'),
          info('Projets solidaires', 'Les cagnottes ne sont pas encore activées.')];
      case 7:
        return [section('Studio Acoustique'),
          info('Guitare et piano', 'Les instruments et accompagnements sont à venir.'),
          tile(Icons.mic, 'Répétition libre', 'Enregistrer ta voix', 1)];
      case 8:
        return [section('Concours Maker Stars'),
          info('Un concours chaque mois', 'Participation ouverte à tous, notation mixte et récompenses en étoiles. Aucune inscription ouverte.')];
      case 9:
        return [section('Duos'),
          info('Deux voix, une passion', 'Les invitations et enregistrements collaboratifs sont à venir.')];
      default:
        return [
          const Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Bienvenue sur ta scène'),
              Text('À toi de briller !', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
            ])),
            CircleAvatar(backgroundColor: Color(0xFF463651),
              child: Icon(Icons.person_outline, color: MakerStarsTheme.orchid)),
          ]),
          const SizedBox(height: 12),
          const Text('Version découverte hors ligne. Les prises restent sur cet appareil et sont accessibles à toute personne utilisant ce mode. Aucun contenu sensible.', style: TextStyle(fontSize: 12)),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [Color(0xFF463651), Color(0xFF30263F)],
                begin: Alignment.topLeft, end: Alignment.bottomRight),
              borderRadius: BorderRadius.circular(26),
              border: Border.all(color: MakerStarsTheme.orchid.withAlpha(75)),
            ),
            child: Column(children: [
              const Icon(Icons.auto_awesome, color: MakerStarsTheme.gold, size: 28),
              const SizedBox(height: 10),
              Text('Chaque voix mérite de briller', textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w600)),
              const SizedBox(height: 10),
              const Text('Chante, crée et partage ta passion.', textAlign: TextAlign.center),
              const SizedBox(height: 16),
              SizedBox(width: double.infinity, child: FilledButton.icon(
                onPressed: () => _open(1), icon: const Icon(Icons.mic),
                label: const Text('Chanter — répétition libre'))),
            ]),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(onPressed: () => _open(2), icon: const Icon(Icons.library_music),
            label: const Text('Mes créations vocales')),
          section('Ton univers musical'),
          tile(Icons.queue_music, 'Catalogue et karaoké', 'Découvrir une chanson originale', 3),
          tile(Icons.piano, 'Studio Acoustique', 'Guitare, piano et créations originales', 7),
          tile(Icons.emoji_events_outlined, 'Concours Maker Stars', 'Des étoiles à gagner', 8, accent: MakerStarsTheme.gold),
          tile(Icons.people_outline, 'Communauté musicale', 'Rencontrer les artistes', 4),
          section('Chanter pour rapprocher'),
          tile(Icons.favorite_outline, 'Maker Stars Solidaire', 'Partage, associations et accompagnement', 6, accent: MakerStarsTheme.gold),
          const SizedBox(height: 10),

        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_screen == 1) return StudioScreen(store: _store, onBack: _home);
    if (_screen == 2) return VoiceDraftsScreen(store: _store, onBack: _home);
    if (_screen == 3) return KaraokeScreen(onBack: _home);
    return Scaffold(
      appBar: AppBar(
        leading: _screen != 0 ? BackButton(onPressed: _home) : null,
        title: Row(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(width: 34, height: 34, child: CustomPaint(painter: _ClefPainter())),
          const SizedBox(width: 8),
          const Text('Maker Stars', style: TextStyle(fontWeight: FontWeight.bold)),
        ]),
      ),
      body: SafeArea(child: Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(key: ValueKey(_screen),
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
          children: _content()),
      ))),
      bottomNavigationBar: NavigationBar(
        height: 72,
        backgroundColor: MakerStarsTheme.surface,
        indicatorColor: const Color(0xFF554466),
        selectedIndex: _screen == 4 || _screen == 8 || _screen == 9 ? 3 : _screen == 5 ? 4 : _screen == 7 ? 2 : 0,
        onDestinationSelected: (index) => _open(const [0, 3, 1, 4, 5][index]),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Accueil'),
          NavigationDestination(icon: Icon(Icons.mic_none), label: 'Chanter'),
          NavigationDestination(icon: Icon(Icons.graphic_eq), label: 'Studio'),
          NavigationDestination(icon: Icon(Icons.people_outline), label: 'Communauté'),
          NavigationDestination(icon: Icon(Icons.person_outline), label: 'Profil'),
        ],
      ),
    );
  }
}
