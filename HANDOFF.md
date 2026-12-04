# Passation : app macOS native pour le spectromètre gamma Radiacode

## Contexte et demande

- L'utilisateur, francophone, veut une app macOS native en SwiftUI pour son **Radiacode RC-103**, branché en USB. Elle doit reprendre les fonctions de l'app Windows et aller plus loin : bel affichage du spectre, survol des pics avec attribution aux isotopes, bruit de fond soustrayable, débit en µSv/h, µR/h, cps et cpm, interface très soignée.
- L'app s'appelle **Radiacode** et le package **radiacode-osx**. L'utilisateur veut la proposer aux développeurs de Radiacode. Il faudra signaler que le nom est une marque du fabricant.
- Préférences : textes de l'interface en français ; dans les fichiers Markdown, ne pas couper les lignes.
- Dossier : `/Users/vitruves/Developer/Projects/RadioCount`. Ce n'est pas un dépôt git. Il faut encore le renommer en `radiacode-osx` et mettre à jour `.vscode/launch.json`, qui vise toujours la cible `RadioCount`.

## Ce qu'on sait de l'appareil (vérifié sur le RC-103)

- Identifiants USB : VID `0x0483`, PID `0xF123`. Interface 0 de classe vendeur, en bulk : sortie `0x01`, entrée `0x81`. Firmware 4.15, numéro de série RC-103-017196.
- **Câble** : le premier câble ne faisait que charger, l'appareil n'apparaissait pas. Il faut un câble de données.
- **Recherche du service IOKit** : les clés `idVendor`/`idProduct` au premier niveau (générées par `IOUSBHostInterface.__createMatchingDictionary`) ne trouvent rien depuis l'espace utilisateur. Il faut utiliser `IOPropertyMatch`.
- **API Swift d'IOUSBHost** : `IOUSBHostInterface(__ioService:options:queue:interestHandler:)`, `copyPipe(withAddress:)`, `pipe.__sendIORequest(with:bytesTransferred:completionTimeout:)`.
- **Origine du protocole** : porté depuis `cdump/radiacode`, une bibliothèque Python sous licence MIT. La licence est copiée dans `LICENSES/radiacode-MIT.txt`.
- **Écart avec la bibliothèque Python** : l'enregistrement temps réel (groupe 0/0) du buffer de données fait **16 octets** et non 15. Les horodatages du buffer ne sont pas fiables (issue #40), ils sont ignorés.
- **Le buffer de données se vide à chaque lecture.** Un téléphone connecté en Bluetooth « vole » donc les mesures. La cause a été confirmée et l'utilisateur a coupé le Bluetooth.
- **Unités** :
  - débit de dose = valeur brute × 10 000 en µSv/h. Vérifié : avec la source de thorium, l'appareil affiche 2,50 et le protocole donne 2,33 à 2,71 ;
  - dose cumulée = valeur brute × 10 000 en µSv. Plausible, mais pas vérifiée face à l'écran de l'appareil ;
  - µR = µSv × 100.
- **Registres** : `CPS` et `DR_urem_h` ne sont pas lisibles en lecture groupée (bit de validité à 0). `TEMP_degC` et la calibration se lisent. La lecture groupée ne renvoie que les valeurs valides. La description des registres est dans le « virtual string » `0x101`.
- **Calibration** : a0 = 3,17, a1 = 2,368, a2 = 0,000323. On a 1024 canaux, de 3 à 2764 keV.

## Structure actuelle du package

