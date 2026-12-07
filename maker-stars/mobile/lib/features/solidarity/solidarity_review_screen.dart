// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../maker_stars_theme.dart';

/// Staff-only draft review. Approval never delivers a message.
class SolidarityReviewScreen extends StatefulWidget {
  const SolidarityReviewScreen({super.key, required this.client});
  final SupabaseClient client;
  @override
  State<SolidarityReviewScreen> createState() => _SolidarityReviewScreenState();
}

class _SolidarityReviewScreenState extends State<SolidarityReviewScreen> {
  late final String? _user;
  static const _states = <String, String>{
    'all': 'Tous', 'pending': 'À examiner', 'approved': 'Approuvé',
    'rejected': 'Refusé', 'invalidated': 'Invalidé',
  };
  static const _channels = <String, String>{'all': 'Tous', 'email': 'Mail', 'sms': 'SMS'};
  static const _reasons = <String, String>{
    'approved': 'Validation humaine', 'human_rejected': 'Refus humain',
    'no_longer_eligible': 'Conditions non réunies',
  };
  List<Map<String, dynamic>> _rows = [];
  String _state = 'pending', _channel = 'all';
  int _days = 0;
  bool _busy = false, _more = false, _allowed = false;
  String? _error;
  bool get _active => mounted && _user != null && widget.client.auth.currentUser?.id == _user;

  @override
  void initState() {
    super.initState();
    _user = widget.client.auth.currentUser?.id;
    _load();
  }

  Future<void> _load({bool append = false}) async {
    if (!_active || _busy) return;
    setState(() { _busy = true; _error = null; });
    try {
      final allowed = await widget.client.rpc('maker_stars_solidarity_is_reviewer');
      if (!_active) return;
      if (allowed != true) {
        setState(() { _allowed = false; _rows = []; _more = false; });
        return;
      }
      final last = append && _rows.isNotEmpty ? _rows.last : null;
      final data = await widget.client.rpc('maker_stars_solidarity_review_dashboard', params: {
        'p_state': _state == 'all' ? null : _state,
        'p_channel': _channel == 'all' ? null : _channel,
        'p_from': _days == 0 ? null : DateTime.now().toUtc().subtract(Duration(days: _days)).toIso8601String(),
        'p_limit': 50,
        'p_cursor_time': last?['created_at'],
        'p_cursor_id': last?['review_id'],
      });
      if (!_active) return;
      final rows = (data as List).map((row) => Map<String, dynamic>.from(row as Map)).toList();
      setState(() {
        _allowed = true;
        _rows = append ? [..._rows, ...rows] : rows;
        _more = rows.length == 50;
      });
    } catch (_) {
      if (_active) {
        setState(() {
          _allowed = false; _rows = []; _more = false;
          _error = 'Accès ou chargement non confirmé. Actualise pour réessayer.';
        });
      }
    } finally {
      if (_active) setState(() => _busy = false);
    }
  }

  Future<void> _decide(String id, bool approve) async {
    if (!_active || !_allowed || _busy) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(approve ? 'Approuver le brouillon ?' : 'Refuser le brouillon ?'),
        content: const Text('La décision est définitive pour ce brouillon. Aucun message ne sera envoyé.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Confirmer')),
        ],
      ),
    );
    if (confirm != true || !_active || _busy) return;
    setState(() { _busy = true; _error = null; });
    try {
      final result = await widget.client.rpc('maker_stars_decide_solidarity_reminder',
        params: {'p_review': id, 'p_approve': approve});
      if (!mounted || !_active) return;
      final label = _states[result] ?? 'Décision inconnue';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(label)));
    } catch (_) {
      if (mounted && _active) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Décision non confirmée. Vérifie l’historique.')));
      }
    } finally {
      if (_active) setState(() => _busy = false);
    }
    if (_active) await _load();
  }

  String _date(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (date == null) return '—';
    final local = MaterialLocalizations.of(context);
    return '${local.formatCompactDate(date)} · ${local.formatTimeOfDay(TimeOfDay.fromDateTime(date))}';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Supervision solidaire')),
    body: SafeArea(child: ListView(padding: const EdgeInsets.all(16), children: [
      const Icon(Icons.verified_user_outlined, size: 44, color: MakerStarsTheme.gold),
      const Text('Brouillons et décisions humaines. Aucun envoi réel, aucune coordonnée affichée.'),
      if (_busy) const LinearProgressIndicator(),
      if (_error != null) Text(_error!),
      OutlinedButton(onPressed: _busy || !_active ? null : () => _load(), child: const Text('Actualiser')),
      if (_active && _allowed) ...[
        DropdownButton<String>(
          value: _state, isExpanded: true,
          items: _states.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
          onChanged: _busy ? null : (value) {
            if (value == null) return;
            setState(() { _state = value; _rows = []; _more = false; });
            _load();
          },
        ),
        DropdownButton<String>(
          value: _channel, isExpanded: true,
          items: _channels.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
          onChanged: _busy ? null : (value) {
            if (value == null) return;
            setState(() { _channel = value; _rows = []; _more = false; });
            _load();
          },
        ),
        DropdownButton<int>(
          value: _days, isExpanded: true,
          items: const [
            DropdownMenuItem(value: 0, child: Text('Toutes les dates')),
            DropdownMenuItem(value: 1, child: Text('Dernières 24 heures')),
            DropdownMenuItem(value: 7, child: Text('7 derniers jours')),
            DropdownMenuItem(value: 30, child: Text('30 derniers jours')),
          ],
          onChanged: _busy ? null : (value) {
            if (value == null) return;
            setState(() { _days = value; _rows = []; _more = false; });
            _load();
          },
        ),
        if (!_busy && _rows.isEmpty) const Text('Aucun brouillon correspondant.'),
        for (final row in _rows)
          Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(row['workshop_title'] as String? ?? 'Atelier retiré',
                style: Theme.of(context).textTheme.titleMedium),
              Text('${_channels[row['channel']] ?? 'Canal inconnu'} · ${_states[row['state']] ?? 'État inconnu'}'),
              Text('Créé : ${_date(row['created_at'])}'),
              if (row['reviewed_at'] != null) Text('Décision : ${_date(row['reviewed_at'])}'),
              if (row['reason_code'] != null) Text(_reasons[row['reason_code']] ?? 'Motif indisponible'),
              if (row['state'] == 'pending') ...[
                Text(row['eligible'] == true ? 'Conditions actuellement réunies' : 'Conditions non réunies'),
                Wrap(spacing: 8, children: [
                  FilledButton(
                    onPressed: _busy || row['eligible'] != true ? null : () => _decide(row['review_id'] as String, true),
                    child: const Text('Approuver')),
                  OutlinedButton(onPressed: _busy ? null : () => _decide(row['review_id'] as String, false),
                    child: const Text('Refuser')),
                ]),
              ],
            ],
          ))),
        if (_more)
          OutlinedButton(onPressed: _busy ? null : () => _load(append: true), child: const Text('Voir la suite')),
      ] else if (!_busy && _error == null)
        const Text('Accès réservé aux responsables autorisés.'),
    ])),
  );
}
