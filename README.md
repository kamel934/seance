# Velvo

Chaînes en direct, films et séries sur iPhone, depuis un compte Xtream Codes, un lien M3U ou un fichier.
De « velours », celui des fauteuils et des rideaux de cinéma.

L’appli est écrite en Swift 6.4 avec le SDK d’iOS 27, et s’ouvre dès iOS 26. Elle se trouve dans `swift/`.
La première version, en Expo, reste dans `src/` : ses règles servent de référence aux essais.

## L’installer

Chaque envoi sur la branche `swift` compile l’appli sur un Mac de GitHub (`.github/workflows/swift.yml`).
Le fichier `Velvo.ipa` obtenu n’est pas signé : il se signe avec un certificat développeur, puis s’installe.
Sans abonnement développeur, l’installation est à refaire tous les 7 jours.

Sur un Mac, avec Xcode 27.3 :

```sh
cd swift
brew install xcodegen
xcodebuild -downloadComponent MetalToolchain
xcodegen generate
open Velvo.xcodeproj
```

VLC et le module Chromecast de Google arrivent tout seuls, par Swift Package Manager.

## Fiches détaillées

Acteurs, sagas et résumés viennent de TMDB. Chacun crée sa clé gratuite et la colle dans les réglages de l’appli.
This product uses the TMDB API but is not endorsed or certified by TMDB.

## Vérifier

| Commande | Rôle |
| --- | --- |
| `swift test --package-path swift` | le cœur : listes, titres, rangement par pays, guide, reprise, télé, téléchargements |
| cible `VelvoEssais` | l’appli entière dans un iPhone simulé, une photo par écran |

`node faux-serveur/serveur.ts 8123 400` lance un faux fournisseur, avec des titres inventés. Compte `demo`, mot de passe `secret`.
Ajouter `monde` à la fin donne un catalogue de grand fournisseur, avec tous les pays.

## Où est quoi

- `swift/Sources/VelvoCoeur` : les règles, sans écran ni téléphone
- `swift/App/Etat` : ce que l’appli garde et télécharge
- `swift/App/Lecteur` : le lecteur de l’iPhone, VLC et le Chromecast
- `swift/App/Vues` : ce que l’on voit
