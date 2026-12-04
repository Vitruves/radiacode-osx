# Radiacode pour macOS

Une app macOS native pour le spectromètre gamma Radiacode RC-103, branché en USB. Simple à l'écran principal, avec les outils avancés à un clic dans la barre d'outils et la barre des menus.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-000000?logo=apple&logoColor=white) ![Swift 5.10+](https://img.shields.io/badge/Swift-5.10%2B-F05138?logo=swift&logoColor=white) ![Version 1.0.0](https://img.shields.io/badge/version-1.0.0-2ea44f) ![Radiacode RC-103](https://img.shields.io/badge/device-Radiacode%20RC--103-f5a623) ![USB](https://img.shields.io/badge/connection-USB-8e8e93) ![App: English, Français](https://img.shields.io/badge/app-English%20%C2%B7%20Fran%C3%A7ais-0a84ff)

[English](../README.md) · **Français** · [Deutsch](README.de.md) · [Español](README.es.md) · [Italiano](README.it.md) · [日本語](README.ja.md)

![Mode Mesure : débit de dose, comptage et spectre gamma d'une source d'uranium, fond soustrait](screenshots/measure.png)

> « Radiacode » est une marque de son fabricant. Cette app est indépendante et n'est ni éditée ni approuvée par lui.

## Pour commencer

Il faut macOS 14 ou plus récent et Xcode ou les Command Line Tools (Swift 5.10+).

```
Scripts/build-app.sh
open Radiacode.app
```

Branchez ensuite l'appareil. S'il n'est pas trouvé :

- Utilisez un câble USB **de données**. Beaucoup de câbles USB-C ne font que recharger, et l'appareil n'est alors jamais détecté.
- Coupez le Bluetooth du téléphone appairé à l'appareil, ou fermez son app : deux lecteurs se partagent les mesures et chacun n'en reçoit qu'une partie.
- Fermez toute autre application qui utilise l'appareil : une seule peut l'ouvrir en USB à la fois.

## Les quatre modes

La barre d'outils bascule entre quatre modes (⌘1 à ⌘4). L'aide intégrée explique chaque mesure et chaque calcul (⌘?).

### Mesure

- Débit de dose (µSv/h, µR/h), comptage (cps, cpm) et dose au détecteur cumulée pendant la session (µSv).
- Spectre gamma en keV, cumulé ou sur les dernières secondes, en échelle linéaire, racine ou logarithmique.
- Sources reconnues nommées en clair, classées d'improbable à très probable.

### Analyse

- Recherche de pics, identification des isotopes sur une bibliothèque de 47 sources, part de chaque nucléide.
- Bruit de fond superposé ou soustrait ; chaque pic indique s'il vient de l'échantillon ou du fond.
- Continuum SNIP, lissage, zoom, raies de référence, spectrogramme (points ou carte de chaleur), historique du débit, export CSV.
- Étalonnage en énergie corrigé sur les raies identifiées, pour la session seulement.

![Mode Analyse : spectre, spectrogramme, historique et panneau d'identification](screenshots/analysis.png)

### Détection

- Recherche ciblée d'un nucléide, même à l'état de trace : chaque raie ajustée avec la forme de pic du détecteur, raies combinées, verdict donné avec le seuil de décision et la limite de détection de Currie.
- Reconnaissance rapide d'une source forte en quelques dizaines de secondes.

![Mode Détection : raies ajustées et limites de Currie pour l'uranium 235](screenshots/detection.png)

### Nucléides

- Chaînes de désintégration avec demi-vies et raies gamma, membres vus dans le spectre et membres déduits.
- Activité dans le temps par les équations de Bateman, et calculateur d'activité.
- Nucléide choisi dans un tableau périodique.

![Mode Nucléides : la chaîne de désintégration du radon 222, avec les membres vus dans le spectre](screenshots/nuclides.png)

### Appareil et app

- Identité, batterie, température, étalonnage et journal des événements de l'appareil.
- Son, vibreur, écran, unités et seuils d'alarme réglés depuis le Mac ; remises à zéro du spectre et de la dose, chacune avec confirmation.
- Anglais et français, apparence claire et sombre, quatre thèmes de spectre.

## Mesurer un échantillon : retirer le bruit de fond

Sans aucun échantillon, le détecteur compte déjà : descendants du radon de l'air, potassium 40 et thorium des murs et du sol, rayons cosmiques, et une faible radioactivité propre à l'appareil. Pour voir ce qu'apporte un objet, enregistrez d'abord ce fond.

1. **Le fond.** Éloignez tout échantillon, puis menu Bruit de fond › Mesurer le bruit de fond. L'app remet le spectre à zéro, compte, et enregistre la référence d'elle-même.
2. **L'échantillon.** Placez-le contre le dos de l'appareil, au repère du cristal, et lancez « Mesurer un échantillon » : le spectre repart de zéro, fond soustrait.
3. **Le résultat.** Les pics qui restent viennent de l'échantillon.

Le fond se compte sur une durée fixe (10 min à 12 h) ou **jusqu'à stabilité**, le choix par défaut : l'app s'arrête d'elle-même quand le taux de comptage de chaque bande d'énergie significative est connu à la précision choisie, et affiche le temps restant estimé. L'exigence se règle dans Réglages › Mesure :

| Exigence | Précision par bande | Durée minimale | Durée typique en intérieur | Pour |
| --- | --- | --- | --- | --- |
| Rapide | 10 % | 5 min | environ 6 min | Un échantillon nettement actif |
| Standard (par défaut) | 5 % | 10 min | environ 25 min | L'usage courant |
| Précise | 2,5 % | 30 min | environ 1 h 35 | Les raies faibles et les traces |

Un spectre déjà accumulé dans l'appareil peut aussi servir de fond (Bruit de fond › Utiliser le spectre actuel comme fond).

Une fois le fond enregistré :

- Il est **superposé** en gris sous le spectre, ou **soustrait** pour montrer les coups nets ; l'identification et la détection travaillent alors sur le spectre net.
- Chaque pic indique s'il vient de l'échantillon, de l'échantillon et du fond, ou du fond seul. La raie est ajustée séparément dans les deux spectres et les taux sont comparés à 3 σ.
- Le mode Détection affiche la part du bruit due au fond : au-delà de la moitié, allonger le fond aide davantage qu'allonger la mesure.
- Il est conservé d'un lancement à l'autre, jusqu'à ce qu'il soit remplacé ou supprimé.

Mesurez le fond au même endroit et dans la même position que l'échantillon, peu avant ou peu après : le radon varie d'une heure à l'autre et d'une pièce à l'autre. Pour une trace, comptez le fond au moins aussi longtemps que l'échantillon.

**Exemple : l'uranium.** Les raies les plus fortes d'un minerai d'uranium sont celles du plomb 214 et du bismuth 214 (295, 352, 609, 1120, 1764 keV), qui sont aussi celles du radon de l'air de la pièce : seul un fond enregistré dit quelle part revient à l'échantillon. L'uranium purifié (verre à l'uranium, émaux, uranium appauvri) n'a pas ces descendants et montre à la place le thorium 234 (63 et 93 keV), l'uranium 235 (186 keV) et une faible raie du protactinium 234m à 1001 keV.

## Limites

- L'identification compare des raies ; ce n'est pas une expertise. Aucune décision de santé ou de sécurité ne doit reposer dessus.
- L'app ne calcule pas d'activité en becquerels : il faudrait l'efficacité absolue du détecteur.
- Développée et testée sur un RC-103. Les réglages de l'appareil sont écrits avec les commandes de la bibliothèque de référence et n'ont pas tous été essayés sur chaque firmware. L'app n'écrit jamais l'étalonnage ni le firmware.

## Développement

`swift run Radiacode` lance l'app (en français, la langue des chaînes du code source) ; `swift test` lance les tests.

- `Sources/RadiacodeKit` : transport USB, protocole de l'appareil et analyse, sans interface.
- `Sources/Radiacode` : l'app SwiftUI.
- `Tests/RadiacodeKitTests` : tests de la bibliothèque.
- `Resources` : icône et traductions.

## Crédits

Le protocole USB est porté depuis la bibliothèque Python [radiacode](https://github.com/cdump/radiacode) de Maxim Andreev, sous licence MIT (voir [`LICENSES/radiacode-MIT.txt`](../LICENSES/radiacode-MIT.txt)).
