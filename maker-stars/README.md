# Maker Stars — intégration de la bibliothèque (MVP)

État : source SQL et Flutter préparée ; aucun build mobile, déploiement ou test d'intégration confirmé.

## Ordre d'intégration
1. Créer un projet Supabase local ou de préproduction, sans données réelles. Comparer `replica/schema.sql` avec le schéma effectivement présent. Ne pas rejouer le schéma sur une base existante sans audit.
2. Appliquer le schéma de base, puis les migrations 202612020001, 202612020002 et 202612020003 dans cet ordre.
3. Exécuter `supabase/tests/library_security.sql` avec psql et `ON_ERROR_STOP=1` contre cette base de test uniquement, par un rôle autorisé à créer les fixtures et changer de rôle. Le fichier se termine par ROLLBACK. Exécuter également `supabase/tests/profile_security.sql` avec les mêmes précautions.
4. Générer le projet Flutter Android/iOS, ajouter une version compatible de supabase_flutter, configurer uniquement l'URL et la clé publique/anon du projet. Ne jamais embarquer de clé service_role. Initialiser Supabase et intégrer l'écran LibraryScreen dans la navigation authentifiée ; le ProfileGate appelle les RPC de profil avant d'afficher l'accueil.
5. Le catalogue appellera LibraryRepository.setFavorite(trackId, true). Le flux de lecture et d'enregistrement reste une API séparée, avec vérification serveur des autorisations, des territoires et des droits de chaque opération.
6. Exécuter flutter analyze, flutter test puis vérifier la navigation, la pagination, la suppression d'un favori et le changement de compte sur appareils Android et iOS.

## Limites / critères de passage
- La visibilité publiée d'un morceau est une information de catalogue, pas une licence.
- Pas de paiement, pas de capture audio, pas de données de santé et pas de stockage de secrets dans ce module.
- L'écran ne permet pas encore la lecture d'un morceau ou la création d'un enregistrement.
- Les tests SQL doivent passer avec deux comptes distincts et les tests Flutter doivent confirmer que la déconnexion efface la liste visible.
- La structure mobile contient des modules intégrables, pas encore un projet Flutter généré ou signé.
- Priorités suivantes : socle Flutter et authentification, catalogue licencié, capture audio privée, puis duos, droits d'accès payants et Solidaire (partenaires vérifiés et cagnottes séparées).
