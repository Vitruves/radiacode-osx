import SwiftUI

/// The built-in manual: what is measured, how to read it, and how each calculation works.
struct HelpView: View {
    @State private var selection: HelpTopic.ID? = HelpTopic.all[0].id
    @State private var search = ""

    var body: some View {
        let topics = HelpTopic.all.filter { search.isEmpty || $0.title.localizedCaseInsensitiveContains(search) || $0.text.localizedCaseInsensitiveContains(search) }
        NavigationSplitView {
            List(selection: $selection) {
                ForEach(HelpTopic.Group.allCases) { group in
                    let members = topics.filter { $0.group == group }
                    if !members.isEmpty {
                        Section(group.title) {
                            ForEach(members) { Label($0.title, systemImage: $0.symbol).tag($0.id) }
                        }
                    }
                }
            }
            .searchable(text: $search, placement: .sidebar, prompt: "Chercher dans l'aide")
            .navigationSplitViewColumnWidth(min: 220, ideal: 250)
        } detail: {
            if let topic = HelpTopic.all.first(where: { $0.id == selection }) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(topic.title).font(.largeTitle.bold())
                        ForEach(Array(topic.text.components(separatedBy: "\n\n").enumerated()), id: \.offset) { _, block in
                            if block.hasPrefix("## ") {
                                Text(block.dropFirst(3)).font(.title3.bold()).padding(.top, 8)
                            } else if block.hasPrefix("    ") {
                                Text(block.trimmingCharacters(in: .whitespaces))
                                    .font(.body.monospaced())
                                    .padding(10)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(.background.secondary, in: RoundedRectangle(cornerRadius: 6))
                            } else {
                                Text(LocalizedStringKey(block))
                                    .lineSpacing(3)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .textSelection(.enabled)
                    .frame(maxWidth: 680, alignment: .leading)
                    .padding(28)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                ContentUnavailableView("Choisissez un sujet", systemImage: "questionmark.circle")
            }
        }
    }
}

struct HelpTopic: Identifiable {
    enum Group: CaseIterable, Identifiable {
        case start, measures, algorithms, device
        var id: Self { self }

        var title: String {
            switch self {
            case .start: String(localized: "Pour commencer")
            case .measures: String(localized: "Les mesures")
            case .algorithms: String(localized: "Les calculs")
            case .device: String(localized: "L'appareil")
            }
        }
    }

    let id: String
    let group: Group
    let title: String
    let symbol: String
    let text: String

    /// The manual in the language of the interface.
    static let all = AppLanguage.current == .french ? french : english

