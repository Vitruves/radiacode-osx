# Radiactive pour macOS

**Un banc complet de spectrométrie gamma pour le Radiacode RC-103, natif sur Mac.** Branchez le détecteur en USB et lisez le débit de dose et le spectre en direct, nommez les isotopes, traquez la trace d'un nucléide avec de vraies limites de détection, et suivez sa chaîne de désintégration. Simple à l'écran principal, avec les outils avancés à un clic.

<p align="center"><a href="https://github.com/Vitruves/radiactive-osx/releases/latest/download/Radiactive.dmg"><img src="https://img.shields.io/badge/T%C3%A9l%C3%A9charger-Radiactive%20pour%20macOS-0a84ff?style=for-the-badge&logo=apple&logoColor=white" alt="Télécharger Radiactive pour macOS" height="56"></a></p>

<p align="center"><b><a href="https://github.com/Vitruves/radiactive-osx/releases/latest/download/Radiactive.dmg">Radiactive.dmg</a></b> · version 2.1.1 · macOS 14 ou plus récent · Apple Silicon et Intel · 6 Mo · <a href="https://github.com/Vitruves/radiactive-osx/releases">toutes les versions</a></p>

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-000000?logo=apple&logoColor=white) ![Swift 5.10+](https://img.shields.io/badge/Swift-5.10%2B-F05138?logo=swift&logoColor=white) ![Version 2.1.1](https://img.shields.io/badge/version-2.1.1-2ea44f) ![Radiacode RC-103](https://img.shields.io/badge/device-Radiacode%20RC--103-f5a623) ![USB](https://img.shields.io/badge/connection-USB-8e8e93) ![App: English, Français](https://img.shields.io/badge/app-English%20%C2%B7%20Fran%C3%A7ais-0a84ff)

[English](../README.md) · **Français** · [Deutsch](README.de.md) · [Español](README.es.md) · [Italiano](README.it.md) · [日本語](README.ja.md)

![Mode Mesure : débit de dose, comptage et spectre gamma d'une source d'uranium, fond soustrait](screenshots/measure.png)

> « Radiacode » est une marque de son fabricant. Cette app est indépendante et n'est ni éditée ni approuvée par lui.

## Installation

1. **Téléchargez** [Radiactive.dmg](https://github.com/Vitruves/radiactive-osx/releases/latest/download/Radiactive.dmg), ouvrez-le et glissez Radiactive dans Applications.
2. **Premier lancement.** L'app est signée mais pas notarisée par Apple, macOS la bloque donc une fois. Ouvrez-la, fermez l'avertissement, puis allez dans Réglages Système › Confidentialité et sécurité et cliquez sur **Ouvrir quand même**. Dans le Terminal, `xattr -dr com.apple.quarantine /Applications/Radiactive.app` fait la même chose.
3. Branchez ensuite l'appareil. S'il n'est pas trouvé :
   - Utilisez un câble USB **de données**. Beaucoup de câbles USB-C ne font que recharger, et l'appareil n'est alors jamais détecté.
   - Coupez le Bluetooth du téléphone appairé à l'appareil, ou fermez son app : deux lecteurs se partagent les mesures et chacun n'en reçoit qu'une partie.
   - Fermez toute autre application qui utilise l'appareil : une seule peut l'ouvrir en USB à la fois.

## Ce qu'elle fait

La barre d'outils bascule entre quatre modes (⌘1 à ⌘4). L'aide intégrée explique chaque mesure et chaque calcul (⌘?).

### Mesure

- Débit de dose (µSv/h, µR/h), comptage (cps, cpm) et dose au détecteur pendant la session, avec moyenne et maximum.
- Spectre gamma en keV, cumulé ou sur les dernières secondes, en échelle linéaire, racine ou logarithmique.
- Sources reconnues nommées en clair, classées d'improbable à très probable.
- Échantillons : repartir de zéro sans effacer l'appareil, pause, durée fixée, enregistrement et réouverture, rapport en texte brut.
- Émission α et β déduite de la chaîne de désintégration de la source reconnue, avec une activité estimée.

### Analyse

- Recherche de pics et identification des isotopes sur une bibliothèque de 47 sources, avec l'intensité attendue et mesurée raie par raie.
- Part de chaque nucléide, candidats écartés listés avec la raison, artefacts d'une raie forte nommés comme tels.
- Bruit de fond superposé ou soustrait ; chaque pic indique s'il vient de l'échantillon ou du fond.
- Spectrogramme (points ou carte de chaleur), historique du débit, continuum, lissage, affinage des pics, zoom, raies de référence.
- Décomposition du spectre sur vos propres sources de référence.
- Export CSV, N42.42 et SPE de l'AIEA.

![Mode Analyse : spectre, spectrogramme, historique et panneau d'identification](screenshots/analysis.png)

### Détection

- Recherche ciblée d'un nucléide, même à l'état de trace : chaque raie ajustée avec la forme de pic du détecteur, raies combinées en un seul verdict.
- Seuil de décision et limite de détection de Currie, meilleure estimation, intervalle à 95 % et limite supérieure ISO 11929.
- Part du bruit due au fond, et temps restant avant que le signal franchisse le seuil.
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

## Sous le capot : les algorithmes

Toute l'analyse est dans `RadiacodeKit`, une bibliothèque sans interface, couverte par 118 tests.

| Tâche | Méthode |
| --- | --- |
| **Recherche de pics** | Profil de significativité sur un continuum local linéaire, seuil à 5, 4 ou 3 σ, centroïde itératif. |
| **Identification des isotopes** | Appariement glouton des pics aux raies de la bibliothèque, avec pics revendiqués ; une source à plusieurs raies doit apparaître dans deux pics distincts ; quatre niveaux de confiance. |
| **Dépistage des sources** | Toutes les raies de chaque source ajustées comme gabarit par moindres carrés pondérés, variances de Poisson ; les raies que le détecteur ne sépare pas sont ajustées en un seul groupe. |
| **Détection de traces** | Ajustements gaussiens sur continuum local linéaire, pics voisins ajustés ensemble, combinaison de Stouffer pondérée des raies. |
| **Limites de détection** | L<sub>C</sub> et L<sub>D</sub> de Currie ; limites caractéristiques ISO 11929 pour une grandeur qui ne peut pas être négative. |
| **Bruit de fond** | Le comptage s'arrête de lui-même quand chaque bande d'énergie significative atteint la précision choisie ; chaque raie ajustée dans les deux spectres et comparée à 3 σ. |
| **Continuum** | SNIP (écrêtage itératif non linéaire des pics, sensible à la statistique). |
| **Affinage des pics** | Déconvolution de Richardson-Lucy avec la réponse gaussienne du détecteur, pour l'affichage seulement. |
| **Étalonnage en énergie** | Affiné sur les raies identifiées et contrôlé toutes les 20 s ; appliqué à l'affichage, jamais écrit dans l'appareil. |
| **Résolution** | Largeur des pics mesurée sur les raies isolées par balayage du χ², face aux 8,4 % à 662 keV par défaut. |
| **Reconnaissance de forme** | Rapport de vraisemblance sur 48 bandes d'énergie de largeur ∝ √E face à des spectres de référence mesurés : mesures RC-101 du SÚRO, 36 spectres de l'Open Gamma Project, et les vôtres. |
| **Décomposition** | Moindres carrés non négatifs (Lawson-Hanson) sur vos spectres de référence et le fond. |
| **Artefacts et indices** | Rétrodiffusion, front Compton et pics d'échappement d'une raie forte ; rayons X d'accompagnement ; indice d'uranium tiré du décalage du pic X. |
| **Désintégration** | Équations de Bateman le long de la chaîne ; α et β par désintégration pour une chaîne à l'équilibre. |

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
- Les activités en becquerels ne sont que des ordres de grandeur : elles reposent sur une courbe d'efficacité estimée, pas sur des données du fabricant, et n'ont pas été confrontées à une source d'activité connue.
- Développée et testée sur un RC-103. Les réglages de l'appareil sont écrits avec les commandes de la bibliothèque de référence et n'ont pas tous été essayés sur chaque firmware. L'app n'écrit jamais l'étalonnage ni le firmware.

## Développement

La compilation demande Xcode (Swift 5.10+). `Scripts/build-app.sh` construit `Radiactive.app` pour Apple Silicon et Intel, `Scripts/make-dmg.sh` l'emballe dans `Radiactive.dmg`, et `./bump_version.sh major|minor|patch|X.Y.Z` met à jour la version dans l'app et les README. `swift run Radiactive` lance l'app (en français, la langue des chaînes du code source) ; `swift test` lance les tests.

- `Sources/RadiacodeKit` : transport USB, protocole de l'appareil et analyse, sans interface.
- `Sources/Radiactive` : l'app SwiftUI.
- `Tests/RadiacodeKitTests` : tests de la bibliothèque.
- `Resources` : icône et traductions.

## Crédits

Le protocole USB est porté depuis la bibliothèque Python [radiacode](https://github.com/cdump/radiacode) de Maxim Andreev, sous licence MIT (voir [`LICENSES/radiacode-MIT.txt`](../LICENSES/radiacode-MIT.txt)).

Spectres de référence : mesures RC-101 de Jan Helebrant, SÚRO (Institut national de radioprotection, Prague), [CC BY-SA 4.0](https://github.com/juhele/opengeodata/tree/master/amateur_spectrometry/_SURO_data) ; [Gamma Spectrum Database](https://github.com/OpenGammaProject/Gamma-Spectrum-Database) de l'Open Gamma Project, GPLv3 (la licence et les fichiers d'origine sont dans l'app).
