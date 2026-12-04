# Radiacode pour macOS

Une app macOS native pour le spectromètre gamma Radiacode RC-103, connecté en USB. Simple sur l'écran principal, avec les outils avancés à un clic dans la barre d'outils et la barre des menus.

[English](README.md)

![Mode Mesure : débit de dose, comptage et spectre gamma d'une source de thorium](docs/screenshots/measure.png)

> « Radiacode » est une marque de son fabricant. Cette app est indépendante et n'est ni éditée ni approuvée par lui.

## Fonctionnalités

**Mesure**
- Débit de dose (µSv/h, µR/h), comptage (cps, cpm) et dose cumulée en direct.
- Spectre gamma en keV, cumulé ou sur les dernières secondes, en échelle linéaire, racine ou logarithmique.
- Sources reconnues nommées en clair, classées d'improbable à très probable.

**Analyse**
- Recherche de pics, identification des isotopes sur une bibliothèque de 47 sources, part de chaque nucléide.
- Mesure du bruit de fond sur une durée fixe ou jusqu'à stabilité du spectre, puis soustraction ; chaque pic indique s'il vient de l'échantillon ou du fond.
- Continuum SNIP, lissage, zoom, raies de référence, spectrogramme (points ou carte de chaleur), historique du débit, export CSV.
- Étalonnage en énergie corrigé sur les raies identifiées, pour la session seulement.

![Mode Analyse : spectre, spectrogramme, historique et panneau d'identification](docs/screenshots/analysis.png)

**Détection**
- Recherche ciblée d'un nucléide, même à l'état de trace : chaque raie ajustée avec la forme de pic du détecteur, raies combinées, verdict donné avec le seuil de décision et la limite de détection de Currie.
- Reconnaissance rapide d'une source forte en quelques dizaines de secondes.

![Mode Détection : raies ajustées et limites de Currie pour le césium 137](docs/screenshots/detection.png)

**Nucléides**
- Chaînes de désintégration avec demi-vies et raies gamma, membres vus dans le spectre et membres déduits.
- Activité dans le temps par les équations de Bateman, et calculateur d'activité.
- Nucléide choisi dans un tableau périodique.

![Mode Nucléides : la chaîne de désintégration du thorium 232](docs/screenshots/nuclides.png)

**Appareil**
- Identité, batterie, température, étalonnage et journal des événements.
- Son, vibreur, écran, unités et seuils d'alarme réglés depuis le Mac.
- Remises à zéro du spectre et de la dose, chacune avec confirmation.

**App**
- Anglais et français, apparence claire et sombre, quatre thèmes de spectre.
- Aide intégrée qui explique chaque mesure et chaque calcul (⌘?).

## Installation

Il faut macOS 14 ou plus récent et Xcode ou les Command Line Tools (Swift 5.10+).

```
Scripts/build-app.sh
open Radiacode.app
```

Pour le développement : `swift run Radiacode` lance l'app (en français, la langue des chaînes du code source), `swift test` lance les tests.

## Avant de commencer

- Utilisez un câble USB **de données**. Beaucoup de câbles USB-C ne font que recharger, et l'appareil n'est alors jamais détecté.
- Coupez le Bluetooth du téléphone appairé à l'appareil, ou fermez son app : deux lecteurs se partagent les mesures et chacun n'en reçoit qu'une partie.
- Une seule application peut ouvrir l'appareil en USB à la fois.

## Limites

- L'identification compare des raies ; ce n'est pas une expertise. Aucune décision de santé ou de sécurité ne doit reposer dessus.
- L'app ne calcule pas d'activité en becquerels : il faudrait l'efficacité absolue du détecteur.
- Les réglages de l'appareil sont écrits avec les commandes de la bibliothèque de référence et n'ont pas tous été essayés sur chaque firmware. L'app n'écrit jamais l'étalonnage ni le firmware.

## Organisation du projet

- `Sources/RadiacodeKit` : transport USB, protocole de l'appareil et analyse, sans interface.
- `Sources/Radiacode` : l'app SwiftUI.
- `Tests/RadiacodeKitTests` : tests de la bibliothèque.
- `Resources` : icône et traduction anglaise.

## Crédits

Le protocole USB est porté depuis la bibliothèque Python [radiacode](https://github.com/cdump/radiacode) de Maxim Andreev, sous licence MIT (voir `LICENSES/radiacode-MIT.txt`).
