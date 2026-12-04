# Radiacode per macOS

Un'app nativa per macOS per lo spettrometro gamma Radiacode RC-103, collegato via USB. Semplice nella schermata principale, con gli strumenti avanzati a un clic nella barra degli strumenti e nella barra dei menu.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-000000?logo=apple&logoColor=white) ![Swift 5.10+](https://img.shields.io/badge/Swift-5.10%2B-F05138?logo=swift&logoColor=white) ![Version 1.0.0](https://img.shields.io/badge/version-1.0.0-2ea44f) ![Radiacode RC-103](https://img.shields.io/badge/device-Radiacode%20RC--103-f5a623) ![USB](https://img.shields.io/badge/connection-USB-8e8e93) ![App: English, Français](https://img.shields.io/badge/app-English%20%C2%B7%20Fran%C3%A7ais-0a84ff)

[English](../README.md) · [Français](README.fr.md) · [Deutsch](README.de.md) · [Español](README.es.md) · **Italiano** · [日本語](README.ja.md)

![Modalità Measure: rateo di dose, rateo di conteggio e spettro gamma di una sorgente di uranio, con il fondo sottratto](screenshots/measure.png)

> «Radiacode» è un marchio del suo produttore. Questa app è indipendente e non è pubblicata né approvata da esso.

L'interfaccia dell'app è in inglese e in francese; per questo menu e pulsanti sono citati qui con i loro nomi inglesi.

## Per iniziare

Richiede macOS 14 o successivo e Xcode o i Command Line Tools (Swift 5.10+).

```
Scripts/build-app.sh
open Radiacode.app
```

Poi collega il dispositivo. Se non viene trovato:

- Usa un cavo USB **dati**. Molti cavi USB-C servono solo alla ricarica, e il dispositivo allora non viene mai rilevato.
- Disattiva il Bluetooth sul telefono abbinato al dispositivo, o chiudi la sua app: due lettori si dividono le misure e ciascuno ne riceve solo una parte.
- Chiudi ogni altra applicazione che usa il dispositivo: solo una alla volta può aprirlo via USB.

## Le quattro modalità

La barra degli strumenti passa tra quattro modalità (da ⌘1 a ⌘4). L'aiuto integrato spiega ogni misura e ogni calcolo (⌘?).

### Measure (Misura)

- Rateo di dose (µSv/h, µR/h), rateo di conteggio (cps, cpm) e dose al rivelatore durante la sessione (µSv), in tempo reale.
- Spettro gamma in keV, accumulato o sugli ultimi secondi, in scala lineare, a radice quadrata o logaritmica.
- Sorgenti riconosciute indicate in chiaro, classificate da improbabile a molto probabile.

### Analysis (Analisi)

- Ricerca dei picchi, identificazione degli isotopi su una libreria di 47 sorgenti e quota di ciascun nuclide.
- Fondo sovrapposto o sottratto; ogni picco indica se proviene dal campione o dal fondo.
- Continuo SNIP, smoothing, zoom, righe di riferimento, spettrogramma (punti o mappa di calore), cronologia del rateo di dose, esportazione CSV.
- Calibrazione in energia corretta sulle righe identificate, solo per la sessione.

![Modalità Analysis: spettro, spettrogramma, cronologia e pannello di identificazione](screenshots/analysis.png)

### Detection (Rivelazione)

- Ricerca mirata di un nuclide, anche in tracce: ogni riga è interpolata con la forma di picco del rivelatore, le righe sono combinate e il verdetto è dato con la soglia di decisione e il limite di rivelazione di Currie.
- Riconoscimento rapido di una sorgente intensa in poche decine di secondi.

![Modalità Detection: righe interpolate e limiti di Currie per l'uranio-235](screenshots/detection.png)

### Nuclides (Nuclidi)

- Catene di decadimento con tempi di dimezzamento e righe gamma, membri visti nello spettro e membri dedotti da essi.
- Attività nel tempo dalle equazioni di Bateman e un calcolatore di attività.
- Nuclide scelto da una tavola periodica.

![Modalità Nuclides: la catena di decadimento del radon-222, con i membri visti nello spettro](screenshots/nuclides.png)

### Dispositivo e app

- Identità, batteria, temperatura, calibrazione e registro eventi del dispositivo.
- Suono, vibrazione, schermo, unità e soglie di allarme impostati dal Mac; azzeramento dello spettro e della dose, ciascuno con conferma.
- Inglese e francese, aspetto chiaro e scuro, quattro temi per lo spettro.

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
- L'app non calcola attività in becquerel: servirebbe l'efficienza assoluta del rivelatore.
- Sviluppata e provata su un RC-103. Le impostazioni del dispositivo sono scritte con i comandi della libreria di riferimento e non sono state tutte provate su ogni firmware. L'app non scrive mai la calibrazione né il firmware.

## Sviluppo

`swift run Radiacode` avvia l'app (in francese, la lingua delle stringhe del codice sorgente); `swift test` esegue i test.

- `Sources/RadiacodeKit`: trasporto USB, protocollo del dispositivo e analisi, senza interfaccia.
- `Sources/Radiacode`: l'app SwiftUI.
- `Tests/RadiacodeKitTests`: test della libreria.
- `Resources`: icona e traduzioni.

## Riconoscimenti

Il protocollo USB è stato portato dalla libreria Python [radiacode](https://github.com/cdump/radiacode) di Maxim Andreev, sotto licenza MIT (vedi [`LICENSES/radiacode-MIT.txt`](../LICENSES/radiacode-MIT.txt)).
