# Maker Stars mobile — socle de développement

Ce dossier contient le manifeste et les sources Flutter. Le projet natif Android est généré par CI. Une première compilation Android a réussi sur une révision antérieure; les modifications récentes restent à valider. iOS est reporté.

## Démarrage en préproduction
- Installer un SDK Flutter compatible avec les dépendances du manifeste.
- Générer un projet Android temporaire avec `bash tool/bootstrap_native.sh /chemin/vers/nouveau-dossier`. L'identifiant `com.makerstars.maker_stars` est provisoire; confirmer l'identifiant définitif avant publication.
- Le script copie les sources sans écraser de dossier existant et ajoute les permissions réseau et microphone, ainsi que les règles d'exclusion des sauvegardes. Vérifier sur appareils physiques.
- Configurer Supabase de préproduction et appliquer les migrations selon ../README.md.
- Configurer le modèle e-mail Supabase pour envoyer un code OTP ({{ .Token }}), et non uniquement un lien magique. Configurer SMTP, expiration et limites d'envoi; vérifier le flux avec des comptes de test.
- Utiliser uniquement la clé publique/anon dans les arguments de démarrage, jamais la clé service_role.

```sh
flutter pub get
flutter analyze
flutter test
flutter run --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co --dart-define=SUPABASE_ANON_KEY=YOUR_PUBLISHABLE_KEY
```

## Étapes encore nécessaires
- Le profil après connexion est raccordé au code Flutter via les RPC maker_stars_get_profile et maker_stars_save_profile. Appliquer la migration 202612020003 et exécuter les tests profile_security.sql ; vérifier la création du profil, le pseudo affiché et l'accès à la bibliothèque sur deux comptes.
- Vérifier le changement de compte, la déconnexion, les erreurs réseau, la récupération après redémarrage, et les limites OTP.
- Ajouter consentements, suppression de compte, catalogue autorisé et studio audio; l'accueil indique explicitement les sections non fonctionnelles.
- Ne connecter aucun paiement réel. Valider Android sur appareils physiques, puis préparer signature et publication Google Play. iOS est reporté à une phase ultérieure.

## CI Android — connexion de préproduction
Le workflow accepte deux variables GitHub Actions de dépôt : `MAKER_STARS_STAGING_URL` et `MAKER_STARS_STAGING_PUBLISHABLE_KEY` (clé `sb_publishable_...`, jamais une clé secrète ou service_role). Sans ces deux variables, l’APK est compilé mais non connecté. Ne configurer qu’un projet de préproduction avec données fictives. Les règles RLS, migrations SQL et l’OTP doivent être validés indépendamment. Les artefacts de CI ne sont pas signés pour la publication Google Play.
