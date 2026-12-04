# Radiacode für macOS

Eine native macOS-App für das Gammaspektrometer Radiacode RC-103, angeschlossen über USB. Einfach im Hauptfenster, mit den erweiterten Werkzeugen einen Klick entfernt in der Symbolleiste und der Menüleiste.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-000000?logo=apple&logoColor=white) ![Swift 5.10+](https://img.shields.io/badge/Swift-5.10%2B-F05138?logo=swift&logoColor=white) ![Version 1.0.0](https://img.shields.io/badge/version-1.0.0-2ea44f) ![Radiacode RC-103](https://img.shields.io/badge/device-Radiacode%20RC--103-f5a623) ![USB](https://img.shields.io/badge/connection-USB-8e8e93) ![App: English, Français](https://img.shields.io/badge/app-English%20%C2%B7%20Fran%C3%A7ais-0a84ff)

[English](../README.md) · [Français](README.fr.md) · **Deutsch** · [Español](README.es.md) · [Italiano](README.it.md) · [日本語](README.ja.md)

![Modus Measure: Dosisleistung, Zählrate und Gammaspektrum einer Uranquelle, Untergrund abgezogen](screenshots/measure.png)

> „Radiacode“ ist eine Marke des Herstellers. Diese App ist unabhängig und wird von ihm weder herausgegeben noch unterstützt.

Die Oberfläche der App gibt es auf Englisch und Französisch; Menüs und Schaltflächen sind hier deshalb mit ihren englischen Namen genannt.

## Erste Schritte

Benötigt macOS 14 oder neuer und Xcode oder die Command Line Tools (Swift 5.10+).

```
Scripts/build-app.sh
open Radiacode.app
```

Dann das Gerät anschließen. Wird es nicht gefunden:

- Ein USB-**Datenkabel** verwenden. Viele USB-C-Kabel laden nur, und das Gerät wird dann nie erkannt.
- Bluetooth am gekoppelten Telefon ausschalten oder dessen App schließen: zwei Leser teilen sich die Messwerte, und jeder erhält nur einen Teil davon.
- Jede andere Anwendung schließen, die das Gerät verwendet: nur eine kann es gleichzeitig über USB öffnen.

## Die vier Modi

Die Symbolleiste wechselt zwischen vier Modi (⌘1 bis ⌘4). Die eingebaute Hilfe erklärt jede Messung und jede Berechnung (⌘?).

### Measure (Messen)

- Dosisleistung (µSv/h, µR/h), Zählrate (cps, cpm) und Dosis am Detektor während der Sitzung (µSv), alles live.
- Gammaspektrum in keV, akkumuliert oder über die letzten Sekunden, mit linearer, Wurzel- oder logarithmischer Skala.
- Erkannte Quellen im Klartext benannt, eingestuft von unwahrscheinlich bis sehr wahrscheinlich.

### Analysis (Analyse)

- Peaksuche, Isotopenidentifikation anhand einer Bibliothek von 47 Quellen und der Anteil jedes Nuklids.
- Untergrund überlagert oder abgezogen; jeder Peak gibt an, ob er von der Probe oder vom Untergrund stammt.
- SNIP-Kontinuum, Glättung, Zoom, Referenzlinien, Spektrogramm (Punkte oder Heatmap), Verlauf der Dosisleistung, CSV-Export.
- Energiekalibrierung anhand der identifizierten Linien korrigiert, nur für die Sitzung.

![Modus Analysis: Spektrum, Spektrogramm, Verlauf und Identifikationsbereich](screenshots/analysis.png)

### Detection (Nachweis)

- Gezielte Suche nach einem Nuklid, auch als Spur: jede Linie wird mit der Peakform des Detektors angepasst, die Linien werden kombiniert, das Ergebnis wird mit Erkennungsgrenze und Nachweisgrenze nach Currie angegeben.
- Schnelle Erkennung einer starken Quelle in wenigen Dutzend Sekunden.

![Modus Detection: angepasste Linien und Currie-Grenzen für Uran-235](screenshots/detection.png)

### Nuclides (Nuklide)

- Zerfallsreihen mit Halbwertszeiten und Gammalinien, im Spektrum gesehene und daraus abgeleitete Glieder.
- Aktivität über die Zeit nach den Bateman-Gleichungen und ein Aktivitätsrechner.
- Auswahl des Nuklids in einem Periodensystem.

![Modus Nuclides: die Zerfallsreihe von Radon-222 mit den im Spektrum gesehenen Gliedern](screenshots/nuclides.png)

### Gerät und App

- Identität, Akku, Temperatur, Kalibrierung und Ereignisprotokoll des Geräts.
- Ton, Vibration, Bildschirm, Einheiten und Alarmschwellen vom Mac aus eingestellt; Zurücksetzen von Spektrum und Dosis, jeweils mit Bestätigung.
- Englisch und Französisch, helles und dunkles Erscheinungsbild, vier Spektrum-Themes.

## Eine Probe messen: den Untergrund entfernen

Auch ganz ohne Probe zählt der Detektor bereits: Radon-Folgeprodukte in der Luft, Kalium-40 und Thorium in Wänden und Boden, kosmische Strahlung und eine schwache Eigenaktivität des Geräts. Um zu sehen, was ein Objekt hinzufügt, zuerst diesen Untergrund aufzeichnen.

1. **Untergrund.** Alle Proben entfernen, dann Menü Background › Measure the background. Die App setzt das Spektrum zurück, zählt und speichert die Referenz von selbst.
2. **Probe.** An die Rückseite des Geräts legen, an die Kristallmarkierung, und „Measure a sample“ starten: das Spektrum beginnt bei null, der Untergrund wird abgezogen.
3. **Ergebnis.** Die verbleibenden Peaks stammen von der Probe.

Der Untergrund lässt sich über eine feste Dauer (10 min bis 12 h) zählen oder **bis zur Stabilität** („Until stable“), die Voreinstellung: die App stoppt von selbst, sobald die Zählrate jedes bedeutenden Energiebands mit der gewählten Genauigkeit bekannt ist, und zeigt die geschätzte Restzeit an. Die Anforderung wird in Settings › Measure eingestellt:

| Anforderung | Genauigkeit je Band | Mindestdauer | Typisch in Innenräumen | Für |
| --- | --- | --- | --- | --- |
| Fast (schnell) | 10 % | 5 min | etwa 6 min | Eine deutlich aktive Probe |
| Standard (Voreinstellung) | 5 % | 10 min | etwa 25 min | Den Alltag |
| Precise (genau) | 2,5 % | 30 min | etwa 1 h 35 | Schwache Linien und Spuren |

Ein bereits im Gerät akkumuliertes Spektrum kann ebenfalls als Untergrund gespeichert werden (Background › Use the current spectrum as background).

Sobald ein Untergrund gespeichert ist:

- Er wird grau unter dem Spektrum **überlagert** oder **abgezogen**, sodass Nettozählungen erscheinen; Identifikation und Nachweis arbeiten dann mit dem Nettospektrum.
- Jeder Peak gibt an, ob er von der Probe, von Probe und Untergrund oder allein vom Untergrund stammt. Die Linie wird in beiden Spektren getrennt angepasst, und die Raten werden bei 3 σ verglichen.
- Der Modus Detection zeigt, welchen Anteil des Rauschens der Untergrund beiträgt: über der Hälfte hilft ein längerer Untergrund mehr als eine längere Messung.
- Er bleibt zwischen den Starts erhalten, bis er ersetzt oder gelöscht wird.

Den Untergrund am selben Ort und in derselben Lage wie die Probe messen, kurz davor oder danach: Radon schwankt von Stunde zu Stunde und von Raum zu Raum. Für eine Spur den Untergrund mindestens so lange zählen wie die Probe.

**Beispiel: Uran.** Die stärksten Linien von Uranerz sind die von Blei-214 und Bismut-214 (295, 352, 609, 1120, 1764 keV), also auch die Linien des Radons in der Raumluft: nur ein gespeicherter Untergrund zeigt, welcher Teil zur Probe gehört. Gereinigtem Uran (Uranglas, Glasuren, abgereichertes Uran) fehlen diese Folgeprodukte; es zeigt stattdessen Thorium-234 (63 und 93 keV), Uran-235 (186 keV) und eine schwache Linie von Protactinium-234m bei 1001 keV.

## Grenzen

- Die Identifikation vergleicht Linien; sie ist kein Gutachten. Keine Entscheidung über Gesundheit oder Sicherheit darf sich darauf stützen.
- Die App berechnet keine Aktivitäten in Becquerel: dazu wäre die absolute Effizienz des Detektors nötig.
- Entwickelt und getestet mit einem RC-103. Die Geräteeinstellungen werden mit den Befehlen der Referenzbibliothek geschrieben und wurden nicht alle mit jeder Firmware erprobt. Die App schreibt niemals die Kalibrierung oder die Firmware.

## Entwicklung

`swift run Radiacode` startet die App (auf Französisch, der Sprache der Zeichenketten im Quelltext); `swift test` führt die Tests aus.

- `Sources/RadiacodeKit`: USB-Transport, Geräteprotokoll und Analyse, ohne Oberfläche.
- `Sources/Radiacode`: die SwiftUI-App.
- `Tests/RadiacodeKitTests`: Tests der Bibliothek.
- `Resources`: Icon und Übersetzungen.

## Danksagung

Das USB-Protokoll wurde aus der Python-Bibliothek [radiacode](https://github.com/cdump/radiacode) von Maxim Andreev portiert, unter MIT-Lizenz (siehe [`LICENSES/radiacode-MIT.txt`](../LICENSES/radiacode-MIT.txt)).
