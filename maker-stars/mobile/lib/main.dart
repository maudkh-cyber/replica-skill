// Flutter 3.50 deprecates this import; retain the compatible Material API
// until the replacement package is migrated and tested on both platforms.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'app.dart';
import 'preview_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const url = String.fromEnvironment('SUPABASE_URL');
  const key = String.fromEnvironment('SUPABASE_ANON_KEY');
  if (url.isEmpty && key.isEmpty) {
    runApp(const PreviewApp());
    return;
  }
  if (url.isEmpty || !key.startsWith('sb_publishable_')) {
    runApp(const MaterialApp(home: Scaffold(body: Center(
      child: Text('Configuration de test invalide.'),
    ))));
    return;
  }
  try {
    await Supabase.initialize(url: url, publishableKey: key);
    runApp(MakerStarsApp(client: Supabase.instance.client));
  } catch (_) {
    runApp(const MaterialApp(
      home: Scaffold(body: Center(
        child: Text('Impossible de démarrer Maker Stars. Réessaie plus tard.'),
      )),
    ));
  }
}
