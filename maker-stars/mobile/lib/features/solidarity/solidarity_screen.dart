// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../maker_stars_theme.dart';
import 'solidarity_review_screen.dart';

class SolidarityScreen extends StatefulWidget {
  const SolidarityScreen({super.key, required this.client, required this.onBack});
  final SupabaseClient client;
  final VoidCallback onBack;

  @override
  State<SolidarityScreen> createState() => _SolidarityScreenState();
}

class _SolidarityScreenState extends State<SolidarityScreen> {
  late final String? _user;
  List<Map<String, dynamic>> _partners = [];
  List<Map<String, dynamic>> _workshops = [];
  List<Map<String, dynamic>> _registrations = [];
  static const _activityLabels = <String, String>{
    'chant': 'Chant',
    'creation_musicale': 'Création musicale',
    'partage': 'Partage et rencontres',
    'webinaire': 'Webinaires',
  };
  Set<String> _selected = {};
  Set<String> _savedPreferences = {};
  List<Map<String, dynamic>> _recommendations = [];
  bool _loaded = false;
  bool _reviewer = false;
  bool _busy = false;
  String? _error;
  bool get _active => mounted && _user != null &&
      widget.client.auth.currentUser?.id == _user;

  @override
  void initState() {
    super.initState();
    _user = widget.client.auth.currentUser?.id;
    _run(_reload);
  }

