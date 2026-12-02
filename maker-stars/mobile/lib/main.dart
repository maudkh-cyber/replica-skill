import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const url = String.fromEnvironment('SUPABASE_URL');
  const key = String.fromEnvironment('SUPABASE_ANON_KEY');
  if (url.isEmpty || key.isEmpty) {
    runApp(const MaterialApp(
      home: Scaffold(body: Center(
        child: Text('Configuration Supabase manquante. Contacte l’équipe.'),
      )),
    ));
    return;
  }
  try {
    await Supabase.initialize(url: url, anonKey: key);
    runApp(MakerStarsApp(client: Supabase.instance.client));
  } catch (_) {
    runApp(const MaterialApp(
      home: Scaffold(body: Center(
        child: Text('Impossible de démarrer Maker Stars. Réessaie plus tard.'),
      )),
    ));
  }
}
