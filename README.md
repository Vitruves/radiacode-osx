# Radiacode for macOS

A native macOS app for the Radiacode RC-103 gamma spectrometer, connected over USB. Simple on the main screen, with the advanced tools one click away in the toolbar and the menu bar.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-000000?logo=apple&logoColor=white) ![Swift 5.10+](https://img.shields.io/badge/Swift-5.10%2B-F05138?logo=swift&logoColor=white) ![Version 1.0.0](https://img.shields.io/badge/version-1.0.0-2ea44f) ![Radiacode RC-103](https://img.shields.io/badge/device-Radiacode%20RC--103-f5a623) ![USB](https://img.shields.io/badge/connection-USB-8e8e93) ![App: English, Français](https://img.shields.io/badge/app-English%20%C2%B7%20Fran%C3%A7ais-0a84ff)

**English** · [Français](docs/README.fr.md) · [Deutsch](docs/README.de.md) · [Español](docs/README.es.md) · [Italiano](docs/README.it.md) · [日本語](docs/README.ja.md)

![Measure mode: dose rate, count rate and the gamma spectrum of a uranium source, background subtracted](docs/screenshots/measure.png)

> "Radiacode" is a trademark of its manufacturer. This app is independent and is neither published nor endorsed by them.

## Getting started

Requires macOS 14 or later and Xcode or the Command Line Tools (Swift 5.10+).

```
Scripts/build-app.sh
open Radiacode.app
```

Then plug in the device. If it is not found:

- Use a USB **data** cable. Many USB-C cables only charge, and the device is then never detected.
- Turn off Bluetooth on the phone paired with the device, or close its app: two readers share the measurements and each gets only part of them.
- Close any other application using the device: only one can open it over USB at a time.

## The four modes

The toolbar switches between four modes (⌘1 to ⌘4). The built-in help explains every measurement and every calculation (⌘?).

### Measure

- Live dose rate (µSv/h, µR/h), count rate (cps, cpm) and session dose at the detector (µSv).
- Gamma spectrum in keV, accumulated or over the last seconds, on linear, square-root or logarithmic scale.
- Recognised sources named in plain words, graded from improbable to highly probable.

### Analysis

- Peak search, isotope identification against a library of 47 sources, and the share of each nuclide.
- Background overlaid or subtracted; each peak says whether it comes from the sample or from the background.
- SNIP continuum, smoothing, zoom, reference lines, spectrogram (dots or heat map), dose-rate history, CSV export.
- Energy calibration corrected on the identified lines, for the session only.

![Analysis mode: spectrum, spectrogram, history and the identification panel](docs/screenshots/analysis.png)

### Detection

- Targeted search for one nuclide, even as a trace: every line fitted with the detector's peak shape, lines combined, verdict given with Currie's decision threshold and detection limit.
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
- The app does not compute activities in becquerels: that needs the detector's absolute efficiency.
- Developed and tested on an RC-103. Device settings are written with the commands of the reference library and have not all been tried on every firmware. The app never writes the calibration or the firmware.

## Development

`swift run Radiacode` starts the app (in French, the language of the source strings); `swift test` runs the tests.

- `Sources/RadiacodeKit`: USB transport, device protocol and the analysis, with no interface.
- `Sources/Radiacode`: the SwiftUI app.
- `Tests/RadiacodeKitTests`: tests of the library.
- `Resources`: icon and translations.

## Credits

The USB protocol is ported from the Python library [radiacode](https://github.com/cdump/radiacode) by Maxim Andreev, under the MIT licence (see `LICENSES/radiacode-MIT.txt`).
