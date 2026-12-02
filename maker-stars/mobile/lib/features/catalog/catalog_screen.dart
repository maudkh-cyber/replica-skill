// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../library/library_repository.dart';
import 'catalog_repository.dart';

class CatalogScreen extends StatefulWidget {
  const CatalogScreen({super.key, required this.client, required this.onBack});
  final SupabaseClient client;
  final VoidCallback onBack;

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  final _query = TextEditingController();
  late final CatalogRepository _repository;
  late final String? _userId;
  List<CatalogTrack> _items = [];
  String _activeQuery = '';
  String? _error;
  bool _busy = false;
  bool _hasMore = false;

  bool get _sameUser =>
      _userId != null && widget.client.auth.currentUser?.id == _userId;

  @override
  void initState() {
    super.initState();
    _userId = widget.client.auth.currentUser?.id;
    _repository = CatalogRepository(widget.client);
    _load(reset: true);
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _load({required bool reset}) async {
    if (_busy || !_sameUser) return;
    if (reset) {
      _activeQuery = _query.text.trim();
    }
    setState(() {
      _busy = true;
      _error = null;
      if (reset) {
        _items = [];
        _hasMore = false;
      }
    });
    try {
      final result = await _repository.search(
        query: _activeQuery,
        afterId: !reset && _items.isNotEmpty ? _items.last.id : null,
      );
      if (!mounted || !_sameUser) return;
      setState(() {
        _items = [..._items, ...result.items];
        _hasMore = result.hasMore;
      });
    } catch (_) {
      if (mounted && _sameUser) {
        setState(() => _error = 'Catalogue indisponible. Réessaie.');
      }
    } finally {
      if (mounted && _sameUser) setState(() => _busy = false);
    }
  }

  Future<void> _favorite(CatalogTrack track) async {
    if (_busy || !_sameUser) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final value = await _repository.setFavorite(track.id, !track.isFavorite);
      if (!mounted || !_sameUser) return;
      setState(() {
        _items = [
          for (final item in _items)
            if (item.id == track.id) item.withFavorite(value) else item,
        ];
      });
    } on LibrarySessionChanged {
      if (mounted) {
        setState(() {
          _items = [];
          _hasMore = false;
        });
      }
    } catch (_) {
      if (mounted && _sameUser) {
        setState(() => _error = 'Impossible de modifier ce favori.');
      }
    } finally {
      if (mounted && _sameUser) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_sameUser) {
      return const Scaffold(body: Center(child: Text('Session terminée.')));
    }
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: widget.onBack),
        title: const Text('Catalogue musical'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextField(
              controller: _query,
              enabled: !_busy,
              maxLength: 100,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _load(reset: true),
              decoration: InputDecoration(
                labelText: 'Rechercher un titre ou un artiste',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  onPressed: _busy ? null : () => _load(reset: true),
                  tooltip: 'Rechercher',
                  icon: const Icon(Icons.arrow_forward),
                ),
              ),
            ),
            if (_busy) const LinearProgressIndicator(),
            if (_error != null)
              ListTile(
                title: Text(_error!),
                trailing: TextButton(
                  onPressed: _busy ? null : () => _load(reset: true),
                  child: const Text('Réessayer'),
                ),
              ),
            if (!_busy && _error == null && _items.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Text('Aucun morceau disponible pour cette recherche.'),
              ),
            for (final track in _items)
              ListTile(
                leading: const Icon(Icons.music_note),
                title: Text(track.title),
                subtitle: Text('${track.artist} · ${track.languageCode}'),
                trailing: IconButton(
                  tooltip: track.isFavorite ? 'Retirer des favoris' : 'Ajouter aux favoris',
                  onPressed: _busy ? null : () => _favorite(track),
                  icon: Icon(track.isFavorite ? Icons.favorite : Icons.favorite_border),
                ),
              ),
            if (_hasMore)
              OutlinedButton(
                onPressed: _busy ? null : () => _load(reset: false),
                child: const Text('Afficher plus'),
              ),
            const SizedBox(height: 12),
            const Text('Catalogue de développement : lecture et enregistrement non activés.'),
          ],
        ),
      ),
    );
  }
}
