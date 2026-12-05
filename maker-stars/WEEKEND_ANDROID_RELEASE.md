# Week-end Android — bêta privée et mise en ligne

## Référence restaurable
Archive du 5 décembre 2026 : archive/maker-stars-2026-12-05, commit f20cb9a7ebb5b07749b99b385f85ed86319ac432.
La compilation 47245951297 a réussi, y compris les contrôles d'installation/démarrage sur émulateur Android 12. Les APK de développement ne constituent pas une publication Google Play.

## Nouvelle tranche
Une étoile : chanson originale de 16 secondes, paroles synchronisées, accompagnement local, capture vocale pendant la lecture, réécoute de la voix seule, sauvegarde explicite dans Mes créations. Pas de mixage numérique ni d'envoi en ligne. Utiliser des écouteurs. Le nouveau code reste à compiler et à valider sur matériel physique, notamment la coexistence enregistrement/lecture et les interruptions audio.

## Essai privé sur Android
- Installer uniquement l'APK universel provenant d'une exécution réussie correspondant à la révision testée. Si installation impossible, relever le message exact et l'architecture du téléphone. Ne pas désinstaller une ancienne version sans avoir préservé les brouillons locaux.
- Ouvrir l'accueil, vérifier la navigation et les cinq onglets.
- Répétition libre : autoriser/refuser le microphone, enregistrer, mettre en pause, reprendre, terminer, sauvegarder, relire, supprimer.
- Karaoké : écouter le titre original, vérifier les paroles à 0/4/8/12 s. Enregistrer avec écouteurs. Vérifier la réécoute, l'arrêt automatique, l'arrêt manuel et la sauvegarde.
- Tester verrouillage, appel, sortie de l'application, refus d'autorisation, redémarrage, manque d'espace. Vérifier que le microphone ne reste pas actif.
- Les données du mode découverte ne sont pas protégées par un compte; toute personne utilisant cette application sur le même appareil peut accéder aux brouillons. Ne pas enregistrer de contenu sensible.
- Communauté, concours, Solidaire et Premium : sections de présentation uniquement. Aucun paiement, don, inscription ou publication réelle.

## Passage à une mise en ligne de test
1. APK et smoke test Android réussis, puis test physique du microphone et de la lecture simultanée.
2. Préparer l'identifiant d'application définitif, la signature de publication et un AAB signé. Conserver les clés en lieu sûr, hors du dépôt.
3. Préparer la fiche du store, politique de confidentialité, informations sur le traitement des données et permissions, assistance et suppression du compte si des comptes sont ouverts.
4. Mettre à disposition d'un groupe de testeurs autorisés via la piste de test adaptée de Google Play, si le compte développeur et ses conditions sont réunis. Ne pas annoncer une publication publique non réalisée.
5. Pour la bêta connectée : Supabase de préproduction, OTP et migrations testées, comptes fictifs, isolation, suppression, stockage privé. Aucun catalogue tiers sans droits vérifiés.
6. Pour l'activité commerciale : tester la facturation, les prix et les coûts. Pour Solidaire : vérifier les partenaires, les règles de collecte, la transparence et la modération avant toute cagnotte réelle.

Ne pas publier d'APK debug comme une version de production. iOS est hors périmètre.
