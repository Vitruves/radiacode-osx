# Radiactive für macOS

**Ein vollständiger Messplatz für Gammaspektrometrie mit dem Radiacode RC-103, nativ auf dem Mac.** Detektor über USB anschließen, Dosisleistung und Spektrum live ablesen, Isotope benennen, die Spur eines Nuklids mit echten Nachweisgrenzen suchen und seine Zerfallsreihe verfolgen. Einfach im Hauptfenster, die erweiterten Werkzeuge einen Klick entfernt.

<p align="center"><a href="https://github.com/Vitruves/radiactive-osx/releases/latest/download/Radiactive.dmg"><img src="https://img.shields.io/badge/Download-Radiactive%20f%C3%BCr%20macOS-0a84ff?style=for-the-badge&logo=apple&logoColor=white" alt="Radiactive für macOS herunterladen" height="56"></a></p>

<p align="center"><b><a href="https://github.com/Vitruves/radiactive-osx/releases/latest/download/Radiactive.dmg">Radiactive.dmg</a></b> · Version 2.1.1 · macOS 14 oder neuer · Apple Silicon und Intel · 6 MB · <a href="https://github.com/Vitruves/radiactive-osx/releases">alle Versionen</a></p>

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-000000?logo=apple&logoColor=white) ![Swift 5.10+](https://img.shields.io/badge/Swift-5.10%2B-F05138?logo=swift&logoColor=white) ![Version 2.1.1](https://img.shields.io/badge/version-2.1.1-2ea44f) ![Radiacode RC-103](https://img.shields.io/badge/device-Radiacode%20RC--103-f5a623) ![USB](https://img.shields.io/badge/connection-USB-8e8e93) ![App: English, Français](https://img.shields.io/badge/app-English%20%C2%B7%20Fran%C3%A7ais-0a84ff)

[English](../README.md) · [Français](README.fr.md) · **Deutsch** · [Español](README.es.md) · [Italiano](README.it.md) · [日本語](README.ja.md)

![Modus Measure: Dosisleistung, Zählrate und Gammaspektrum einer Uranquelle, Untergrund abgezogen](screenshots/measure.png)

> „Radiacode“ ist eine Marke des Herstellers. Diese App ist unabhängig und wird von ihm weder herausgegeben noch unterstützt.

Die Oberfläche der App gibt es auf Englisch und Französisch; Menüs und Schaltflächen sind hier deshalb mit ihren englischen Namen genannt.

## Installation

1. [Radiactive.dmg](https://github.com/Vitruves/radiactive-osx/releases/latest/download/Radiactive.dmg) **herunterladen**, öffnen und Radiactive in den Ordner Programme ziehen.
2. **Erster Start.** Die App ist signiert, aber nicht von Apple notarisiert; macOS blockiert sie deshalb einmal. App öffnen, Warnung schließen, dann in Systemeinstellungen › Datenschutz & Sicherheit auf **Dennoch öffnen** klicken. Im Terminal bewirkt `xattr -dr com.apple.quarantine /Applications/Radiactive.app` dasselbe.
3. Dann das Gerät anschließen. Wird es nicht gefunden:
   - Ein USB-**Datenkabel** verwenden. Viele USB-C-Kabel laden nur, und das Gerät wird dann nie erkannt.
   - Bluetooth am gekoppelten Telefon ausschalten oder dessen App schließen: zwei Leser teilen sich die Messwerte, und jeder erhält nur einen Teil davon.
   - Jede andere Anwendung schließen, die das Gerät verwendet: nur eine kann es gleichzeitig über USB öffnen.

## Was die App kann

Die Symbolleiste wechselt zwischen vier Modi (⌘1 bis ⌘4). Die integrierte Hilfe erklärt jede Messung und jede Berechnung (⌘?).

### Measure (Messen)

- Dosisleistung (µSv/h, µR/h), Zählrate (cps, cpm) und Dosis am Detektor während der Sitzung, mit Mittelwert und Maximum.
- Gammaspektrum in keV, akkumuliert oder über die letzten Sekunden, linear, als Wurzel oder logarithmisch skaliert.
- Erkannte Quellen im Klartext benannt, eingestuft von unwahrscheinlich bis sehr wahrscheinlich.
- Proben: bei null beginnen, ohne das Gerät zu löschen, Pause, feste Dauer, Speichern und Wiederöffnen, Bericht als reiner Text.
- α- und β-Emission aus der Zerfallsreihe der erkannten Quelle abgeleitet, mit geschätzter Aktivität.

### Analysis (Analyse)

- Peaksuche und Isotopenidentifikation gegen eine Bibliothek von 47 Quellen, mit erwarteter und gemessener Stärke Linie für Linie.
- Anteil jedes Nuklids, verworfene Kandidaten mit Begründung aufgelistet, Artefakte einer starken Linie als solche benannt.
- Untergrund überlagert oder abgezogen; jeder Peak gibt an, ob er von der Probe oder vom Untergrund stammt.
- Spektrogramm (Punkte oder Heatmap), Verlauf der Dosisleistung, Kontinuum, Glättung, Peakschärfung, Zoom, Referenzlinien.
- Zerlegung des Spektrums nach eigenen Referenzquellen.
- Export als CSV, N42.42 und IAEA-SPE.

![Modus Analysis: Spektrum, Spektrogramm, Verlauf und Identifikationsbereich](screenshots/analysis.png)

### Detection (Nachweis)

- Gezielte Suche nach einem Nuklid, auch als Spur: jede Linie mit der Peakform des Detektors angepasst, Linien zu einem Urteil kombiniert.
- Erkennungsgrenze und Nachweisgrenze nach Currie, bester Schätzwert, 95-%-Intervall und obere Grenze nach ISO 11929.
- Anteil des Rauschens, der vom Untergrund stammt, und verbleibende Zeit, bis das Signal die Schwelle überschreitet.
- Schnelle Erkennung einer starken Quelle in wenigen zehn Sekunden.

![Modus Detection: angepasste Linien und Currie-Grenzen für Uran-235](screenshots/detection.png)

### Nuclides (Nuklide)

- Zerfallsreihen mit Halbwertszeiten und Gammalinien, im Spektrum gesehene und daraus erschlossene Glieder.
- Aktivität über die Zeit nach den Bateman-Gleichungen und ein Aktivitätsrechner.
- Nuklidauswahl in einem Periodensystem.

![Modus Nuclides: die Zerfallsreihe von Radon-222 mit den im Spektrum gesehenen Gliedern](screenshots/nuclides.png)

### Gerät und App

- Identität, Akku, Temperatur, Kalibrierung und Ereignisprotokoll des Geräts.
- Ton, Vibration, Bildschirm, Einheiten und Alarmschwellen vom Mac aus einstellen; Zurücksetzen von Spektrum und Dosis, jeweils mit Bestätigung.
- Englisch und Französisch, helles und dunkles Erscheinungsbild, vier Spektrum-Themen.

## Unter der Haube: die Algorithmen

Die gesamte Analyse steckt in `RadiacodeKit`, einer Bibliothek ohne Oberfläche, abgedeckt durch 118 Tests.

| Aufgabe | Methode |
| --- | --- |
| **Peaksuche** | Signifikanzprofil über einem lokalen linearen Kontinuum, Schwelle bei 5, 4 oder 3 σ, iterativer Schwerpunkt. |
| **Isotopenidentifikation** | Gierige Zuordnung der Peaks zu Bibliothekslinien mit beanspruchten Peaks; eine Quelle mit mehreren Linien muss in zwei getrennten Peaks erscheinen; vier Vertrauensstufen. |
| **Quellen-Screening** | Alle Linien jeder Quelle als Schablone angepasst, gewichtete kleinste Quadrate mit Poisson-Varianzen; Linien, die der Detektor nicht trennt, werden als eine Gruppe angepasst. |
| **Spurennachweis** | Gauß-Anpassungen auf lokalem linearem Kontinuum, benachbarte Peaks gemeinsam angepasst, gewichtete Stouffer-Kombination der Linien. |
| **Nachweisgrenzen** | L<sub>C</sub> und L<sub>D</sub> nach Currie; charakteristische Grenzen nach ISO 11929 für eine Größe, die nicht negativ sein kann. |
| **Untergrund** | Die Zählung endet von selbst, sobald jedes signifikante Energieband die gewählte Genauigkeit erreicht; jede Linie in beiden Spektren angepasst und bei 3 σ verglichen. |
| **Kontinuum** | SNIP (statistiksensitives, nichtlineares iteratives Peak-Clipping). |
| **Peakschärfung** | Richardson-Lucy-Entfaltung mit der Gauß-Antwort des Detektors, nur für die Anzeige. |
| **Energiekalibrierung** | An den identifizierten Linien verfeinert und alle 20 s geprüft; auf die Anzeige angewendet, nie ins Gerät geschrieben. |
| **Auflösung** | Peakbreite an isolierten Linien per χ²-Scan gemessen, gegenüber den voreingestellten 8,4 % bei 662 keV. |
| **Formvergleich** | Likelihood-Quotient über 48 Energiebänder der Breite ∝ √E gegen gemessene Referenzspektren: RC-101-Messungen des SÚRO, 36 Spektren des Open Gamma Project und die eigenen. |
| **Zerlegung** | Nichtnegative kleinste Quadrate (Lawson-Hanson) über die eigenen Referenzspektren und den Untergrund. |
| **Artefakte und Hinweise** | Rückstreuung, Compton-Kante und Escape-Peaks einer starken Linie; begleitende Röntgenlinien; Uranhinweis aus der Verschiebung des Röntgenpeaks. |
| **Zerfall** | Bateman-Gleichungen entlang der Reihe; α und β pro Zerfall für eine Reihe im Gleichgewicht. |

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
- Aktivitäten in Becquerel sind nur Größenordnungen: Sie beruhen auf einer geschätzten Effizienzkurve, nicht auf Herstellerdaten, und wurden nicht an einer Quelle bekannter Aktivität überprüft.
- Entwickelt und getestet mit einem RC-103. Die Geräteeinstellungen werden mit den Befehlen der Referenzbibliothek geschrieben und wurden nicht alle mit jeder Firmware erprobt. Die App schreibt niemals die Kalibrierung oder die Firmware.

## Entwicklung

Zum Bauen wird Xcode benötigt (Swift 5.10+). `Scripts/build-app.sh` baut `Radiactive.app` für Apple Silicon und Intel, `Scripts/make-dmg.sh` verpackt sie in `Radiactive.dmg`, und `./bump_version.sh major|minor|patch|X.Y.Z` aktualisiert die Version in der App und in den READMEs. `swift run Radiactive` startet die App (auf Französisch, der Sprache der Zeichenketten im Quelltext); `swift test` führt die Tests aus.

- `Sources/RadiacodeKit`: USB-Transport, Geräteprotokoll und Analyse, ohne Oberfläche.
- `Sources/Radiactive`: die SwiftUI-App.
- `Tests/RadiacodeKitTests`: Tests der Bibliothek.
- `Resources`: Icon und Übersetzungen.

## Danksagung

Das USB-Protokoll wurde aus der Python-Bibliothek [radiacode](https://github.com/cdump/radiacode) von Maxim Andreev portiert, unter MIT-Lizenz (siehe [`LICENSES/radiacode-MIT.txt`](../LICENSES/radiacode-MIT.txt)).

Referenzspektren: RC-101-Messungen von Jan Helebrant, SÚRO (Staatliches Institut für Strahlenschutz, Prag), [CC BY-SA 4.0](https://github.com/juhele/opengeodata/tree/master/amateur_spectrometry/_SURO_data); [Gamma Spectrum Database](https://github.com/OpenGammaProject/Gamma-Spectrum-Database) des Open Gamma Project, GPLv3 (Lizenz und Originaldateien liegen der App bei).
