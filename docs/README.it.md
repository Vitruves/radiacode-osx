# Radiactive per macOS

**Un banco completo di spettrometria gamma per il Radiacode RC-103, nativo su Mac.** Collega il rivelatore via USB e leggi in diretta rateo di dose e spettro, dai un nome agli isotopi, cerca la traccia di un nuclide con veri limiti di rivelazione e segui la sua catena di decadimento. Semplice nella schermata principale, con gli strumenti avanzati a un clic.

<p align="center"><a href="https://github.com/Vitruves/radiactive-osx/releases/latest/download/Radiactive.dmg"><img src="https://img.shields.io/badge/Scarica-Radiactive%20per%20macOS-0a84ff?style=for-the-badge&logo=apple&logoColor=white" alt="Scarica Radiactive per macOS" height="56"></a></p>

<p align="center"><b><a href="https://github.com/Vitruves/radiactive-osx/releases/latest/download/Radiactive.dmg">Radiactive.dmg</a></b> · versione 2.1.1 · macOS 14 o successivo · Apple Silicon e Intel · 6 MB · <a href="https://github.com/Vitruves/radiactive-osx/releases">tutte le versioni</a></p>

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-000000?logo=apple&logoColor=white) ![Swift 5.10+](https://img.shields.io/badge/Swift-5.10%2B-F05138?logo=swift&logoColor=white) ![Version 2.1.1](https://img.shields.io/badge/version-2.1.1-2ea44f) ![Radiacode RC-103](https://img.shields.io/badge/device-Radiacode%20RC--103-f5a623) ![USB](https://img.shields.io/badge/connection-USB-8e8e93) ![App: English, Français](https://img.shields.io/badge/app-English%20%C2%B7%20Fran%C3%A7ais-0a84ff)

[English](../README.md) · [Français](README.fr.md) · [Deutsch](README.de.md) · [Español](README.es.md) · **Italiano** · [日本語](README.ja.md)

![Modalità Measure: rateo di dose, rateo di conteggio e spettro gamma di una sorgente di uranio, con il fondo sottratto](screenshots/measure.png)

> «Radiacode» è un marchio del suo produttore. Questa app è indipendente e non è pubblicata né approvata da esso.

L'interfaccia dell'app è in inglese e in francese; per questo menu e pulsanti sono citati qui con i loro nomi inglesi.

## Installazione

1. **Scarica** [Radiactive.dmg](https://github.com/Vitruves/radiactive-osx/releases/latest/download/Radiactive.dmg), aprilo e trascina Radiactive in Applicazioni.
2. **Primo avvio.** L'app è firmata ma non autenticata da Apple, quindi macOS la blocca una volta. Aprila, chiudi l'avviso, poi vai in Impostazioni di Sistema › Privacy e sicurezza e fai clic su **Apri comunque**. Nel Terminale, `xattr -dr com.apple.quarantine /Applications/Radiactive.app` fa lo stesso.
3. Poi collega il dispositivo. Se non viene trovato:
   - Usa un cavo USB **dati**. Molti cavi USB-C servono solo alla ricarica, e il dispositivo allora non viene mai rilevato.
   - Disattiva il Bluetooth sul telefono abbinato al dispositivo, o chiudi la sua app: due lettori si dividono le misure e ciascuno ne riceve solo una parte.
   - Chiudi ogni altra applicazione che usa il dispositivo: solo una alla volta può aprirlo via USB.

## Che cosa fa

La barra degli strumenti passa fra quattro modalità (da ⌘1 a ⌘4). L'aiuto integrato spiega ogni misura e ogni calcolo (⌘?).

### Measure (Misura)

- Rateo di dose (µSv/h, µR/h), rateo di conteggio (cps, cpm) e dose al rivelatore durante la sessione, con media e massimo.
- Spettro gamma in keV, accumulato o sugli ultimi secondi, in scala lineare, a radice quadrata o logaritmica.
- Sorgenti riconosciute nominate in parole semplici, classificate da improbabile a molto probabile.
- Campioni: ripartire da zero senza cancellare il dispositivo, pausa, durata fissa, salvataggio e riapertura, rapporto in testo semplice.
- Emissione α e β dedotta dalla catena di decadimento della sorgente riconosciuta, con un'attività stimata.

### Analysis (Analisi)

- Ricerca dei picchi e identificazione degli isotopi su una libreria di 47 sorgenti, con intensità attesa e misurata riga per riga.
- Quota di ogni nuclide, candidati scartati elencati con il motivo, artefatti di una riga forte nominati come tali.
- Fondo sovrapposto o sottratto; ogni picco indica se viene dal campione o dal fondo.
- Spettrogramma (punti o mappa di calore), storico del rateo di dose, continuo, lisciatura, affinamento dei picchi, zoom, righe di riferimento.
- Scomposizione dello spettro sulle tue sorgenti di riferimento.
- Esportazione in CSV, N42.42 e SPE dell'AIEA.

![Modalità Analysis: spettro, spettrogramma, cronologia e pannello di identificazione](screenshots/analysis.png)

### Detection (Rivelazione)

- Ricerca mirata di un nuclide, anche in traccia: ogni riga adattata con la forma di picco del rivelatore, righe combinate in un unico verdetto.
- Soglia di decisione e limite di rivelazione di Currie, migliore stima, intervallo al 95 % e limite superiore ISO 11929.
- Quota del rumore dovuta al fondo, e tempo che manca perché il segnale superi la soglia.
- Riconoscimento rapido di una sorgente forte in poche decine di secondi.

![Modalità Detection: righe interpolate e limiti di Currie per l'uranio-235](screenshots/detection.png)

### Nuclides (Nuclidi)

- Catene di decadimento con tempi di dimezzamento e righe gamma, membri visti nello spettro e membri dedotti.
- Attività nel tempo dalle equazioni di Bateman, e un calcolatore di attività.
- Nuclide scelto da una tavola periodica.

![Modalità Nuclides: la catena di decadimento del radon-222, con i membri visti nello spettro](screenshots/nuclides.png)

### Dispositivo e app

- Identità, batteria, temperatura, calibrazione e registro degli eventi del dispositivo.
- Suono, vibrazione, schermo, unità e soglie di allarme impostati dal Mac; azzeramento dello spettro e della dose, ciascuno con conferma.
- Inglese e francese, aspetto chiaro e scuro, quattro temi dello spettro.

## Sotto il cofano: gli algoritmi

Tutta l'analisi è in `RadiacodeKit`, una libreria senza interfaccia, coperta da 118 test.

| Compito | Metodo |
| --- | --- |
| **Ricerca dei picchi** | Profilo di significatività su un continuo locale lineare, soglia a 5, 4 o 3 σ, centroide iterativo. |
| **Identificazione degli isotopi** | Abbinamento greedy dei picchi alle righe della libreria, con picchi rivendicati; una sorgente a più righe deve comparire in due picchi distinti; quattro livelli di confidenza. |
| **Screening delle sorgenti** | Tutte le righe di ogni sorgente adattate come sagoma ai minimi quadrati pesati con varianze di Poisson; le righe che il rivelatore non separa sono adattate come un solo gruppo. |
| **Rivelazione di tracce** | Adattamenti gaussiani su un continuo locale lineare, picchi vicini adattati insieme, combinazione di Stouffer pesata delle righe. |
| **Limiti di rivelazione** | L<sub>C</sub> e L<sub>D</sub> di Currie; limiti caratteristici ISO 11929 per una grandezza che non può essere negativa. |
| **Fondo** | Il conteggio si ferma da solo quando ogni banda di energia significativa raggiunge la precisione scelta; ogni riga adattata nei due spettri e confrontata a 3 σ. |
| **Continuo** | SNIP (taglio iterativo non lineare dei picchi, sensibile alla statistica). |
| **Affinamento dei picchi** | Deconvoluzione di Richardson-Lucy con la risposta gaussiana del rivelatore, solo per la visualizzazione. |
| **Calibrazione in energia** | Affinata sulle righe identificate e controllata ogni 20 s; applicata alla visualizzazione, mai scritta nel dispositivo. |
| **Risoluzione** | Larghezza di picco misurata sulle righe isolate con una scansione del χ², rispetto all'8,4 % a 662 keV predefinito. |
| **Riconoscimento della forma** | Rapporto di verosimiglianza su 48 bande di energia di larghezza ∝ √E rispetto a spettri di riferimento misurati: misure RC-101 del SÚRO, 36 spettri dell'Open Gamma Project e i tuoi. |
| **Scomposizione** | Minimi quadrati non negativi (Lawson-Hanson) sui tuoi spettri di riferimento e sul fondo. |
| **Artefatti e indizi** | Retrodiffusione, spalla Compton e picchi di fuga di una riga forte; raggi X di accompagnamento; indizio di uranio dallo spostamento del picco X. |
| **Decadimento** | Equazioni di Bateman lungo la catena; α e β per decadimento per una catena in equilibrio. |

## Misurare un campione: togliere il fondo

Anche senza alcun campione il rivelatore conta già: discendenti del radon nell'aria, potassio-40 e torio nei muri e nel terreno, raggi cosmici e una debole radioattività del dispositivo stesso. Per vedere che cosa aggiunge un oggetto, registra prima questo fondo.

1. **Fondo.** Allontana ogni campione, poi menu Background › Measure the background. L'app azzera lo spettro, conta e salva il riferimento da sola.
2. **Campione.** Appoggialo al retro del dispositivo, in corrispondenza del segno del cristallo, e avvia «Measure a sample»: lo spettro riparte da zero con il fondo sottratto.
3. **Risultato.** I picchi che restano provengono dal campione.

Il fondo si può contare per una durata fissa (da 10 min a 12 h) oppure **fino alla stabilità** («Until stable»), la scelta predefinita: l'app si ferma da sola quando il rateo di conteggio di ogni banda di energia significativa è noto con la precisione scelta, e mostra il tempo rimanente stimato. Il requisito si imposta in Settings › Measure:

| Requisito | Precisione per banda | Durata minima | Tipico al chiuso | Per |
| --- | --- | --- | --- | --- |
| Fast (rapido) | 10 % | 5 min | circa 6 min | Un campione nettamente attivo |
| Standard (predefinito) | 5 % | 10 min | circa 25 min | L'uso quotidiano |
| Precise (preciso) | 2,5 % | 30 min | circa 1 h 35 | Righe deboli e tracce |

Anche uno spettro già accumulato nel dispositivo può essere salvato come fondo (Background › Use the current spectrum as background).

Una volta salvato il fondo:

- Viene **sovrapposto** in grigio sotto lo spettro, oppure **sottratto** per mostrare i conteggi netti; identificazione e rivelazione lavorano allora sullo spettro netto.
- Ogni picco indica se proviene dal campione, dal campione e dal fondo, o dal solo fondo. La riga è interpolata separatamente nei due spettri e i ratei sono confrontati a 3 σ.
- La modalità Detection mostra quanta parte del rumore è dovuta al fondo: oltre la metà, allungare il fondo aiuta più che allungare la misura.
- Viene conservato tra un avvio e l'altro, finché non è sostituito o eliminato.

Misura il fondo nello stesso luogo e nella stessa posizione del campione, poco prima o poco dopo: il radon varia da un'ora all'altra e da una stanza all'altra. Per una traccia, conta il fondo almeno quanto il campione.

**Esempio: l'uranio.** Le righe più intense di un minerale di uranio sono quelle del piombo-214 e del bismuto-214 (295, 352, 609, 1120, 1764 keV), che sono anche quelle del radon nell'aria della stanza: solo un fondo salvato dice quale parte appartiene al campione. L'uranio purificato (vetro all'uranio, smalti, uranio impoverito) non ha questi discendenti e mostra invece il torio-234 (63 e 93 keV), l'uranio-235 (186 keV) e una debole riga del protoattinio-234m a 1001 keV.

## Limiti

- L'identificazione confronta righe; non è una perizia. Nessuna decisione di salute o di sicurezza deve basarsi su di essa.
- Le attività in becquerel sono solo ordini di grandezza: si basano su una curva di efficienza stimata, non su dati del produttore, e non sono state confrontate con una sorgente di attività nota.
- Sviluppata e provata su un RC-103. Le impostazioni del dispositivo sono scritte con i comandi della libreria di riferimento e non sono state tutte provate su ogni firmware. L'app non scrive mai la calibrazione né il firmware.

## Sviluppo

Per compilare serve Xcode (Swift 5.10+). `Scripts/build-app.sh` costruisce `Radiactive.app` per Apple Silicon e Intel, `Scripts/make-dmg.sh` la impacchetta in `Radiactive.dmg`, e `./bump_version.sh major|minor|patch|X.Y.Z` aggiorna la versione nell'app e nei README. `swift run Radiactive` avvia l'app (in francese, la lingua delle stringhe del codice sorgente); `swift test` esegue i test.

- `Sources/RadiacodeKit`: trasporto USB, protocollo del dispositivo e analisi, senza interfaccia.
- `Sources/Radiactive`: l'app SwiftUI.
- `Tests/RadiacodeKitTests`: test della libreria.
- `Resources`: icona e traduzioni.

## Riconoscimenti

Il protocollo USB è stato portato dalla libreria Python [radiacode](https://github.com/cdump/radiacode) di Maxim Andreev, sotto licenza MIT (vedi [`LICENSES/radiacode-MIT.txt`](../LICENSES/radiacode-MIT.txt)).

Spettri di riferimento: misure RC-101 di Jan Helebrant, SÚRO (Istituto nazionale di radioprotezione, Praga), [CC BY-SA 4.0](https://github.com/juhele/opengeodata/tree/master/amateur_spectrometry/_SURO_data); [Gamma Spectrum Database](https://github.com/OpenGammaProject/Gamma-Spectrum-Database) dell'Open Gamma Project, GPLv3 (licenza e file originali sono dentro l'app).
