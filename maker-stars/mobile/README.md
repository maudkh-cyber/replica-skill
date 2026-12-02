# Maker Stars mobile — socle de développement

Ce dossier contient le manifeste et les sources Flutter. Les dossiers natifs Android/iOS n'ont pas encore été générés. Aucun build ni test Flutter exécuté.

## Démarrage en préproduction
- Installer un SDK Flutter compatible avec les dépendances du manifeste.
- Générer un projet Flutter temporaire Android/iOS nommé maker_stars. Choisir un identifiant d'organisation provisoire pour le développement; valider les identifiants définitifs avant publication.
- Intégrer les sources lib/, test/ et pubspec.yaml dans ce projet, sans écraser les travaux existants. Vérifier les réglages natifs et les versions avant de les reporter dans le dépôt.
- Configurer Supabase de préproduction et appliquer les migrations selon ../README.md.
- Configurer le modèle e-mail Supabase pour envoyer un code OTP ({{ .Token }}), et non uniquement un lien magique. Configurer SMTP, expiration et limites d'envoi; vérifier le flux avec des comptes de test.
- Utiliser uniquement la clé publique/anon dans les arguments de démarrage, jamais la clé service_role.

```sh
flutter pub get
flutter analyze
flutter test
flutter run --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co --dart-define=SUPABASE_ANON_KEY=YOUR_PUBLIC_KEY
```

## Étapes encore nécessaires
- Le profil après connexion est raccordé au code Flutter via les RPC maker_stars_get_profile et maker_stars_save_profile. Appliquer la migration 202612020003 et exécuter les tests profile_security.sql ; vérifier la création du profil, le pseudo affiché et l'accès à la bibliothèque sur deux comptes.
- Vérifier le changement de compte, la déconnexion, les erreurs réseau, la récupération après redémarrage, et les limites OTP.
- Ajouter consentements, suppression de compte, catalogue autorisé et studio audio; l'accueil indique explicitement les sections non fonctionnelles.
- Ne connecter aucun compte de paiement réel. Construire d'abord Android de test puis iOS avec Xcode/macOS ou CI adaptée, vérifier la signature et les exigences des stores.
