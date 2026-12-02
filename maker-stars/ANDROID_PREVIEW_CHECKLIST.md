# Première bêta Android — guide de validation

## Objectif
Tester une installation locale, sans serveur ni paiement. La version découverte
n'est pas une application de karaoké complète et ne doit pas être distribuée
publiquement. iOS est reporté.

## Récupération
Dans GitHub Actions, ouvrir le dernier run Android réussi correspondant à
une révision qui contient lib/preview_app.dart et le thème Maker Stars.
Télécharger l'artefact maker-stars-android-debug et extraire app-debug.apk.
Ne pas utiliser les APK antérieurs au mode découverte : ils peuvent exiger
la configuration Supabase. Vérifier la révision du run avant installation.

## Essai sur téléphone Android
1. Autoriser ponctuellement l'installation de cet APK issu du dépôt personnel;
   ne pas désactiver Play Protect. Ouvrir Maker Stars.
2. Vérifier que l'accueil s'affiche sans demande de compte et que le mode
   découverte est clairement indiqué.
3. Vérifier la lisibilité des textes et le thème prune doux sur un petit écran.
4. Appuyer sur Chanter, refuser le microphone, vérifier qu'aucune capture ne démarre.
5. Autoriser ensuite le microphone, enregistrer une courte prise vocale non
   sensible, mettre en pause, reprendre et terminer.
6. Réécouter, sauvegarder, retourner à l'accueil, ouvrir Mes créations vocales.
7. Réécouter la prise sauvegardée; fermer et relancer l'application, puis
   vérifier sa présence. Supprimer la prise et vérifier qu'elle disparaît.
8. Tester le verrouillage de l'écran et un changement d'application pendant
   une prise. Vérifier que le microphone ne reste pas actif.
9. Tester le démarrage sans réseau et le refus de permission.
10. Vérifier que les sections catalogue, Premium et Solidaire restent clairement
    signalées comme indisponibles, sans simuler un paiement ou une association.

## Remonter un problème
Noter modèle de téléphone, version Android, étape, résultat observé,
message d'erreur et révision du build. Ne transmettre ni enregistrement privé,
ni e-mail ni clé de projet. Le mode découverte ne protège pas les prises
contre une autre personne qui utilise la même application sur le téléphone.

## Critères de passage à la bêta connectée
- CI Android réussie; essai physique microphone, lecture, stockage et suppression.
- Configuration d'un projet Supabase de préproduction, application des migrations
  et exécution des tests SQL sur une base jetable.
- Validation de l'OTP et de l'isolation des comptes; suppression de compte.
- Aucun catalogue tiers avant validation des droits par usage et territoire.
- Aucun paiement, publicité ni collecte solidaire réelle avant validation
  technique et juridique, modération et conditions de service.
- Avant Google Play : signature de publication, politique de confidentialité,
  vérifications de données, tests et exigences du store.
