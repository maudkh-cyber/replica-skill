# Candidat de test privé — objectif 13 décembre 2026

## Périmètre gelé
Objectif du week-end : application Android installable, utilisable hors ligne par un testeur et capable de conserver une création après fermeture et redémarrage. Pas de lancement commercial annoncé ni de promesse de revenus. Ne pas ajouter de nouvelles fonctionnalités tant que les contrôles ci-dessous ne sont pas validés.

Priorité P0 : démarrage, accès microphone, enregistrement/lecture, sauvegarde et réouverture de la prise, absence de perte des originaux.
Priorité P1 : karaoké original, montage et effets, caméra/lecture/clip sauvegardé. Si un module échoue, désactiver son option beta pour protéger le parcours P0.
Solidaire : accès distinct, présentation honnête des ateliers et partenariats à venir, aucun renseignement médical. Aucun paiement, cagnotte, catalogue commercial ou publication publique à activer pour ce test.

## Compilation reproductible
Préparer Flutter et Android SDK sur un ordinateur ou un runner de confiance. Depuis la racine du dépôt, sur un environnement Bash :

```bash
git switch maker-stars/backup-03
flutter doctor -v
bash maker-stars/mobile/tool/bootstrap_native.sh /tmp/maker-stars-candidate
cd /tmp/maker-stars-candidate
flutter pub get
flutter analyze
flutter test
flutter build apk --debug --dart-define=MS_VIDEO_BETA=true --dart-define=MS_AUDIO_FX_BETA=true
```

Le dossier de génération doit être neuf. Sans paramètres Supabase, l'application démarre en aperçu local : aucun compte distant, aucune sauvegarde cloud. Ne pas injecter de secrets ni distribuer publiquement un APK debug. La copie de test est réservée au propriétaire et à ses testeurs de confiance. Si les fonctions beta échouent aux essais physiques, recompiler sans les flags. Les fichiers locaux de l'aperçu ne sont pas isolés entre plusieurs personnes utilisant ce mode.

## Contrôles de sortie
- Compiler, analyser et tester : résultat explicite, journal et SHA du commit.
- Installer sur Android réel : confirmer architecture, version SDK, autorisations, démarrage.
- Refuser puis autoriser le micro ; enregistrer 20 secondes ; écouter ; sauvegarder ; relancer l'application ; réécouter.
- Karaoké original : écouter, chanter au casque, vérifier paroles et enregistrement, réécouter le montage.
- Effets : enregistrer WAV ou ouvrir M4A ; comparer avant/après ; sauvegarder deux versions ; vérifier l'original.
- Vidéo beta : filmer, importer, lire, sauvegarder, relancer ; vérifier le clip et la fermeture de la caméra en arrière-plan.
- Vérifier le retour à l'accueil et l'absence de crash. Ne pas désinstaller l'application ni effacer ses données pour une mise à jour sans sauvegarde vérifiée.
- Calculer SHA-256 de l'APK ; transmettre uniquement via un canal privé autorisé.

## Go / No-Go
Go test privé seulement après réussite des contrôles P0. P1 activé individuellement après validation. No-Go si l'installation, le microphone, la lecture ou la conservation de la prise échouent. Différer le lancement public, les abonnements, duos réseau, concours, droits musicaux, sauvegarde distante et transactions solidaires jusqu'à leur validation respective.

Au moment de la rédaction : aucun build APK ni test Flutter/Android confirmé ; aucun résultat de workflow observé. Ce document est un plan de livraison, pas un certificat de validation.
