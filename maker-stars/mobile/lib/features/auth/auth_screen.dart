// Flutter 3.50 deprecates this import; retain the compatible Material API
// until the replacement package is migrated and tested on both platforms.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, required this.client});
  final SupabaseClient client;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  String? _requestedEmail;
  bool _busy = false;
  String? _message;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final email = _requestedEmail ?? _email.text.trim();
    final code = _code.text.trim();
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      setState(() => _message = 'Saisis une adresse e-mail valide.');
      return;
    }
    if (_requestedEmail != null && !RegExp(r'^[0-9]{6,10}$').hasMatch(code)) {
      setState(() => _message = 'Saisis le code reçu par e-mail.');
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      if (_requestedEmail == null) {
        await widget.client.auth.signInWithOtp(
          email: email,
          shouldCreateUser: true,
        );
        if (!mounted) return;
        setState(() => _requestedEmail = email);
      } else {
        await widget.client.auth.verifyOTP(
          email: email,
          token: code,
          type: OtpType.email,
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'Impossible de poursuivre. Vérifie tes informations ou réessaie plus tard.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final waitingForCode = _requestedEmail != null;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.music_note, size: 64, color: Color(0xFFFFCF78)),
                  Text('Maker Stars', textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium),
                  const Text('Chaque voix mérite de briller', textAlign: TextAlign.center),
                  const SizedBox(height: 32),
                  Text(waitingForCode ? 'Vérifie ton e-mail' : 'Connexion ou création de compte',
                    style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 12),
                  if (!waitingForCode)
                    TextField(
                      controller: _email,
                      enabled: !_busy,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      autocorrect: false,
                      decoration: const InputDecoration(labelText: 'Adresse e-mail'),
                    )
                  else ...[
                    Text('Si un code a été envoyé à ${_requestedEmail!}, saisis-le ci-dessous.'),
                    TextField(
                      controller: _code,
                      enabled: !_busy,
                      keyboardType: TextInputType.number,
                      autofillHints: const [AutofillHints.oneTimeCode],
                      decoration: const InputDecoration(labelText: 'Code de connexion'),
                    ),
                  ],
                  if (_message != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(_message!, semanticsLabel: _message),
                    ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _busy ? null : _submit,
                    child: Text(_busy ? 'En cours…' : waitingForCode ? 'Vérifier le code' : 'Recevoir un code'),
                  ),
                  if (waitingForCode)
                    TextButton(
                      onPressed: _busy ? null : () => setState(() {
                        _requestedEmail = null;
                        _code.clear();
                        _message = null;
                      }),
                      child: const Text('Changer d’adresse e-mail'),
                    ),
                  const Text('Version de développement — aucun paiement ni enregistrement audio.'),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
