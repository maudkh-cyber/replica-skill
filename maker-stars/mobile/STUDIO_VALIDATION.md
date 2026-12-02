# Studio de chant — première tranche native

Fonctionnalité en développement : répétition vocale locale sur Android/iOS, sans musique, sans publication, sans téléversement. Les prises sont temporaires dans le cache privé de l'application. Le code demande l'arrêt et l'effacement à la sortie, à l'interruption ou au changement de compte; en cas de crash brutal ou d'erreur de stockage, des fichiers temporaires peuvent subsister. Ajouter une purge au prochain démarrage et valider ce comportement avant production. Pas de sauvegarde définitive, de synchronisation, de DSP ou de karaoké à ce stade.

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
| Limite de cinq minutes | Interruption de la prise et demande de suppression |
| Erreur native / disque plein | Session fermée, message générique, pas de chemin ou donnée sensible dans les journaux |
| Android et iOS | Vérifier les versions minimales, permissions, interruption, casque et Bluetooth sur appareils réels |

Le bootstrap ajoute les permissions microphone et Internet sur Android, et la justification microphone dans Info.plist sur iOS. Aucun mode audio en arrière-plan ni permission de stockage public n'est demandé. Les dépendances sont épinglées mais les versions transitives doivent être verrouillées après un build validé.

## Prochaine tranche
Séparer les créations vocales originales des performances attachées à un morceau. Ajouter un stockage local durable protégé par compte, puis un flux serveur d'envoi privé avec validation du format, limites, propriété, suppression et tests multi-utilisateurs. Pour un morceau tiers, vérifier les licences par action et territoire avant tout accès à l'accompagnement, aux paroles, au mixage ou à la diffusion. Ne pas utiliser les données vocales pour du profilage de santé.
