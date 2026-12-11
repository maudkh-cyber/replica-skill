# VIDEO-01 — Export MP4 privé (prototype)

Parcours cible : choisir une vidéo personnelle, chanter ou préparer une piste audio, préécouter, synchroniser, exporter une copie MP4, retrouver le clip dans Mes chansons. La publication n'est pas activée.

## Première brique
Le muxeur Android natif assemble une piste H.264 et une piste AAC déjà synchronisées, sans réencoder. Entrées limitées à cinq minutes, 256 Mio chacune, écart de durée maximum 100 ms. Horodatages monotones uniquement. Les entrées doivent être des copies privées immuables dans un espace temporaire exclusif à l'export. Le résultat est d'abord temporaire, puis renommé. Aucun accès réseau, caméra, stockage partagé ni géolocalisation. Pas de modification des originaux.

## Critères d'acceptation avant raccordement Flutter
- Compiler le projet Android généré avec le muxeur Kotlin.
- Utiliser des médias synthétiques H.264/AAC : vérifier lecture, synchronisation début/fin, rotation portrait et paysage, présence d'une seule piste audio.
- Rejeter codecs non pris en charge, pistes absentes, durées incompatibles, timestamps non monotones, fichiers hors dossier privé, sortie déjà existante et média surdimensionné.
- Interrompre l'opération : nettoyer le fichier temporaire, conserver les sources.
- Vérifier les exports de cinq minutes sur Android à mémoire limitée.
- Mesurer la dérive audio/vidéo ; aucun export utilisateur tant que ces tests n'ont pas réussi.

## VIDEO-02
Raccorder une interface Flutter au code natif via un canal strictement limité aux fichiers du compte courant, avec annulation et stockage privé. Ajouter ensuite l'encodage AAC des montages WAV, import de vidéos via le sélecteur système et capture caméra avec consentement explicite. Le muxeur seul ne fournit ni montage vidéo, ni conversion WAV vers AAC, ni capture. L'export et la publication de musique du catalogue exigent des droits adaptés, contrôlés côté serveur. Les clips restent locaux tant que leur sauvegarde privée n'est pas validée.

Tests non exécutés ; prototype non exposé dans l'interface.