  Future<void> _run(Future<void> Function() action) async {
    if (!_active || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (_) {
      if (_active) {
        setState(() {
          _error = 'Opération non confirmée. Actualise pour vérifier ton inscription.';
          _partners = [];
          _workshops = [];
          _registrations = [];
          _selected = {};
          _savedPreferences = {};
          _recommendations = [];
          _loaded = false;
          _reviewer = false;
        });
      }
    } finally {
      if (_active) setState(() => _busy = false);
    }
  }

  Future<List<Map<String, dynamic>>> _read(String function) async {
    if (!_active) return [];
    final result = await widget.client.rpc(function);
    if (!_active) return [];
    return (result as List).map((row) =>
        Map<String, dynamic>.from(row as Map)).toList(growable: false);
  }

  Future<void> _reload() async {
    final partners = await _read('maker_stars_solidarity_partners');
    final workshops = await _read('maker_stars_solidarity_workshops');
    final registrations = await _read('maker_stars_solidarity_my_registrations');
    if (!_active) return;
    final rawPreferences = await widget.client.rpc('maker_stars_solidarity_get_preferences');
    if (!_active) return;
    final preferences = (rawPreferences as List).cast<String>().toSet();
    if (preferences.any((value) => !_activityLabels.containsKey(value))) {
      throw StateError('Unknown activity preference');
    }
    final recommendations = await _read('maker_stars_solidarity_recommendations');
    if (!_active) return;
    final reviewer = await widget.client.rpc('maker_stars_solidarity_is_reviewer');
    if (_active) {
      setState(() {
        _loaded = true;
        _reviewer = reviewer == true;
        _savedPreferences = preferences;
        _selected = {...preferences};
        _recommendations = recommendations;
        _partners = partners;
        _workshops = workshops;
        _registrations = registrations;
      });
    }
  }

  Future<void> _change(String id, bool join) async {
    if (!_active) return;
    final result = await widget.client.rpc('maker_stars_solidarity_register',
      params: {'p_workshop_id': id, 'p_join': join});
    if (!_active) return;
    if (result != join) throw StateError('Unexpected registration state');
    await _reload();
  }

  Future<void> _savePreferences(Set<String> choices) async {
    if (!_active) return;
    final result = await widget.client.rpc('maker_stars_solidarity_set_preferences',
      params: {'p_categories': choices.toList(growable: false)});
    if (!_active) return;
    final saved = (result as List).cast<String>().toSet();
    if (saved.length != choices.length || !saved.containsAll(choices)) {
      throw StateError('Unexpected preferences');
    }
    await _reload();
  }

  bool get _changed => _selected.length != _savedPreferences.length ||
      !_selected.containsAll(_savedPreferences);

  String _date(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (date == null) return 'Date indisponible';
    final local = MaterialLocalizations.of(context);
    return '${local.formatCompactDate(date)} · ${local.formatTimeOfDay(TimeOfDay.fromDateTime(date))}';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: BackButton(onPressed: widget.onBack),
      title: const Text('Maker Stars Solidaire'),
    ),
    body: SafeArea(child: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Icon(Icons.favorite_outline, color: MakerStarsTheme.gold, size: 52),
        Text('La musique rapproche', textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 12),
        const Text('Ateliers de chant, partage et accompagnement. '
          'Tu choisis librement de participer. Aucun renseignement de santé demandé. '
          'Cet espace ne remplace pas un suivi médical.'),
        const SizedBox(height: 16),
        if (!_active)
          const Text('Session terminée. Retourne à l’accueil.')
        else ...[
          if (_busy) const LinearProgressIndicator(),
          if (_error != null) Text(_error!),
          OutlinedButton.icon(
            onPressed: _busy ? null : () => _run(_reload),
            icon: const Icon(Icons.refresh), label: const Text('Actualiser')),
          if (_reviewer)
            OutlinedButton.icon(
              onPressed: _busy ? null : () async {
                await Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => SolidarityReviewScreen(client: widget.client)));
                if (_active) await _run(_reload);
              },
              icon: const Icon(Icons.verified_user_outlined),
              label: const Text('Supervision solidaire — responsables')),
          if (_loaded) ...[
            Card(child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Mes envies solidaires', style: Theme.of(context).textTheme.titleLarge),
                const Text('Choisis les activités que tu souhaites découvrir. '
                  'Les suggestions reposent uniquement sur ces choix. '
                  'Rien n’est enregistré avant ton accord.'),
                const SizedBox(height: 8),
                for (final entry in _activityLabels.entries)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(entry.value),
                    value: _selected.contains(entry.key),
                    onChanged: _busy ? null : (checked) {
                      setState(() {
                        if (checked == true) {
                          _selected.add(entry.key);
                        } else {
                          _selected.remove(entry.key);
                        }
                      });
                    },
                  ),
                FilledButton(
                  onPressed: _busy || !_changed || _selected.isEmpty ? null
                    : () => _run(() => _savePreferences({..._selected})),
                  child: Text(_savedPreferences.isEmpty
                    ? 'Activer mes suggestions' : 'Enregistrer mes choix'),
                ),
                if (_savedPreferences.isNotEmpty)
                  TextButton(
                    onPressed: _busy ? null : () => _run(() => _savePreferences(<String>{})),
                    child: const Text('Désactiver les suggestions et effacer mes préférences')),
                const Text('Aucun profilage médical, aucun mail ou SMS activé par ce choix.'),
              ]),
            )),
            if (_savedPreferences.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text('Suggestions pour toi', style: Theme.of(context).textTheme.titleLarge),
              if (_recommendations.isEmpty)
                const Text('Aucune activité correspondant à tes choix pour le moment.'),
              for (final item in _recommendations)
                Card(child: ListTile(
                  leading: const Icon(Icons.auto_awesome, color: MakerStarsTheme.gold),
                  title: Text(item['title'] as String),
                  subtitle: Text('${item['partner_name']} · ${_date(item['starts_at'])}\n'
                    'Correspond à une activité que tu as choisie.'),
                  trailing: TextButton(
                    onPressed: _busy || _changed ? null : () => _run(
                      () => _change(item['workshop_id'] as String, true)),
                    child: const Text('M’inscrire')),
                )),
            ],
          ],
          const SizedBox(height: 16),
          Text('Associations partenaires', style: Theme.of(context).textTheme.titleLarge),
          if (!_busy && _error == null && _partners.isEmpty)
            const Text('Aucun partenaire vérifié publié pour le moment.'),
          for (final partner in _partners)
            Card(child: ListTile(
              leading: const Icon(Icons.handshake_outlined),
              title: Text(partner['name'] as String),
              subtitle: Text(partner['description'] as String),
            )),
          const SizedBox(height: 16),
          Text('Ateliers et webinaires', style: Theme.of(context).textTheme.titleLarge),
          if (!_busy && _error == null && _workshops.isEmpty)
            const Text('Aucun atelier disponible pour le moment.'),
          for (final workshop in _workshops)
            Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(
              crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(workshop['title'] as String, style: Theme.of(context).textTheme.titleMedium),
                Text(workshop['partner_name'] as String),
                Text('${_date(workshop['starts_at'])} · ${workshop['format'] == 'online' ? 'En ligne' : 'En présentiel'}'),
                const SizedBox(height: 8),
                Text(workshop['description'] as String),
                Text('${workshop['remaining']} place(s) disponible(s)'),
                const SizedBox(height: 8),
                if (workshop['registered'] == true)
                  const Text('Tu es inscrit(e). Annulation dans Mes inscriptions.')
                else
                  FilledButton(
                    onPressed: _busy || (workshop['remaining'] as num) <= 0 ? null
                      : () => _run(() => _change(workshop['workshop_id'] as String, true)),
                    child: const Text('M’inscrire gratuitement')),
              ],
            ))),
          const SizedBox(height: 16),
          Text('Mes inscriptions', style: Theme.of(context).textTheme.titleLarge),
          if (!_busy && _error == null && _registrations.isEmpty)
            const Text('Tu n’as aucune inscription.'),
          for (final item in _registrations)
            Card(child: ListTile(
              title: Text(item['title'] as String? ?? 'Atelier retiré'),
              subtitle: Text(item['available'] == true ? _date(item['starts_at']) : 'Atelier indisponible ou terminé'),
              trailing: TextButton(
                onPressed: _busy ? null : () => _run(() => _change(item['workshop_id'] as String, false)),
                child: const Text('Annuler')),
            )),
          const SizedBox(height: 20),
          const Text('Les cagnottes et les accompagnements personnalisés ne sont pas encore activés. Aucun paiement demandé.'),
        ],
      ],
    )),
  );
}
