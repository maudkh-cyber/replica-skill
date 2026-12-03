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

class PreviewHome extends StatefulWidget {
  const PreviewHome({super.key});
  @override
  State<PreviewHome> createState() => _PreviewHomeState();
}

class _PreviewHomeState extends State<PreviewHome> {
  int selected = 0;
  void open(int index) => setState(() => selected = index);

  Widget entry(IconData icon, String title, String detail, int index) =>
    Card(child: ListTile(leading: Icon(icon), title: Text(title),
      subtitle: Text(detail), trailing: const Icon(Icons.chevron_right),
      onTap: () => open(index)));

  Widget info(String title, String detail) => Card(child: Padding(
    padding: const EdgeInsets.all(18), child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [Text(title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8), Text(detail)],
    )));

  List<Widget> content() {
    switch (selected) {
      case 1:
        return [info('Studio de chant', 'La répétition libre et la réécoute sont prévues. Le microphone Web et la sauvegarde des prises ne sont pas encore activés dans cet aperçu.'),
          info('Karaoké', 'Le catalogue et les paroles seront proposés après validation des droits.')];
      case 2:
        return [info('Mes créations', 'Aucun enregistrement dans cet aperçu. Les prises Android ne sont pas importées.'),
          info('Bibliothèque musicale', 'Les favoris, brouillons et duos seront intégrés après validation du stockage Web.')];
      case 3:
        return [info('Maker Stars Solidaire', 'Le chant, le partage et l’entraide au cœur du projet.'),
          info('Associations et accompagnement', 'Partenariats et ateliers à venir. Aucun renseignement de santé demandé.'),
          info('Projets solidaires', 'Les cagnottes ne sont pas encore activées.')];
      default:
        return [
          const Icon(Icons.music_note, size: 72, color: MakerStarsTheme.gold),
          const SizedBox(height: 12),
          Text('Chaque voix mérite de briller', textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 16),
          FilledButton.icon(onPressed: () => open(1), icon: const Icon(Icons.mic),
            label: const Text('Chanter — découvrir le studio')),
          const SizedBox(height: 12),
          entry(Icons.library_music, 'Mes créations', 'Découvrir la bibliothèque', 2),
          entry(Icons.favorite_outline, 'Espace Solidaire', 'Découvrir le projet', 3),
          info('Communauté et Premium', 'Duos, concours et abonnements à venir. Aucun paiement activé.'),
        ];
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Maker Stars')),
    body: SafeArea(child: Center(child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 720),
      child: ListView(padding: const EdgeInsets.all(20), children: [
        const Text('Aperçu Web • sans compte • aucune donnée envoyée',
          textAlign: TextAlign.center),
        const SizedBox(height: 16),
        ...content(),
      ]),
    ))),
    bottomNavigationBar: NavigationBar(selectedIndex: selected,
      onDestinationSelected: open, destinations: const [
        NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Accueil'),
        NavigationDestination(icon: Icon(Icons.mic_none), label: 'Studio'),
        NavigationDestination(icon: Icon(Icons.library_music_outlined), label: 'Créations'),
        NavigationDestination(icon: Icon(Icons.favorite_outline), label: 'Solidaire'),
      ]),
  );
}
