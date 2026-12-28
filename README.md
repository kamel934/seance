# Séance

Chaînes en direct, films et séries sur iPhone, depuis un compte Xtream Codes, un lien M3U ou un fichier.
« Séance » est un nom provisoire : il se change dans `app.json`.

## Essayer sur l’iPhone

1. Installer Expo Go depuis l’App Store et s’y connecter avec un compte Expo gratuit.
2. Sur le PC, dans ce dossier : `npx expo login`, avec le même compte, puis `npx expo start`.
3. iPhone et PC sur le même Wi-Fi, scanner le QR code avec l’appareil photo.

Dans Expo Go, il manque deux choses : le lecteur VLC (films MKV) et le Chromecast. AirPlay y est.

## Version complète

`.github/workflows/iphone.yml` la compile sur un Mac de GitHub, à la demande (`gh workflow run iphone.yml`).
Le fichier `Seance.ipa` obtenu n’est pas signé : il se signe avec un certificat développeur, puis s’installe.
Sans abonnement développeur, l’installation est à refaire tous les 7 jours.

## Fiches détaillées

Acteurs, sagas et résumés viennent de TMDB. Chacun crée sa clé gratuite et la colle dans les réglages de l’appli.
This product uses the TMDB API but is not endorsed or certified by TMDB.

## Vérifier

| Commande | Rôle |
| --- | --- |
| `npx vitest run` | le cœur : listes, titres, guide, reprise, télé |
| `npx expo export -p web` puis `npx playwright test` | l’appli entière, dans un navigateur |
| `npx tsc --noEmit` et `npx eslint .` | types et style |

`node faux-serveur/serveur.ts` lance un faux fournisseur, avec des titres inventés. Compte `demo`, mot de passe `secret`.

## Où est quoi

- `src/domaine` : les règles, sans écran ni téléphone
- `src/etat` : ce que l’appli garde et télécharge
- `src/app`, `src/ecrans`, `src/composants` : ce que l’on voit
