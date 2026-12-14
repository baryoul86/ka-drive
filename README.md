# KA DRIVE — application unique passager et chauffeur (démo)

Une seule application Flutter, noir et doré :
1. Choix de la langue : العربية (RTL), Français, English.
2. Choix du rôle : « Je suis passager » ou « Je suis chauffeur ».
3. Connexion Google (simulée pour l'instant).
4. Inscription avec photos obligatoires (appareil photo ou galerie) :
   - Passager : nom, téléphone, ville, photo de profil.
   - Chauffeur : nom, téléphone, ville, véhicule, plaque, photo de profil, CIN recto et verso,
     permis de conduire, carte grise, assurance, photo du véhicule.
5. Passager : proposition de prix (tarif taxi − 5 MAD minimum), offres des chauffeurs, course.
   Chauffeur : compte en vérification, demandes avec contre-offres, course, commission 10 %.
6. Admin · Tarifs : icône en haut de l'écran de choix du rôle.

Version de démonstration : rien n'est envoyé à un serveur, les photos restent sur le téléphone,
la connexion Google, les chauffeurs et la carte sont simulés.

## APK via GitHub
Envoyez ce dossier dans un dépôt GitHub : l'action « Build APK KA DRIVE » compile `KA-DRIVE.apk`
(onglet Actions › dernière exécution › Artifacts).

## Sur ordinateur
`flutter create --platforms=android --org ma.kadrive .` puis `flutter pub get` et `flutter build apk --release`.
