// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'maker_stars_theme.dart';

void main() => runApp(const MakerStarsWebPreview());

class MakerStarsWebPreview extends StatelessWidget {
  const MakerStarsWebPreview({super.key});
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
  int selected = 0;
  static const _muted = Color(0xFFCEC0D9);
  static const _rose = Color(0xFFDAA5C2);
  void open(int index) => setState(() => selected = index);
  int get tab => selected < 5 ? selected : selected == 6 ? 4 : selected == 7 ? 2 : selected == 9 ? 1 : selected == 10 ? 3 : 0;

  Widget entry(IconData icon, String title, String detail, int index, {Color accent = MakerStarsTheme.orchid}) =>
    Card(
      color: MakerStarsTheme.surface,
      margin: const EdgeInsets.symmetric(vertical: 5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: accent.withAlpha(55))),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        leading: Container(width: 46, height: 46,
          decoration: BoxDecoration(color: accent.withAlpha(25), borderRadius: BorderRadius.circular(14)),
          child: Icon(icon, color: accent)),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(detail, style: const TextStyle(color: _muted)),
        trailing: Icon(Icons.chevron_right, color: accent),
        onTap: () => open(index),
      ),
    );

  Widget info(String title, String detail) => Card(
    color: MakerStarsTheme.surface,
    child: Padding(padding: const EdgeInsets.all(18), child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [Text(title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8), Text(detail, style: const TextStyle(color: _muted))],
    )));

  Widget heading(String text) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 8),
    child: Text(text, style: Theme.of(context).textTheme.titleLarge),
  );

  Widget hero() => Container(
    padding: const EdgeInsets.all(22),
    decoration: BoxDecoration(
      gradient: const LinearGradient(colors: [Color(0xFF463651), Color(0xFF30263F)],
        begin: Alignment.topLeft, end: Alignment.bottomRight),
      borderRadius: BorderRadius.circular(26),
      border: Border.all(color: MakerStarsTheme.orchid.withAlpha(75)),
    ),
    child: Column(children: [
      const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(Icons.auto_awesome, color: MakerStarsTheme.gold, size: 19),
        SizedBox(width: 8),
        Text('TA VOIX, TON UNIVERS', style: TextStyle(color: MakerStarsTheme.gold,
          fontSize: 11, letterSpacing: 1.8, fontWeight: FontWeight.bold)),
      ]),
      const SizedBox(height: 12),
      Text('Chaque voix mérite de briller', textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w600)),
      const SizedBox(height: 10),
      const Text('Chante, crée et partage ta passion.', style: TextStyle(color: _muted),
        textAlign: TextAlign.center),
      const SizedBox(height: 18),
      SizedBox(width: double.infinity, child: FilledButton.icon(
        style: FilledButton.styleFrom(backgroundColor: MakerStarsTheme.orchid,
          foregroundColor: MakerStarsTheme.background),
        onPressed: () => open(2), icon: const Icon(Icons.mic),
        label: const Text('Chanter — découvrir le studio'))),
    ]),
  );

  List<Widget> content() {
    switch (selected) {
      case 1:
        return [heading('Chanter'), entry(Icons.mic, 'Studio de chant', 'Répétition libre', 2),
          entry(Icons.queue_music, 'Découvertes musicales', 'Catalogue à venir', 9),
          entry(Icons.people_outline, 'Duos', 'Chanter ensemble', 10)];
      case 2:
        return [heading('Studio de chant'),
          info('Répétition libre', 'Le microphone Web et la réécoute ne sont pas encore activés dans cet aperçu.'),
          entry(Icons.piano, 'Studio Acoustique', 'Guitare, piano et créations originales', 7),
          entry(Icons.library_music_outlined, 'Mes créations', 'Bibliothèque personnelle', 6),
          TextButton.icon(onPressed: () => open(5), icon: const Icon(Icons.favorite_outline), label: const Text('Solidaire'))];
      case 3:
        return [heading('Communauté'),
          info('La scène des artistes', 'Le fil musical, les publications et les interactions seront ajoutés après validation.'),
          entry(Icons.people_outline, 'Duos', 'Rencontres musicales', 10),
          entry(Icons.emoji_events_outlined, 'Concours Maker Stars', 'Rendez-vous mensuels', 8),
          entry(Icons.favorite_outline, 'Espace Solidaire', 'Musique et entraide', 5, accent: MakerStarsTheme.gold)];
      case 4:
        return [heading('Profil'),
          info('Mode découverte', 'Aucun compte connecté, aucun paiement activé.'),
          entry(Icons.library_music_outlined, 'Mes créations', 'Enregistrements, brouillons, duos et favoris', 6),
          info('Maker Stars Premium', 'Abonnements et avantages à venir.')];
      case 5:
        return [heading('Maker Stars Solidaire'),
          info('La musique rapproche', 'Le chant, le partage et l’entraide au cœur du projet.'),
          info('Associations et accompagnement', 'Partenariats et ateliers à venir. Aucun renseignement de santé demandé.'),
          info('Projets solidaires', 'Les cagnottes ne sont pas encore activées.'),
          TextButton.icon(onPressed: () => open(6), icon: const Icon(Icons.library_music), label: const Text('Créations'))];
      case 6:
        return [heading('Bibliothèque musicale'),
          info('Mes enregistrements', 'Aucune prise disponible dans cet aperçu.'),
          info('Mes brouillons', 'Sauvegarde Web à venir.'),
          info('Mes duos', 'Créations collaboratives à venir.'),
          info('Mes favoris', 'Catalogue non connecté.')];
      case 7:
        return [heading('Studio Acoustique'),
          info('Guitare et piano', 'Accompagnements et créations originales à venir. Aucun instrument virtuel actif.')];
      case 8:
        return [heading('Concours Maker Stars'),
          info('Un concours chaque mois', 'Participation ouverte à tous, notation mixte et récompenses en étoiles. Aucune inscription ouverte dans cet aperçu.')];
      case 9:
        return [heading('Découvertes musicales'),
          info('Catalogue de karaoké', 'Les accompagnements et les paroles seront disponibles après validation des droits.')];
      case 10:
        return [heading('Duos'),
          info('Deux voix, une passion', 'Les invitations et les enregistrements collaboratifs ne sont pas encore actifs.')];
      default:
        return [
          const Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Bienvenue sur ta scène', style: TextStyle(color: _muted)),
              Text('À toi de briller !', style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold)),
            ])),
            CircleAvatar(backgroundColor: Color(0xFF463651),
              child: Icon(Icons.person_outline, color: MakerStarsTheme.orchid)),
          ]),
          const SizedBox(height: 18),
          hero(),
          heading('Ton univers musical'),
          entry(Icons.piano, 'Studio Acoustique', 'Guitare, piano, créations originales', 7),
          entry(Icons.emoji_events_outlined, 'Concours Maker Stars', 'Des étoiles à gagner', 8, accent: MakerStarsTheme.gold),
          entry(Icons.queue_music, 'Découvertes musicales', 'Explorer de nouveaux titres', 9),
          entry(Icons.people_outline, 'Communauté', 'Rencontrer les artistes', 3, accent: _rose),
          entry(Icons.library_music_outlined, 'Ma bibliothèque', 'Enregistrements et favoris', 6),
          heading('Chanter pour rapprocher'),
          entry(Icons.favorite_outline, 'Maker Stars Solidaire', 'Partage, associations et accompagnement', 5, accent: MakerStarsTheme.gold),
        ];
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: selected > 4 ? BackButton(onPressed: () => open(0)) : null,
      title: Row(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(width: 34, height: 34, child: CustomPaint(painter: _ClefPainter())),
        const SizedBox(width: 9),
        const Text('Maker Stars', style: TextStyle(fontWeight: FontWeight.w700, letterSpacing: .5)),
      ]),
      actions: [IconButton(tooltip: 'Profil', onPressed: () => open(4),
        icon: const Icon(Icons.account_circle_outlined))],
    ),
    body: SafeArea(child: Center(child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 720),
      child: ListView(key: ValueKey(selected), padding: const EdgeInsets.fromLTRB(18, 12, 18, 24), children: [
        const Text('APERÇU WEB • SANS COMPTE', textAlign: TextAlign.center,
          style: TextStyle(color: _muted, fontSize: 10, letterSpacing: 1.2)),
        const SizedBox(height: 14),
        ...content(),
      ]),
    ))),
    bottomNavigationBar: NavigationBar(
      height: 72,
      backgroundColor: MakerStarsTheme.surface,
      indicatorColor: const Color(0xFF554466),
      selectedIndex: tab,
      onDestinationSelected: open,
      destinations: const [
        NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Accueil'),
        NavigationDestination(icon: Icon(Icons.mic_none), label: 'Chanter'),
        NavigationDestination(icon: Icon(Icons.graphic_eq), label: 'Studio'),
        NavigationDestination(icon: Icon(Icons.people_outline), label: 'Communauté'),
        NavigationDestination(icon: Icon(Icons.person_outline), label: 'Profil'),
      ]),
  );
}
