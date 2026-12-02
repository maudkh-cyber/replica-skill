// Flutter 3.50 deprecates this import; retain the compatible Material API
// until the replacement package is migrated and tested on both platforms.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'library_repository.dart';

/// Embeddable in the future authenticated Flutter application.
class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key, required this.client, this.onBack});
  final SupabaseClient client;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: client.auth.onAuthStateChange,
      builder: (context, snapshot) {
        final userId = client.auth.currentUser?.id;
        if (userId == null) {
          return const Scaffold(
            body: Center(child: Text('Connecte-toi pour retrouver tes favoris.')),
          );
        }
        // Dispose all previous-user UI and its in-memory results on logout.
        return _PrivateLibrary(
          key: ValueKey(userId),
          repository: LibraryRepository(client),
          onBack: onBack,
        );
      },
    );
  }
}

class _PrivateLibrary extends StatefulWidget {
  const _PrivateLibrary({super.key, required this.repository, this.onBack});
  final LibraryRepository repository;
  final VoidCallback? onBack;

  @override
  State<_PrivateLibrary> createState() => _PrivateLibraryState();
}

class _PrivateLibraryState extends State<_PrivateLibrary> {
  List<LibraryFavorite> _items = [];
  bool _busy = false;
  bool _hasMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  Future<void> _load({required bool reset}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final page = await widget.repository.listFavorites(
        before: reset || _items.isEmpty ? null : _items.last,
      );
      if (!mounted) return;
      setState(() {
        final byId = <String, LibraryFavorite>{
          if (!reset) for (final item in _items) item.trackId: item,
          for (final item in page.items) item.trackId: item,
        };
        _items = byId.values.toList();
        _hasMore = page.hasMore;
      });
    } on LibrarySessionChanged {
      if (mounted) {
        setState(() {
          _items = [];
          _hasMore = false;
          _error = 'Ta session a changé. Reconnecte-toi.';
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Impossible de charger les favoris.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove(LibraryFavorite item) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    var removed = false;
    try {
      final result = await widget.repository.setFavorite(item.trackId, false);
      if (result) throw StateError('Unexpected favorite state');
      removed = true;
    } on LibrarySessionChanged {
      if (mounted) {
        setState(() {
          _items = [];
          _hasMore = false;
          _error = 'Ta session a changé. Reconnecte-toi.';
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Impossible de retirer ce favori.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (removed && mounted) {
      setState(() => _items.removeWhere((f) => f.trackId == item.trackId));
      await _load(reset: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ma bibliothèque'),
        leading: widget.onBack == null ? null : BackButton(onPressed: widget.onBack),
      ),
      body: RefreshIndicator(
        onRefresh: () => _load(reset: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            Text('Mes favoris', style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 8),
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
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Text('Tes morceaux favoris apparaîtront ici.'),
              ),
            for (final item in _items)
              ListTile(
                leading: const Icon(Icons.music_note),
                title: Text(item.catalogPublished
                    ? item.title ?? 'Titre'
                    : 'Titre retiré du catalogue'),
                subtitle: Text(item.catalogPublished
                    ? item.artist ?? ''
                    : 'Tu peux retirer ce favori.'),
                trailing: IconButton(
                  tooltip: 'Retirer des favoris',
                  onPressed: _busy ? null : () => _remove(item),
                  icon: const Icon(Icons.favorite),
                ),
              ),
            if (_hasMore)
              OutlinedButton(
                onPressed: _busy ? null : () => _load(reset: false),
                child: const Text('Afficher plus'),
              ),
            const SizedBox(height: 12),
            const Text('La disponibilité d’un titre ne garantit pas les droits de lecture.'),
          ],
        ),
      ),
    );
  }
}
