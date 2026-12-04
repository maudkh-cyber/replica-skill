# Studio de chant — première tranche native

Fonctionnalité en développement : répétition vocale locale sur Android/iOS, sans musique, sans publication, sans téléversement. Les prises non sauvegardées sont temporaires dans le cache privé de l'application. La sauvegarde explicite copie la prise dans le dossier privé de support de l'application, séparé par identifiant de compte. Le code demande l'arrêt et l'effacement à la sortie, à l'interruption ou au changement de compte; en cas de crash brutal ou d'erreur de stockage, des fichiers temporaires peuvent subsister. Ajouter une purge au prochain démarrage et valider ce comportement avant production. Sauvegarde locale de brouillons ajoutée, sans synchronisation, DSP ni karaoké. L'isolation applicative n'est pas un chiffrement indépendant. La politique de sauvegarde système (Android/iOS), la purge des fichiers orphelins et l'effacement des brouillons lors de la suppression d'un compte restent à valider avant production. Les brouillons locaux restent sur cet appareil après déconnexion, mais le prochain compte ne doit pas pouvoir les consulter.

## Validation obligatoire sur appareils physiques (non exécutée)
| Cas | Résultat attendu |
|---|---|
| Permission refusée | Aucun enregistrement; indication claire |
| Permission accordée | Le micro démarre seulement après action explicite |
| Pause/reprise | La prise se poursuit sans perte ni fichier vide |
| Terminer / réécouter | Lecture locale de la prise AAC, sans réseau |
| Effacer | Le fichier temporaire n'est plus accessible |
| Quitter / changer de compte | Arrêt du micro, nettoyage, aucune prise visible dans le compte suivant |
| Verrouillage / appel / arrière-plan | Pas de capture persistante; retour à l'accueil nécessaire pour recommencer |
| Limite de cinq minutes | Arrêt automatique et réécoute si prise valide; fermeture et nettoyage si commande native en cours ou session invalide |
| Erreur native / disque plein | Session fermée, message générique, pas de chemin ou donnée sensible dans les journaux |
| Android et iOS | Vérifier les versions minimales, permissions, interruption, casque et Bluetooth sur appareils réels |

Le bootstrap ajoute les permissions microphone et Internet sur Android, et la justification microphone dans Info.plist sur iOS. Aucun mode audio en arrière-plan ni permission de stockage public n'est demandé. Les dépendances sont épinglées mais les versions transitives doivent être verrouillées après un build validé.

## Prochaine tranche
Séparer les créations vocales originales des performances attachées à un morceau. Valider le stockage local durable et les tests d'isolation, puis ajouter un flux serveur d'envoi privé avec validation du format, limites, propriété, suppression et tests multi-utilisateurs. Pour un morceau tiers, vérifier les licences par action et territoire avant tout accès à l'accompagnement, aux paroles, au mixage ou à la diffusion. Ne pas utiliser les données vocales pour du profilage de santé.

## Brouillons locaux
- Limites provisoires : 50 brouillons de 50 Mio chacun au maximum, vérifiées par le stockage applicatif. Les sauvegardes sont sérialisées par compte dans un même isolate; un test de concurrence contrôle la limite. Les fichiers incomplets et les accès multi-isolates restent à vérifier avant publication.
- Exécuter `flutter test test/voice_draft_store_test.dart` ; le test utilise des octets fictifs et ne valide pas le codec audio.
- Vérifier sur appareils physiques la reprise des brouillons après redémarrage, la lecture, la suppression, la déconnexion et le changement de compte.