- `Package.swift` : bibliothèque `RadiacodeKit` (liée à IOKit et IOUSBHost), exécutable `Radiacode`, tests `RadiacodeKitTests`. Swift tools 5.10, macOS 14.
- `Sources/RadiacodeKit/`
  - `Device/USBTransport.swift` : transport bulk, lecture arrondie aux paquets de 64 octets, purge des données en attente à l'ouverture, traduction des codes d'erreur IOKit.
  - `Device/RadiacodeDevice.swift` : poignée de main de connexion, version du firmware, format du spectre, numéro de série, lecture du buffer de données et du spectre, remise à zéro du spectre et de la dose.
  - `Protocol/` : `ByteReader`, `DeviceRecord` (temps réel et statut : température, batterie, dose et durée), `Spectrum` (décodage des formats 0 et 1, `netCounts(subtracting:)` avec mise à l'échelle par la durée, `added(since:)` pour les tranches du spectrogramme).
  - `Analysis/GammaLibrary.swift` : environ 33 sources avec leurs raies (séries Rn-222, Th-232/thoron, U-238, U-235 et actinon, Cs-137 et 134, K-40, sources d'étalonnage, isotopes médicaux…), résolution ≈ 8,4 % à 662 keV en √E.
  - `Analysis/SpectrumAnalysis.swift` :
    - détection des pics sur le profil de significativité, avec continuum linéaire, seuil à 4σ et centroïde itératif ;
    - identification par une méthode gloutonne avec « pics revendiqués » ; une source à plusieurs raies doit apparaître dans au moins deux pics distincts ; une raie isolée sous 150 keV reste au mieux « possible » ;
    - lissage triangulaire et gaussien.
  - Résultat validé sur le vrai spectre de thorium : **Th-232 probable** (Pb-212 à 238,4, Ac-228 à 339,5 et 921, Tl-208 à 578 et 2595 keV). Am-241 ressort « possible » à 63 keV ; c'est sans doute un artefact de la zone basse énergie.
- `Sources/Radiacode/`
  - `App/RadiacodeApp.swift` : fenêtre unique et menus Spectre, Bruit de fond et Appareil.
  - `Model/` :
    - `AppModel` : `@Observable` sur le main actor ; historique, tranches de spectrogramme, mode cumulé ou récent, mesure guidée du bruit de fond, sources de référence, actions à confirmer ;
    - `DevicePoller` : file série, lecture chaque seconde, reconnexion automatique ;
    - `BackgroundStore` : sauvegarde JSON dans Application Support ;
    - `SpectrumExport` : export CSV via `NSSavePanel`.
  - `Views/` :
    - `ContentView` ;
    - `LiveReadingsBar` : cartes débit de dose, comptage, dose cumulée et appareil ;
    - `SpectrumSection` (dont `SpectrumPlot` et `PlotFrameKey`) et `SpectrumChart` : styles aire, ligne, barres et points ; échelles linéaire, racine et log ; marqueurs colorés par source ; raies de référence ;
    - `SpectrumInteractionLayer` : carte de survol et zoom par glisser ;
    - `SpectrogramView` : canvas en points, aligné sur la zone de tracé ;
    - `RateHistoryView` ; `InspectorView` (onglets Analyse, Raies, Fond) ; `DisplayOptions` (énumérations et `SourcePalette`) ; `Format` (formatage et `FlowLayout`).
- `Tests/RadiacodeKitTests/` : 14 tests, dont un sur un buffer réel capturé, des tests d'analyse sur spectres synthétiques et 5 tests de détection. **Tous passent** au 2 décembre 2026.
- `Scripts/build-app.sh` : construit `Radiacode.app` en release, avec signature ad hoc. L'icône est copiée depuis `Resources/AppIcon.icns`, qui n'existe pas encore.
- `README.md` : **obsolète**, il parle encore de RadioCount et de `build-app.sh` à la racine.

## Mise en page : corrigée (2 décembre 2026)

- **Cause** : le modificateur `.inspector` combiné à la barre d'outils. Il disposait le contenu sur 1058 à 1444 points dans une fenêtre de 920. En le retirant, le contenu mesure exactement 868 points (920 moins la barre d'outils).
- **Correction** : `ContentView` utilise un `HStack` (contenu principal, `Divider`, `InspectorView` de 360 points, masquable). Le panneau n'est plus redimensionnable à la souris.
- L'instrumentation `DebugSize` est retirée, et les préférences `showSpectrogram` et `showHistory` du domaine `local.radiacode-osx` sont remises à leur valeur par défaut. Les hauteurs idéales de la fenêtre ont été retirées de `RadiacodeApp.swift` (elles n'avaient pas d'effet).
- **Captures d'écran** : un petit script Swift lit `CGWindowListCopyWindowInfo` pour trouver l'identifiant de la fenêtre dont le propriétaire est « Radiacode », puis `screencapture -x -o -l <id> fichier.png`.

## Design retenu et état au 2 décembre 2026

- **Choix de l'utilisateur** : la direction A du canevas (app macOS native et sobre, qui suit l'apparence du système), avec le spectre sur fond noir et tracé ambre (désactivable) et une grille activable. Canevas des 5 propositions : https://claude.ai/artifact/WbcHd1hKkNPE23fpYAFnj8
- **Principe** : app grand public sur l'écran d'accueil, tout le reste via la barre d'outils (sélecteur de mode) et la barre des menus. Explications ⓘ sur place et aide intégrée fournie (⌘?).
- **Fait** :
  - quatre modes dans la barre d'outils (`AppModel.Workspace`) : Mesure, Analyse, Détection, Nucléides ; ligne d'état permanente en haut ;
  - `App/AppCommands.swift` : menus Présentation, Spectre, Analyse, Bruit de fond, Appareil, Aide ;
  - `Views/DetectionPanel.swift` et `RadiacodeKit/Analysis/Detection.swift` : ajustement gaussien par moindres carrés pondérés sur fond linéaire, pics voisins ajustés en même temps, combinaison de Stouffer pondérée, limites de Currie, part du bruit due au fond, seuil des pics réglable (5, 4 ou 3 σ). Un fond quadratique a été essayé puis retiré : il coûtait l'essentiel de la sensibilité ;
  - `RadiacodeKit/Analysis/Continuum.swift` : continuum SNIP (tracé ou retiré) ;
  - `RadiacodeKit/Analysis/DecayData.swift` et `Views/NuclideView.swift` : chaînes de désintégration (trois séries naturelles et sources courantes), activités par les équations de Bateman, diagramme avec raies en keV, membres vus et membres déduits, calculateur ; aussi en fenêtre à part (⌘D) ;
  - contributions par nucléide dans l'onglet Analyse ; spectrogramme en points ou continu, sur toute la largeur ; panneau de droite repliable (⌥⌘I) ; durées de fond de 10 min à 12 h ;
  - bibliothèque de raies portée à 47 sources (14 ajoutées, toutes à plusieurs raies : une source à raie unique proche d'une raie naturelle donnerait de faux « probable » avec cette résolution) ;
  - icône : `Scripts/make-icon.swift` écrit `Resources/AppIcon.icns` ;
  - interface en anglais par défaut, français dans Réglages › Langue (`App/AppLanguage.swift` ; prend effet au relancement). Les chaînes sources restent en français et servent de clés ; toute nouvelle chaîne doit être ajoutée à `Resources/en.lproj/Localizable.strings`, et tout sujet d'aide aux deux tableaux `HelpTopic.french` et `HelpTopic.english`. Les traductions ne sont chargées que depuis `Radiacode.app` : lancé par `swift run`, le binaire nu reste en français ;
  - bruit de fond « Jusqu'à stabilité » (durée par défaut) : `RadiacodeKit/Analysis/Stability.swift`, arrêt quand chaque bande d'énergie notable a 400 coups, 10 min au minimum, 12 h au plus ;
  - avertissement de démarrage (Bluetooth, câble de données), désactivable ;
  - README réécrit, `.vscode/launch.json` vise la cible `Radiacode`. 26 tests passent.
- **Ajouts du 2 décembre 2026 (fin de journée)**, faits par trois agents puis intégrés :
  - analyse : détection rapide par gabarits de toutes les raies (`SourceScreening.swift`, `LineFits.swift`), origine échantillon ou fond de chaque pic (`BackgroundComparison.swift`), correction d'étalonnage sur les raies identifiées (`CalibrationRefinement.swift`, appliquée à l'affichage seulement, jamais écrite dans l'appareil), trois exigences de stabilité du fond (`Stability.swift`), quatre niveaux de confiance (`IsotopeMatch.Confidence`). Validé sur spectres synthétiques seulement ;
  - appareil : lecture des réglages, seuils d'alarme, versions, événements, spectre depuis la mise sous tension ; écritures (son, vibreur, écran, unités, seuils) codées et testées octet par octet mais **jamais envoyées à l'appareil réel** ; fenêtre Appareil (`DeviceView.swift`, `DeviceController` dans `DevicePoller.swift`). Sur le firmware 4.15, les valeurs des registres sont dans les bits de poids faible, contrairement à la bibliothèque Python ;
  - interface : apparence Système / Clair / Sombre, quatre thèmes de spectre, Réglages en quatre onglets, plus aucune « bulle » (texte simple et listes), contrôles toujours présents pour éviter les sauts de mise en page, badge « récent ». `Resources/en.lproj/Localizable.strings` est maintenant tenu à la main ;
  - règle à garder : la barre d'outils, les menus et les sélecteurs ne doivent pas lire d'état qui change à chaque seconde, sinon le menu ouvert se referme (vues `Equatable` avec `.equatable()`, `model.hasSpectrum`). 73 tests passent.
- **Non fait** : premier essai réel d'une écriture de réglage sur l'appareil (à faire avec l'accord de l'utilisateur, sur un réglage anodin), renommage du dossier en `radiacode-osx`.
- **Pistes** : affiner l'étalonnage en énergie à partir des pics identifiés (le RC-103 mesure 2 579 keV pour la raie à 2 614,5) ; attention aux pics mélangés (911 et 969 keV donnent un seul pic vers 920).

## Demandé mais pas encore fait

1. **Mode détection fine** (priorité, pour le césium en Alsace après Tchernobyl). Le calcul est fait et testé dans `Sources/RadiacodeKit/Analysis/Detection.swift` (`Detection.analyze`, 5 tests) ; il reste l'interface : analyse d'une région d'intérêt autour d'une raie choisie (Cs-137 à 661,7 keV par défaut) :
   - comptage net ± σ à partir de bandes latérales, sur le spectre avec ou sans fond soustrait ;
   - seuil de décision de Currie L_C = 1,645·σ₀ et limite de détection L_D = 2,71 + 3,29·σ₀ ;
   - verdict détecté ou non, taux net, temps nécessaire pour atteindre la détection ;
   - bande de la région d'intérêt tracée sur le spectre, et seuil de sensibilité des pics réglable (4σ ou 3σ) ;
   - nouvel onglet « Détection » dans l'inspecteur, avec des conseils pratiques (échantillon de sol ou de champignons, mesure longue, fond de même durée).
2. **Extraire plus de données de l'appareil** :
   - registres en lecture groupée : seuils d'alarme `0x8000/01/14/15/08/09`, unités, son, vibreur, luminosité, `VBIAS_mV 0xC000`, `CHARGER_STATE 0xC200`, température du microcontrôleur `0xFFFF000D`, accéléromètre. Les valeurs sur 1 octet sont dans l'**octet de poids fort** du u32 (format Python `3xB`), celles sur 2 octets dans la moitié haute ;
   - événements (groupe 0/7), débit brut (groupe 0/1), spectre total `SPEC_ACCUM 0x205` comme troisième mode d'affichage, `GET_SERIAL 0x0B`, `FW_SIGNATURE 0x101`, dates du boot et du firmware ;
   - nouvel onglet « Appareil » avec le journal des événements.
3. **Finitions visuelles** : look plus technique, icône d'app (script `Scripts/make-icon.swift` vers `Resources/AppIcon.icns`), vérification visuelle par captures d'écran.
4. **Reste à faire** : mettre à jour le README (liens vers `cdump/radiacode` et réserve sur la marque), reconstruire avec `Scripts/build-app.sh`, renommer le dossier et mettre à jour `.vscode`.

## Non testé sur l'appareil, car destructif

La remise à zéro du spectre et celle de la dose (`DOSE_RESET 0x8007`, écriture de l'identifiant seul) n'ont jamais été lancées : elles effaceraient les données de l'utilisateur. Le spectre actuel contient environ une heure d'exposition à la source de thorium, sur la base d'un bruit de fond. L'utilisateur a toujours l'appareil posé sur la source.

## Ajouts du 4 décembre 2026 (analyse d'une source d'uranium, habillage)

- **Rayons X d'accompagnement** (`GammaSource.xrays`, `GammaLine.isXRay`) : Bi Kα à 76 keV pour les séries U-238 et Th-232. Ils étiquettent le pic qu'ils forment une fois la source identifiée, mais ne comptent ni dans les raies attendues, ni dans le score, ni dans les ajustements. Sur la source d'uranium de l'utilisateur, le pic de 84 keV (le plus fort du spectre) partait auparavant vers Ga-67 ou Ba-133.
- **Raies de l'ajustement d'ensemble reportées dans l'identification** (`IsotopeIdentifier.include`) : les groupes à 3 σ deviennent des raies trouvées, avec leur significativité (`IsotopeMatch.lineSignificance`). 242 et 295 keV, que la recherche de pics ne sépare pas de 352 keV, apparaissent ainsi.
- **Flanc d'une raie forte** (`SourceScreener.flankShare`) : un groupe à moins d'une largeur de pic d'une raie d'une source détectée, et plus petit que 20 % de celle-ci, est compté comme partagé. Sans cela, 609 keV de Bi-214, lu 10 keV trop bas par l'appareil, donnait Bi-207 « probable » dans 2 spectres simulés sur 24.
- **Indice d'uranium** (`UraniumParent.swift`) : pic X centré à plus de 4 keV au-dessus de 78,6 keV. Simple indice, fragile : il dépend de l'étalonnage à basse énergie, jamais vérifié sur l'appareil réel sous 200 keV. Son absence ne dit rien.
- **Interface** : panneau Analyse refait (tableau des raies attendu / mesuré par source, candidats écartés repliés, tableau des pics), bibliothèque de raies sortie du panneau vers sa propre fenêtre (menu Analyse, ⌘L) parce qu'elle était prise pour le résultat, bandeau des mesures sans cartes ni icônes, plus de dégradés sous les courbes, étiquettes de pics : seul le pic dominant d'un groupe serré est nommé. La source « Rn-222 » s'appelle désormais « Série de l'uranium 238 : radium 226, radon 222 et leurs descendants », affichée en entier.
- 82 tests passent (dont ceux ajoutés le même jour par un autre travail en cours sur `DevicePoller`, `AppModel` et `Tests/RadiacodeTests`).
- **Suite du 4 décembre (analyse)** : sous-produits d'une raie forte nommés comme tels dans la liste des pics (`PeakArtefact` : rétrodiffusion, front Compton, échappements ; raie parente à 10 σ au moins) ; contrôle de l'étalonnage toutes les 20 s de mesure (`AppModel.calibrationCheck`), affiché raie par raie dans le panneau avec le bouton « Corriger l'affichage » ; taux de comptage comparé au fond enregistré (`RateExcess`, enfin affiché) ; raies que le détecteur fusionne regroupées sur une ligne du tableau ; flanc d'une raie forte porté à 1,25 largeur et 25 % (K-40 très fort lu 1 % trop bas donnait Na-24). 85 tests passent. Sur la source d'uranium : 609 keV lu 601,5 et 1764 keV lu 1746.
- **Question à l'ouverture** (`Views/SessionPrompt.swift`) : au premier spectre reçu, s'il couvre au moins une minute, l'app demande « Reprendre » ou « Repartir de zéro ». Une fois par lancement, après l'avertissement de démarrage. « Repartir de zéro » ne touche pas à l'appareil (demande explicite de l'utilisateur) : `AppModel.startNewSample()` retient le spectre de l'appareil comme base (`Model/SessionBaseline.swift`, gardée dans les préférences) et `AppModel.spectrum` devient ce qui s'est ajouté depuis. La base tombe dès que l'appareil est remis à zéro (par l'app ou sur l'appareil), change d'étalonnage ou n'est plus le même. « Réinitialiser le spectre… » du menu efface toujours le spectre de l'appareil. Jamais vue à l'écran au moment de l'écriture.
- **Ligne « Échantillon » du mode Mesure** (`Views/MeasureBar.swift`) : durée, verdict de comptage face au fond, puis Pause/Reprendre, « Nouvel échantillon » (menu : sans limite, 1 à 60 min, retour au spectre complet de l'appareil) et « Rapport… » (`Model/MeasurementReport.swift`, texte brut). La pause fige `AppModel.spectrum` ; à la reprise, la base devient « spectre de l'appareil moins spectre figé », donc ce qui a été compté pendant la pause est écarté. Une durée fixée met en pause à l'échéance (son système « Glass »). Les contrôles sont dans une vue `Equatable` séparée du texte qui change chaque seconde. Menu Spectre : rapport ⇧⌘E, nouvel échantillon ⇧⌘N, pause ⌘P. Le bandeau de dose affiche aussi moyenne et maximum sur l'historique gardé (2 h). Rien de tout cela n'a été vu à l'écran au moment de l'écriture.
- **Échantillons sur disque** (`Model/SampleFile.swift`, JSON : date, numéro de série, spectre brut) : « Enregistrer › Échantillon » et « Ouvrir… » dans la ligne Échantillon et le menu Spectre (⌘S, ⌘O). `AppModel.show(_:named:)` remplace `spectrum` par celui du fichier et ignore les lectures tant que `openedSample` est posé ; `closeSample()` rend la mesure en direct. L'analyse n'est pas stockée, elle est refaite ; le fond appliqué est celui enregistré dans l'app (le fichier n'emporte pas le sien).
- **Déconvolution** (`RadiacodeKit/Analysis/Deconvolution.swift`, Richardson-Lucy, réponse gaussienne à 80 % de la largeur du détecteur, 20 itérations) : option d'affichage « Affiner les pics » hors mode Mesure. Jamais utilisée par l'analyse. Recalculée à chaque tracé (0,3 s en debug, non mesurée en release). Même fichier : `SourceScreening.remainingTime(for:measured:)`, durée restante avant le seuil pour une source entre 2 σ et le seuil (√t), affichée sous les isotopes possibles.
- **Largeur des pics mesurée** (`RadiacodeKit/Analysis/Resolution.swift`) : sur les raies d'ancrage de l'étalonnage qui sont isolées (aucun voisin d'une autre source, ni voisin de la même source valant plus de 20 % de la raie, à moins de 3,5 largeurs), ajustement forme + continuum droit pour 31 largeurs, parabole sur le χ². Retrouve 8,8 % sur le détecteur simulé ; le doublet du Co-60 lisait 20 % trop étroit, d'où la règle d'isolement. `GammaLibrary.resolutionScale` est un `@TaskLocal` : `AppModel.analyze()` exécute toute l'analyse sous `withValue(resolutionScale)`, sans changer aucune signature ; les vues (déconvolution, bandes de détection) gardent la largeur par défaut. La ligne « Largeur des pics » de la section Étalonnage propose « Utiliser » quand l'écart dépasse 5 % et que l'incertitude est sous 5 % ; le réglage est gardé dans les préférences (`resolutionScale`). Jamais essayée sur un spectre réel.
- **Panneau « α β » du mode Mesure** (`Views/ParticleView.swift`, 340 pt à droite du spectre ; bouton à bascule de la ligne Échantillon, bouton « Panneau latéral » de la barre d'outils et ⌥⌘I en mode Mesure ; préférences `showParticles`, `sourceDistance`). Chiffré et recalculé à chaque analyse : `SourceEvidence.activity(atDistance:)` (`RadiacodeKit/Analysis/AssociatedRadiation.swift`) divise le taux net du groupe de raies principal par les gammas par désintégration, par `DetectorResponse.photopeakEfficiency` (8 % à 662 keV, en E^-1,35, plafonné à 90 % : courbe estimée, aucune donnée constructeur) et par la part géométrique d'un cristal de 1 cm à la distance saisie ; `RadiationInference` donne ensuite les α et β par désintégration de la tête de chaîne (Ra-226 pour « Rn-222 », U-238 avec l'indice d'uranium). Sous 2 σ, seule la limite supérieure ISO 11929 est affichée. Première version (vue remplaçant le spectre, sans chiffres) rejetée par l'utilisateur : « pas quantitatif » et « mal intégré ». Jamais vu à l'écran, efficacité jamais confrontée à une source d'activité connue.
- **Export N42 et SPE** (`Model/SpectrumExport.swift`, menu Enregistrer de la ligne Échantillon et menu Spectre) : N42.42-2012 avec le fond en second `RadMeasurement`, SPE de l'AIEA. Écrits de mémoire de la norme, vérifiés bien formés par test, jamais ouverts dans InterSpec : à faire avant de les dire compatibles.
- **Limites ISO 11929** (`RadiacodeKit/Analysis/CharacteristicLimits.swift`) : meilleure estimation, intervalle à 95 % et limite supérieure unilatérale d'une grandeur non négative ; deux lignes « Valeur vraie » et « Taux vrai » dans le panneau Détection, à côté des limites de Currie déjà présentes.
- **Décomposition sur références** (`RadiacodeKit/Analysis/Decomposition.swift`, NNLS de Lawson-Hanson ; `Model/ReferenceStore.swift`, `references.json` dans Application Support) : le spectre affiché est ajusté comme somme des spectres de référence de l'utilisateur (moins le fond du jour de leur enregistrement) et du fond enregistré, sur des bins d'une demi-largeur de pic. Section « Décomposition sur vos références » du panneau d'Analyse, visible dès qu'une référence existe sur la même grille d'énergie ; suppression par clic droit. Les tests de `AppModel` lisent le vrai `references.json` de la machine. Aucune référence réelle n'a encore été enregistrée ni essayée.
