# VIDEO-05 — Validation caméra Android

Code de capture locale ajouté, non compilé et non testé. Activation réservée à une version Android debug avec MS_VIDEO_BETA=true et un compte de test authentifié. Aucun transfert, aucun accompagnement simultané et aucune sauvegarde permanente du clip.

Essais physiques requis :
- Autoriser caméra et micro au moment de la demande, refuser chacun séparément et vérifier le retour sans blocage.
- Choisir caméra avant puis arrière ; vérifier que le mode audio reste accessible sur un appareil sans caméra.
- Filmer dix secondes en chantant, arrêter, réécouter la vidéo et vérifier son orientation et la synchronisation voix-image.
- Tester la limite de cinq minutes, les fichiers de plus de 256 Mio, l'espace disque insuffisant et la lecture du fichier produit.
- Passer en arrière-plan, fermer l'écran, changer de compte pendant une capture ; vérifier arrêt caméra/micro, nettoyage des fichiers temporaires et absence de lecture automatique.
- Vérifier les chemins de sortie du plugin sur les appareils réels : le code refuse les fichiers hors cache privé. Vérifier également l'absence de copies résiduelles après interruption ou fermeture forcée.
- Compiler la version normale : studio vidéo masqué. Vérifier l'APK sur Android avant distribution.

VIDEO-06 : accompagnement musical et capture coordonnée, mesurer latence et dérive, encoder le montage WAV en AAC avant assemblage MP4. Ajouter ensuite une bibliothèque privée de clips. Ne pas publier des créations utilisant des pistes dont les droits de synchronisation vidéo ne sont pas établis.

Les vérifications GitHub Android sont configurées pour la branche mais aucun résultat de workflow n'a été confirmé. Ne pas assimiler les commits à un APK validé.
