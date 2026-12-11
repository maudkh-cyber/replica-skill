# BACKUP-08 — validation avant bêta Android

Statut : plan de tests, non exécuté. Ne jamais utiliser un compte ou un enregistrement réel pour les essais de sécurité.

## Préparation
- Base Supabase de préproduction isolée, migrations numérotées puis script Storage.
- Déployer les deux fonctions Edge uniquement en préproduction. Vérifier les secrets serveur, le bucket privé et les politiques RLS. Aucune clé service_role dans Flutter.
- Conserver MS_BACKUP_UPLOAD_ENABLED désactivé tant que les limites de débit, la récupération après échec d'intégrité et le nettoyage des réservations ne sont pas validés.
- Compiler la version locale habituelle (MS_BACKUP_BETA=false). Une version de préproduction distincte peut utiliser --dart-define=MS_BACKUP_BETA=true après validation des protections serveur.
- Les sauvegardes concernent uniquement les originaux vocaux WAV/M4A. Les montages restent locaux.

## Validation fonctionnelle
| Cas | Résultat attendu |
|---|---|
| Version normale | Aucun bouton cloud, lecture locale disponible |
| Bêta, ouvrir Mes chansons | Aucun transfert automatique |
| Annuler la confirmation | Aucune réservation et aucun envoi |
| Sauvegarder un original synthétique | État vérifié uniquement après lecture et SHA-256 serveur |
| Couper le réseau en cours de transfert | Original local préservé, état réessayer |
| Réessayer après réponse perdue | Aucun doublon, aucune écriture par-dessus l'original |
| Restaurer sur un deuxième appareil du même compte | Même identifiant, taille et empreinte |
| Restaurer deux fois | Une seule copie locale |
| Fichier local différent sous le même ID | Refus de remplacement |
| Compte B | Aucun accès aux sauvegardes du compte A |
| Déconnexion ou changement de compte | Pas de données ni de résultat affiché pour l'ancien compte |
| Montages | Toujours distingués de l'original et non annoncés comme sauvegardés |
| Plus de 30 sauvegardes | Pagination sans doublon |

## Vérifications techniques
Depuis le projet Flutter généré par tool/bootstrap_native.sh :
- flutter pub get
- flutter analyze
- flutter test
- flutter build apk --debug (cloud désactivé par défaut)

Dans une base jetable, appliquer replica/schema.sql et les migrations, puis tous les fichiers *_security.sql avec ON_ERROR_STOP=1. Les politiques Storage doivent être testées sur un vrai environnement Supabase, séparément des fixtures PostgreSQL.

Depuis maker-stars/supabase/functions : deno test _shared/backup_integrity_test.ts.

Ne pas publier d'APK, d'enregistrement ou de journal contenant des identifiants dans le dépôt. La compilation et le test physique restent nécessaires.

## Prochain ticket BACKUP-09
Mettre en place les contrôles de débit et de concurrence serveur, la récupération d'un objet non vérifié, l'expiration des réservations abandonnées et la suppression coordonnée des copies cloud. Ensuite exécuter les tests ci-dessus et produire un APK privé de préproduction. La synchronisation automatique persistante et le transfert reprenant à l'octet interrompu sont hors de BACKUP-08.