    static let french: [HelpTopic] = [
        HelpTopic(id: "start", group: .start, title: "Premiers pas", symbol: "play.circle", text: """
        Branchez le Radiacode en USB avec un **câble de données** (un câble de simple recharge ne suffit pas). L'app le trouve seule ; la ligne en haut de la fenêtre indique son numéro de série.

        Coupez le Bluetooth du téléphone pendant l'utilisation : l'appareil ne garde pas ses mesures une fois lues, et deux lecteurs se les partageraient.

        ## Quatre modes, dans la barre d'outils

        **Mesure** montre l'essentiel : le débit de dose, le spectre et les sources reconnues. C'est le mode pour tous les jours. Sa ligne « Échantillon » donne la durée de la mesure et la compare au bruit de fond enregistré. « Nouvel échantillon » repart de zéro dans l'app sans effacer le spectre du Radiacode, au besoin pour une durée fixée, au bout de laquelle la mesure s'arrête avec un signal sonore. « Pause » suspend le comptage dans l'app : ce que l'appareil compte entre-temps est laissé de côté à la reprise. « Enregistrer » garde l'échantillon dans un fichier pour l'analyser plus tard (« Ouvrir… » le recharge à la place de la mesure en direct, qui continue sans être affichée ; « Revenir au direct » la retrouve), ou écrit un rapport en texte : durée, comptage, débit de dose, comparaison au fond, sources et pics. Un échantillon rouvert est analysé de nouveau, avec le bruit de fond actuellement enregistré s'il a la même échelle d'énergie. Le bouton « α β » (ou le panneau latéral, ⌥⌘I) ouvre à côté du spectre l'estimation en continu des particules alpha et bêta émises dans les sources reconnues : l'activité de chaque source est tirée du taux net de ses raies gamma, de l'efficacité du cristal et de la distance que vous indiquez, puis la chaîne de désintégration donne les particules par seconde. C'est une estimation à un facteur 2 près pour une source ponctuelle et nue, pas une mesure. À l'ouverture, l'app demande s'il faut reprendre la mesure en cours ou repartir de zéro.

        **Analyse** ajoute tous les réglages du spectre, le spectrogramme, l'historique et un panneau latéral : isotopes, comptage, contributions, pics, étalonnage, bruit de fond. Dans le menu Affichage, « Affiner les pics » trace le spectre déconvolué (méthode de Richardson-Lucy) : les pics que le cristal élargit se resserrent, et deux raies voisines d'environ une largeur de pic se séparent. C'est une vue, le bruit y est amplifié : la recherche des pics et l'identification se font toujours sur le spectre compté. Pour une source encore seulement possible, le panneau estime la durée de mesure qu'il faudrait de plus pour conclure, si son signal se maintient. La bibliothèque de raies a sa propre fenêtre (menu Analyse, ⌘L).

        **Détection** cherche un nucléide précis, même à l'état de trace.

        **Nucléides** explique d'où viennent les raies : chaînes de désintégration, évolution des activités, calculateur.

        Tout ce qui n'est pas à l'écran se trouve dans la barre des menus : Présentation, Spectre, Analyse, Bruit de fond, Appareil. Les petits ⓘ ouvrent une explication courte là où vous êtes.

        ## Les réglages

        Radiactive › Réglages (⌘,) rassemble les choix durables : la langue (anglais ou français), l'apparence de l'app (système, clair ou sombre), le thème du spectre (noir et ambre, ardoise, papier, ou celui de l'app), le tracé et le spectrogramme par défaut, le seuil des pics et la durée proposée pour le bruit de fond. Ce sont les mêmes réglages que dans la fenêtre et la barre des menus : changer l'un change l'autre.
        """),
        HelpTopic(id: "workflow", group: .start, title: "Mesurer un échantillon", symbol: "list.number", text: """
        Pour savoir ce que contient un objet, comparez-le à ce que le détecteur voit sans lui.

        **1. Le bruit de fond.** Éloignez tout échantillon. Menu Bruit de fond › Mesurer le bruit de fond, et choisissez une durée. L'app remet le spectre à zéro, compte, puis enregistre la référence.

        **2. L'échantillon.** Posez-le contre le dos de l'appareil, au niveau du repère du cristal. Lancez « Mesurer un échantillon » : le spectre repart de zéro et le fond est soustrait.

        **3. La lecture.** Les pics qui restent viennent de l'échantillon. Le mode Analyse les attribue ; le mode Détection répond à la question « y a-t-il du césium 137 ? » avec un niveau de confiance.

        ## Quelle durée ?

        Pour un objet nettement actif (manchon de lampe, minéral, cadran au radium), quelques minutes suffisent. Pour une trace (césium dans des champignons ou de la terre), comptez plusieurs heures pour le fond comme pour l'échantillon. La précision progresse comme la racine carrée du temps : quatre fois plus long pour deux fois mieux.
        """),
        HelpTopic(id: "dose", group: .measures, title: "Débit de dose et comptage", symbol: "gauge.with.dots.needle.33percent", text: """
        **Le taux de comptage** (cps, coups par seconde, ou cpm, par minute) est ce que le détecteur mesure réellement : le nombre de photons gamma qui ont interagi dans le cristal.

        **Le débit de dose** (µSv/h) est calculé par l'appareil à partir des coups et de leur énergie. Il estime l'effet du rayonnement sur le corps. 1 µSv/h vaut environ 100 µR/h.

        ## Ordres de grandeur

        Le fond naturel se situe entre 0,05 et 0,3 µSv/h selon le sol et l'altitude. En avion de ligne : 2 à 5 µSv/h. Une radiographie dentaire : environ 5 µSv en une fois. L'exposition naturelle moyenne en France : environ 3 000 µSv par an, soit 0,3 µSv/h en moyenne.

        ## L'incertitude

        Les désintégrations arrivent au hasard. Sur N coups comptés, l'incertitude statistique est de √N : 100 coups donnent ±10 %, 10 000 coups ±1 %. Le pourcentage affiché à côté de la valeur est celui que l'appareil annonce pour sa propre moyenne glissante.

        **La dose de la session** part de zéro à l’ouverture de l’app. Elle cumule les débits gamma mesurés à l’emplacement du détecteur, fond naturel compris, pendant les périodes de mesure. Le compteur propre au Radiacode reste consultable dans la fenêtre Appareil.

        ## Distance et durée

        Les rayons gamma peuvent atteindre le corps à distance. Tenir un échantillon rapproche surtout la main de la source. Un détecteur posé contre l’échantillon mesure le champ à cet endroit. Pour estimer le débit au niveau du torse, placez le détecteur à la position du torse.

        Pour une source petite devant la distance, sans écran et avec peu de diffusion, le débit dû à la source varie approximativement comme **1/r²**. Par exemple, passer de 10 à 20 cm du centre d’une petite source ramène sa contribution à environ un quart. Le fond ambiant s’y ajoute. Au contact d’un échantillon étendu, cette approximation devient peu fiable. À débit constant, la dose reçue est proportionnelle au temps d’exposition.
        """),
        HelpTopic(id: "spectrum", group: .measures, title: "Lire un spectre gamma", symbol: "waveform.path.ecg", text: """
        Le cristal d'iodure de césium émet un éclair de lumière pour chaque photon gamma, d'autant plus fort que le photon a déposé d'énergie. L'appareil classe ces éclairs dans 1024 canaux, convertis en énergie (keV) par un étalonnage : E = a₀ + a₁·c + a₂·c².

        ## Les pics

        Un nucléide émet des photons d'énergies fixes. Quand un photon dépose toute son énergie, il tombe dans le **pic d'absorption totale**, à l'énergie de la raie. C'est la signature qu'on cherche : 661,7 keV pour le césium 137, 1460,8 keV pour le potassium 40.

        ## Le reste

        Souvent le photon ne dépose qu'une partie de son énergie avant de ressortir (effet Compton) : cela forme un plateau continu sous chaque pic, terminé par un **front Compton**. Un petit cristal comme celui du RC-103 laisse échapper beaucoup de photons de haute énergie : les pics au-delà de 1 MeV sont faibles, et le continuum important.

        Vers 200 keV apparaît le **pic de rétrodiffusion** (photons renvoyés par les matériaux voisins) ; vers 75 keV, les rayons X du plomb ou du bismuth. Ce ne sont pas des raies du nucléide.

        ## La résolution

        Un pic n'est pas une ligne fine mais une cloche : sa largeur à mi-hauteur vaut environ 8,4 % de l'énergie à 662 keV (soit 56 keV) et varie comme la racine de l'énergie. Deux raies plus proches que cette largeur se confondent en un seul pic. C'est la principale limite d'un détecteur à scintillation, et la raison pour laquelle l'app exige plusieurs raies avant d'annoncer une source.

        ## Les échelles

        **Log** montre à la fois les grands et les petits pics : c'est l'échelle de travail. **Lin** respecte les proportions réelles. **√** est un compromis où le bruit statistique a la même hauteur partout.
        """),
        HelpTopic(id: "spectrogram", group: .measures, title: "Spectrogramme et spectre récent", symbol: "square.grid.3x3.fill", text: """
        Le spectre **cumulé** additionne tout depuis la dernière remise à zéro : il devient de plus en plus net. Le spectre **récent** ne garde que les dernières secondes : il réagit vite, utile pour chercher une source en se déplaçant.

        Le **spectrogramme** empile ces tranches de temps : l'énergie en abscisse, alignée sur le spectre, le temps vers le bas, la couleur selon le nombre de coups (bleu, cyan, jaune, rouge). Une source qu'on approche fait apparaître des bandes verticales à ses énergies.

        Deux rendus : **Points**, où chaque cellule est un point séparé, lisible à faible comptage ; **Continu**, une image pleine, plus lisible quand le comptage est élevé. La durée d'une ligne se règle de 1 à 10 secondes.

        ## Identifier sur le spectre récent

        En mode **Récent**, l'identification et la détection ne portent que sur la dernière fenêtre (10 s à 5 min, réglable à côté du sélecteur). La mention « récent · 30 s » le rappelle à côté des sources reconnues et des isotopes identifiés. Cette fenêtre contient peu de coups : les sources apparaissent et disparaissent d'une seconde à l'autre. C'est normal ; pour un résultat stable, repassez en **Cumulé**.
        """),
        HelpTopic(id: "background", group: .measures, title: "Le bruit de fond", symbol: "square.stack.3d.down.right", text: """
        Sans aucun échantillon, le détecteur compte déjà : descendants du radon dans l'air, potassium 40 et thorium des murs et du sol, rayons cosmiques, et une faible radioactivité propre aux matériaux de l'appareil.

        Soustraire ce spectre de référence, ramené à la même durée, ne laisse que ce qu'apporte l'échantillon. Les pics du fond disparaissent, y compris ceux qui viennent du détecteur lui-même.

        ## Le prix de la soustraction

        Une soustraction ajoute du bruit : la variance du résultat est la somme de celle de la mesure et de celle du fond, cette dernière multipliée par (durée de la mesure / durée du fond)². Un fond court soustrait d'une longue mesure domine donc le bruit. Le mode Détection affiche la part du bruit due au fond ; au-delà de la moitié, mieux vaut allonger le fond que la mesure.

        ## Combien de temps ?

        Avec la durée « Jusqu'à stabilité », l'app arrête la mesure quand la forme du spectre ne bouge plus. Elle découpe la plage d'énergie en 8 bandes et attend que le taux de comptage de chaque bande notable (au moins 2 % des coups) soit connu à 5 % près, soit 400 coups par bande, avec un minimum de 10 minutes. Dans un fond naturel, cela prend environ 25 minutes. Réglages › Mesure propose deux autres exigences : Rapide (10 %, 5 minutes au moins, environ 6 minutes) pour un échantillon nettement actif, et Précise (2,5 %, 30 minutes au moins, environ 1 h 35) pour chercher une trace. Le temps restant estimé s'affiche pendant la mesure.

        ## À l'écran

        **Superposé**, le fond enregistré est dessiné sous le spectre comme une forme grise pleine, ramenée à la même durée et légèrement lissée pour rester lisible. **Soustrait**, il disparaît du tracé : une ligne marque le zéro, l'axe indique « coups nets » et la pastille « Fond soustrait » s'affiche au-dessus du spectre.

        ## Bonnes pratiques

        Mesurez le fond au même endroit, dans la même position, peu avant ou après l'échantillon : le radon varie d'une heure à l'autre et d'une pièce à l'autre. Refaites-le si vous changez de lieu.
        """),
        HelpTopic(id: "peaks", group: .algorithms, title: "Recherche des pics", symbol: "chart.line.uptrend.xyaxis", text: """
        Pour chaque canal, l'app compare les coups d'une fenêtre large d'environ 1,2 largeur de pic au continuum estimé à partir de deux fenêtres voisines, de part et d'autre. La différence, divisée par son incertitude, donne une **significativité** en écarts-types (σ).

            net = Σ centre − largeur × (moyenne gauche + moyenne droite) / 2

        Les pics sont les maxima locaux de ce profil qui dépassent le seuil. Contrairement à une recherche de maxima sur la courbe brute, cette méthode ne se laisse pas tromper par un continuum qui descend.

        L'énergie du pic est le barycentre des coups au-dessus du continuum, recalculé jusqu'à stabilisation.

        ## Le seuil

        À **4 σ** (réglage normal), le hasard seul produit moins d'un faux pic par spectre. À **3 σ**, on gagne en sensibilité mais quelques faux pics apparaissent : acceptable parce qu'une source n'est annoncée que si plusieurs de ses raies sont trouvées. **5 σ** ne garde que l'indiscutable. Réglage : menu Analyse › Seuil de détection des pics.

        Sous 25 keV, le seuil électronique de l'appareil domine : la zone est ignorée.
        """),
        HelpTopic(id: "identification", group: .algorithms, title: "Identification des sources", symbol: "atom", text: """
        Les pics sont comparés à une bibliothèque d'une cinquantaine de sources (séries naturelles de l'uranium et du thorium, potassium 40, produits de fission, sources d'étalonnage, isotopes médicaux) avec leurs raies et leurs intensités.

        Une raie de la bibliothèque est « trouvée » si un pic tombe à moins d'une demi-largeur de pic de son énergie.

        ## Le score

        Chaque raie attendue pèse selon son intensité et l'efficacité approximative du cristal, qui décroît au-delà de 150 keV. Le score est la part de ce signal attendu effectivement retrouvée.

        ## Les garde-fous

        La source la plus convaincante est acceptée d'abord et « revendique » ses pics ; une autre source ne peut réutiliser un pic que si sa propre raie en est plus proche.

        Une source à plusieurs raies doit en montrer au moins deux dans des pics distincts : un seul pic ne permet pas de trancher entre raies voisines.

        Une raie isolée sous 150 keV reste au mieux « possible » : cette zone est encombrée de rayons X et de rétrodiffusion.

        **Très probable** : au moins 3 raies trouvées et 60 % du signal attendu. **Probable** : la raie principale et au moins la moitié du signal. **Possible** : compatible, mais insuffisant pour conclure. **Improbable** : presque rien du signal attendu, ou une raie isolée sous 150 keV à côté d'une source bien identifiée (l'américium 241 à 59,5 keV près d'une source de thorium, par exemple) : c'est le plus souvent un rayon X ou de la rétrodiffusion de cette source.

        Pour chaque source, le panneau liste ses raies avec leur force attendue et, pour celles qui sont trouvées, de combien de σ elles dépassent le fond. « 9 raies sur 24 · 71 % du signal attendu » donne la part du signal retrouvée, pas une probabilité. Les rayons X du bismuth qui accompagnent les séries de l'uranium et du thorium (vers 76 keV) sont listés à part : ils expliquent le pic qu'ils forment, sans compter dans l'identification.

        ## Détection rapide

        En parallèle, l'app teste chaque source de la bibliothèque par toutes ses raies à la fois, ajustées ensemble sur le spectre. Une source forte est ainsi reconnue en quelques dizaines de secondes, avant que ses pics ne dépassent le seuil un par un. Une source ainsi détectée explique aussi ses raies, son front Compton et sa rétrodiffusion : une autre source qui ne tient que par ces structures est classée « Improbable ».

        ## Échantillon ou bruit de fond ?

        Quand un bruit de fond est enregistré, chaque pic de la liste indique s'il vient de l'échantillon, s'il est aussi présent dans le fond, ou si le fond l'explique entièrement. La raie est ajustée séparément dans les deux spectres, puis les taux sont comparés à 3 σ.

        ## Corriger l'étalonnage

        L'étalonnage de l'appareil dérive, surtout à haute énergie. Quand l'écart se voit, le panneau le signale sous la liste des pics, avec le bouton Corriger (ou menu Analyse › Corriger l'étalonnage sur les raies identifiées) : l'app ajuste l'énergie des canaux sur au moins trois raies sûres et bien réparties, et refuse si l'ajustement n'est pas fiable. La correction ne concerne que l'affichage et l'analyse de l'app, pour la session en cours : rien n'est écrit dans l'appareil.

        ## Les contributions

        La part de chaque nucléide est celle de ses coups nets parmi les pics attribués. Ce n'est pas une activité : l'efficacité du détecteur n'est pas corrigée, et elle favorise les basses énergies.
        """),
        HelpTopic(id: "continuum", group: .algorithms, title: "Le continuum (SNIP)", symbol: "scissors", text: """
        SNIP (Statistics-sensitive Non-linear Iterative Peak-clipping, Ryan et al. 1988, amélioré par Morháč et al. 1997) estime le fond continu sous les pics, sans hypothèse sur sa forme. C'est la méthode de référence des logiciels de spectrométrie.

        ## Principe

        Les coups sont d'abord comprimés par l'opérateur LLS, pour que grands et petits pics soient traités de la même façon :

            v = ln( ln( √(y + 1) + 1 ) + 1 )

        Puis, pour une demi-fenêtre p, chaque canal est remplacé par la moyenne de ses deux voisins situés à p canaux, si cette moyenne est plus basse :

            v[i] ← min( v[i], ( v[i − p] + v[i + p] ) / 2 )

        Un pic, plus étroit que la fenêtre, est raboté ; le continuum, qui varie lentement, ne bouge pas. La fenêtre part de sa plus grande valeur et diminue jusqu'à 1, ce qui préserve les bords des structures larges. La transformation inverse redonne des coups.

        ## Dans l'app

        La fenêtre suit la résolution du détecteur : deux largeurs de pic de chaque côté, donc plus large à haute énergie. Menu Analyse › Continuum (SNIP) : le tracer sous le spectre, ou le retirer pour ne voir que les pics.
        """),
        HelpTopic(id: "detection", group: .algorithms, title: "Détection fine", symbol: "scope", text: """
        Chercher un nucléide précis est plus sensible que chercher des pics au hasard : on sait où regarder et quelle forme attendre.

        ## Ajustement de la forme du pic

        Autour de chaque raie (±1,5 largeur de pic), l'app ajuste par moindres carrés pondérés :

            y(c) = A · g(c) + b₀ + b₁ · c

        où g est la gaussienne du détecteur, de position et de largeur connues, et b₀ + b₁·c un fond linéaire. Chaque canal pèse l'inverse de sa variance. A est directement l'aire du pic en coups, et l'ajustement donne son incertitude σ. Quand la forme est connue, c'est l'estimateur linéaire le plus précis de l'aire : il tire parti de chaque canal, là où un simple comptage dans une fenêtre traite le centre et les bords de la même façon.

        Les pics déjà trouvés à côté de la raie sont ajustés en même temps, pour que leurs flancs ne soient pas pris pour du continuum.

        ## Combinaison des raies

        Les significativités z = A/σ de chaque raie sont combinées par la méthode de Stouffer pondérée, chaque raie pesant selon son signal attendu rapporté à son bruit :

            Z = Σ wᵢ·zᵢ / √( Σ wᵢ² )

        Les raies plus proches qu'une demi-largeur de pic sont fusionnées : le détecteur ne peut pas les séparer.

        ## Le verdict

        **Détecté** à partir de 3 σ (moins d'une chance sur 700 d'un effet du hasard). **Indice** entre 1,6 et 3 σ. En dessous, **non détecté**.

        ## Limites de Currie

        Référence des laboratoires depuis 1968. Pour la raie principale, avec σ₀ l'écart-type du net en l'absence de signal :

            L_C = 1,645 · σ₀        L_D = 2,71 + 3,29 · σ₀

        Au-dessus du **seuil de décision L_C**, on déclare une détection avec 5 % de fausses alarmes. La **limite de détection L_D** est le signal qui serait détecté 95 fois sur 100 : c'est la sensibilité de la mesure. La « durée pour franchir L_C » extrapole le taux net actuel.

        ## Ce que l'app ne fait pas

        Pas d'activité en becquerels : il faudrait l'efficacité absolue du détecteur et la géométrie de l'échantillon. Et un signal à 662 keV ne prouve pas à lui seul le césium 137 : le bismuth 214 (radon) a une raie à 665 keV. D'où l'importance du bruit de fond soustrait.
        """),
        HelpTopic(id: "decay", group: .algorithms, title: "Chaînes de désintégration", symbol: "arrow.triangle.branch", text: """
        Un noyau instable se transforme en émettant un rayonnement. **Alpha** : il perd 2 protons et 2 neutrons. **Bêta moins** : un neutron devient proton. **Capture électronique** ou **bêta plus** : un proton devient neutron. **Transition isomérique** : le noyau, resté excité, émet un photon gamma sans changer de nature.

        Les photons gamma que voit le spectromètre accompagnent ces transformations. Dans une chaîne, ils viennent rarement du parent : le thorium 232 lui-même n'émet presque rien de visible, ses raies sont celles de ses descendants (Ac-228, Pb-212, Bi-212, Tl-208).

        ## La demi-vie

        Temps au bout duquel la moitié des noyaux se sont désintégrés. L'activité (désintégrations par seconde, en becquerels) vaut A = λ·N, avec λ = ln 2 / demi-vie.

        ## Équations de Bateman

        En partant du parent pur, la quantité du n-ième membre d'une chaîne linéaire est :

            Nₙ(t) = N₁(0) · λ₁…λₙ₋₁ · Σᵢ e^(−λᵢt) / Πⱼ≠ᵢ (λⱼ − λᵢ)

        Quand la chaîne se divise (le bismuth 212 donne du polonium 212 dans 64 % des cas et du thallium 208 dans 36 %), l'app additionne tous les chemins, chacun pondéré par ses rapports d'embranchement.

        ## Équilibre séculaire

        Si le parent vit bien plus longtemps que ses descendants, chacun finit par se désintégrer aussi vite qu'il se forme : toutes les activités rejoignent celle du parent (multipliée par l'embranchement). Il faut quelques demi-vies du descendant le plus lent : une trentaine d'années pour la série du thorium, à cause du radium 228.

        Un échantillon peut ne pas être à l'équilibre : un manchon de lampe récent, dont le thorium a été purifié chimiquement, montre des raies encore en croissance.

        ## Déduire les alpha et les bêta depuis les gamma

        Le détecteur ne voit ni les alpha ni les bêta : ils sont arrêtés par le boîtier. Mais on peut les déduire. Une raie gamma signe la désintégration d'un nucléide précis ; or cette désintégration est le plus souvent un bêta suivi d'un gamma. Voir la raie à 583 keV, c'est savoir que du thallium 208 se désintègre par bêta moins.

        Et un nucléide ne peut exister que si ses ancêtres existent : tous les maillons en amont d'un nucléide vu sont forcément présents, même muets. Le diagramme les marque « présence déduite ». À l'équilibre, chacun a la même activité que ses voisins (aux embranchements près) : chaque gamma compté correspond donc à un nombre connu d'alpha et de bêta émis dans la chaîne. Pour la série du thorium, 6 alpha et 4 bêta par désintégration de thorium 232.

        Ce raisonnement donne des proportions, pas des becquerels : il faudrait l'efficacité absolue du détecteur.

        Les demi-vies et embranchements viennent des données évaluées (ENSDF, DDEP) ; les voies de moins de 0,1 % sont omises.
        """),
        HelpTopic(id: "reset", group: .device, title: "Remises à zéro", symbol: "arrow.counterclockwise", text: """
        Deux remises à zéro existent, dans le menu Appareil et dans la barre d'outils. Chacune demande confirmation.

        **Réinitialiser le spectre** efface le spectre accumulé dans l'appareil ; la mesure repart de zéro.

        **Réinitialiser la dose de l’appareil** remet à zéro le compteur interne du Radiacode. La dose de la session repart de zéro à chaque ouverture de l’app.

        ## Réglages de l'appareil

        Menu Appareil › Informations et réglages (⇧⌘I) : identité, état, étalonnage, journal des événements, et les réglages que l'on fait d'ordinaire sur l'appareil ou le téléphone : son, vibreur, luminosité et extinction de l'écran, unités, seuils d'alarme. Chaque changement est écrit aussitôt dans l'appareil et se défait de la même façon. L'app n'écrit ni l'étalonnage ni le firmware.

        ## Est-ce risqué pour l'appareil ?

        Non. Ce sont les deux mêmes commandes que celles de l'application officielle et de la bibliothèque libre cdump/radiacode : elles vident des compteurs de mesure, rien d'autre. Elles ne touchent ni à l'étalonnage en énergie, ni aux réglages, ni au firmware. L'app n'écrit jamais aucun autre paramètre dans l'appareil.

        En revanche les données effacées ne se récupèrent pas : exportez le spectre en CSV avant (menu Spectre) si vous y tenez.

        « Effacer le spectrogramme » ne concerne que l'affichage de l'app, pas l'appareil.
        """),
        HelpTopic(id: "limits", group: .device, title: "Limites et précautions", symbol: "exclamationmark.triangle", text: """
        Le RC-103 est un excellent instrument de terrain, pas un appareil de laboratoire étalonné.

        **Plage** : environ 25 à 2 760 keV. Les émetteurs alpha et bêta purs (polonium 210, strontium 90) sont invisibles.

        **Résolution** : environ 8,4 % à 662 keV. Des raies voisines se confondent.

        **Étalonnage** : celui de l'appareil, qui peut dériver de quelques keV, surtout à haute énergie et avec la température. Un pic mesuré à 2 595 keV pour une raie à 2 614,5 keV n'a rien d'anormal.

        **Identification** : une comparaison de raies, pas une expertise. Elle ne remplace pas une analyse en laboratoire, et aucune décision de santé ou de sécurité ne doit reposer dessus.

        Radiacode est une marque de son fabricant ; cette app est indépendante. Le protocole de communication vient de la bibliothèque libre cdump/radiacode (licence MIT).
        """),
    ]
}
