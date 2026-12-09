# Radiactive for macOS

**A full gamma spectrometry bench for the Radiacode RC-103, native on the Mac.** Plug the detector in over USB and read dose rate and spectrum live, name the isotopes, hunt a trace of one nuclide with proper detection limits, and follow its decay chain. Simple on the main screen, with the advanced tools one click away.

<p align="center"><a href="https://github.com/Vitruves/radiactive-osx/releases/latest/download/Radiactive.dmg"><img src="https://img.shields.io/badge/Download-Radiactive%20for%20macOS-0a84ff?style=for-the-badge&logo=apple&logoColor=white" alt="Download Radiactive for macOS" height="56"></a></p>

<p align="center"><b><a href="https://github.com/Vitruves/radiactive-osx/releases/latest/download/Radiactive.dmg">Radiactive.dmg</a></b> · version 2.1.1 · macOS 14 or later · Apple Silicon and Intel · 6 MB · <a href="https://github.com/Vitruves/radiactive-osx/releases">all releases</a></p>

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-000000?logo=apple&logoColor=white) ![Swift 5.10+](https://img.shields.io/badge/Swift-5.10%2B-F05138?logo=swift&logoColor=white) ![Version 2.1.1](https://img.shields.io/badge/version-2.1.1-2ea44f) ![Radiacode RC-103](https://img.shields.io/badge/device-Radiacode%20RC--103-f5a623) ![USB](https://img.shields.io/badge/connection-USB-8e8e93) ![App: English, Français](https://img.shields.io/badge/app-English%20%C2%B7%20Fran%C3%A7ais-0a84ff)

**English** · [Français](docs/README.fr.md) · [Deutsch](docs/README.de.md) · [Español](docs/README.es.md) · [Italiano](docs/README.it.md) · [日本語](docs/README.ja.md)

![Measure mode: dose rate, count rate and the gamma spectrum of a uranium source, background subtracted](docs/screenshots/measure.png)

> "Radiacode" is a trademark of its manufacturer. This app is independent and is neither published nor endorsed by them.

## Install

1. **Download** [Radiactive.dmg](https://github.com/Vitruves/radiactive-osx/releases/latest/download/Radiactive.dmg), open it and drag Radiactive to Applications.
2. **First launch.** The app is signed but not notarised by Apple, so macOS blocks it once. Open it, dismiss the warning, then go to System Settings › Privacy & Security and click **Open Anyway**. In Terminal, `xattr -dr com.apple.quarantine /Applications/Radiactive.app` does the same.
3. Then plug in the device. If it is not found:
   - Use a USB **data** cable. Many USB-C cables only charge, and the device is then never detected.
   - Turn off Bluetooth on the phone paired with the device, or close its app: two readers share the measurements and each gets only part of them.
   - Close any other application using the device: only one can open it over USB at a time.

## What it does

The toolbar switches between four modes (⌘1 to ⌘4). The built-in help explains every measurement and every calculation (⌘?).

### Measure

- Live dose rate (µSv/h, µR/h), count rate (cps, cpm) and session dose at the detector, with mean and maximum.
- Gamma spectrum in keV, accumulated or over the last seconds, on linear, square-root or logarithmic scale.
- Recognised sources named in plain words, graded from improbable to highly probable.
- Samples: start from zero without erasing the device, pause, fixed duration, save and reopen, plain-text report.
- α and β emission deduced from the decay chain of the recognised source, with an estimated activity.

### Analysis

- Peak search and isotope identification against a library of 47 sources, with expected and measured strength line by line.
- Share of each nuclide, candidates set aside listed with the reason, artefacts of a strong line named as such.
- Background overlaid or subtracted; each peak says whether it comes from the sample or from the background.
- Spectrogram (dots or heat map), dose-rate history, continuum, smoothing, peak sharpening, zoom, reference lines.
- Decomposition of the spectrum on your own reference sources.
- Export to CSV, N42.42 and IAEA SPE.

![Analysis mode: spectrum, spectrogram, history and the identification panel](docs/screenshots/analysis.png)

### Detection

- Targeted search for one nuclide, even as a trace: every line fitted with the detector's peak shape, lines combined into one verdict.
- Currie decision threshold and detection limit, ISO 11929 best estimate, 95 % interval and upper limit.
- Share of the noise brought by the background, and the time left before the signal crosses the threshold.
- Fast recognition of a strong source in a few tens of seconds.

![Detection mode: fitted lines and Currie limits for uranium-235](docs/screenshots/detection.png)

### Nuclides

- Decay chains with half-lives and gamma lines, members seen in the spectrum and members inferred from them.
- Activity over time from the Bateman equations, and an activity calculator.
- Nuclide chosen from a periodic table.

![Nuclides mode: the decay chain of radon-222, with the members seen in the spectrum](docs/screenshots/nuclides.png)

### Device and app

- Identity, battery, temperature, calibration and event log of the device.
- Sound, vibration, screen, units and alarm thresholds set from the Mac; spectrum and dose resets, each behind a confirmation.
- English and French, light and dark appearance, four spectrum themes.

## Under the hood: the algorithms

All of the analysis lives in `RadiacodeKit`, a library with no interface, covered by 118 tests.

| Task | Method |
| --- | --- |
| **Peak search** | Significance profile over a local linear continuum, threshold at 5, 4 or 3 σ, iterative centroid. |
| **Isotope identification** | Greedy matching of peaks to library lines with claimed peaks; a multi-line source must show in two distinct peaks; four confidence levels. |
| **Source screening** | Every line of every source fitted as a template by weighted least squares with Poisson variances; lines the detector cannot separate are fitted as one group. |
| **Trace detection** | Gaussian fits on a local linear continuum, neighbouring peaks fitted together, weighted Stouffer combination of the lines. |
| **Detection limits** | Currie L<sub>C</sub> and L<sub>D</sub>; ISO 11929 characteristic limits for a quantity that cannot be negative. |
| **Background** | Counting stops by itself once every significant energy band reaches the chosen precision; each line fitted in both spectra and compared at 3 σ. |
| **Continuum** | SNIP (statistics-sensitive non-linear iterative peak clipping). |
| **Peak sharpening** | Richardson-Lucy deconvolution with the detector's Gaussian response, for display only. |
| **Energy calibration** | Refined on the identified lines and checked every 20 s; applied to the display, never written to the device. |
| **Resolution** | Peak width measured on isolated lines by a χ² scan, against the default 8.4 % at 662 keV. |
| **Shape matching** | Likelihood ratio on 48 energy bands of width ∝ √E against measured reference spectra: SÚRO RC-101 measurements, 36 spectra of the Open Gamma Project, and your own. |
| **Decomposition** | Non-negative least squares (Lawson-Hanson) on your reference spectra plus the background. |
| **Artefacts and hints** | Backscatter, Compton edge and escape peaks of a strong line; accompanying X-rays; uranium hint from the shift of the X-ray peak. |
| **Decay** | Bateman equations along the chain; α and β per decay for a chain in equilibrium. |

## Measuring a sample: removing the background

With no sample at all, the detector already counts: radon progeny in the air, potassium-40 and thorium in walls and ground, cosmic rays, and a faint radioactivity of the device itself. To see what an object adds, record that background first.

1. **Background.** Move every sample away, then menu Background › Measure the background. The app resets the spectrum, counts, and saves the reference by itself.
2. **Sample.** Place it against the back of the device, at the crystal mark, and start "Measure a sample": the spectrum restarts from zero with the background subtracted.
3. **Result.** The peaks that remain come from the sample.

The background can be counted for a fixed duration (10 min to 12 h) or **until stable**, the default: the app stops by itself once the count rate of every significant energy band is known within the chosen precision, and shows the estimated time left. The requirement is set in Settings › Measure:

| Requirement | Precision per band | Shortest duration | Typical indoors | For |
| --- | --- | --- | --- | --- |
| Fast | 10 % | 5 min | about 6 min | A clearly active sample |
| Standard (default) | 5 % | 10 min | about 25 min | Everyday use |
| Precise | 2.5 % | 30 min | about 1 h 35 | Weak lines and traces |

A spectrum already accumulated in the device can also be saved as the background (Background › Use the current spectrum as background).

Once a background is saved:

- It is **overlaid** in grey under the spectrum, or **subtracted** to show net counts; identification and detection then work on the net spectrum.
- Each peak says whether it comes from the sample, from the sample and the background, or from the background alone. The line is fitted separately in both spectra and the rates are compared at 3 σ.
- Detection mode shows how much of the noise the background brings: above one half, a longer background helps more than a longer measurement.
- It is kept between launches, until it is replaced or deleted.

Measure the background in the same place and position as the sample, shortly before or after it: radon varies from hour to hour and from room to room. For a trace, count the background at least as long as the sample.

**Example: uranium.** The strongest lines of uranium ore are those of lead-214 and bismuth-214 (295, 352, 609, 1120, 1764 keV), which are also the lines of the radon in the air of the room: only a saved background tells which part belongs to the sample. Purified uranium (uranium glass, glazes, depleted uranium) lacks those descendants and shows instead thorium-234 (63 and 93 keV), uranium-235 (186 keV) and a faint protactinium-234m line at 1001 keV.

## Limits

- Identification compares lines; it is not an expert opinion. No health or safety decision should rest on it.
- Activities in becquerels are orders of magnitude only: they rest on an estimated efficiency curve, not on manufacturer data, and have not been checked against a source of known activity.
- Developed and tested on an RC-103. Device settings are written with the commands of the reference library and have not all been tried on every firmware. The app never writes the calibration or the firmware.

## Development

Building needs Xcode (Swift 5.10+). `Scripts/build-app.sh` builds `Radiactive.app` for Apple Silicon and Intel, `Scripts/make-dmg.sh` packs it into `Radiactive.dmg`, and `./bump_version.sh major|minor|patch|X.Y.Z` updates the version in the app and the READMEs. `swift run Radiactive` starts the app (in French, the language of the source strings); `swift test` runs the tests.

- `Sources/RadiacodeKit`: USB transport, device protocol and the analysis, with no interface.
- `Sources/Radiactive`: the SwiftUI app.
- `Tests/RadiacodeKitTests`: tests of the library.
- `Resources`: icon and translations.

## Credits

The USB protocol is ported from the Python library [radiacode](https://github.com/cdump/radiacode) by Maxim Andreev, under the MIT licence (see `LICENSES/radiacode-MIT.txt`).

Reference spectra: RC-101 measurements by Jan Helebrant, SÚRO (National Radiation Protection Institute, Prague), [CC BY-SA 4.0](https://github.com/juhele/opengeodata/tree/master/amateur_spectrometry/_SURO_data); [Gamma Spectrum Database](https://github.com/OpenGammaProject/Gamma-Spectrum-Database) of the Open Gamma Project, GPLv3 (licence and original files are inside the app).
