# Radiacode for macOS

A native macOS app for the Radiacode RC-103 gamma spectrometer, connected over USB. Simple on the main screen, with the advanced tools one click away in the toolbar and the menu bar.

[Français](README.fr.md)

![Measure mode: dose rate, count rate and the gamma spectrum of a thorium source](docs/screenshots/measure.png)

> "Radiacode" is a trademark of its manufacturer. This app is independent and is neither published nor endorsed by them.

## Features

**Measure**
- Live dose rate (µSv/h, µR/h), count rate (cps, cpm) and accumulated dose.
- Gamma spectrum in keV, accumulated or over the last seconds, on linear, square-root or logarithmic scale.
- Recognised sources named in plain words, graded from improbable to highly probable.

**Analysis**
- Peak search, isotope identification against a library of 47 sources, and the share of each nuclide.
- Background measurement for a fixed time or until the spectrum is stable, then subtraction; each peak says whether it comes from the sample or from the background.
- SNIP continuum, smoothing, zoom, reference lines, spectrogram (dots or heat map), dose-rate history, CSV export.
- Energy calibration corrected on the identified lines, for the session only.

![Analysis mode: spectrum, spectrogram, history and the identification panel](docs/screenshots/analysis.png)

**Detection**
- Targeted search for one nuclide, even as a trace: every line fitted with the detector's peak shape, lines combined, verdict given with Currie's decision threshold and detection limit.
- Fast recognition of a strong source in a few tens of seconds.

![Detection mode: fitted lines and Currie limits for caesium-137](docs/screenshots/detection.png)

**Nuclides**
- Decay chains with half-lives and gamma lines, members seen in the spectrum and members inferred from them.
- Activity over time from the Bateman equations, and an activity calculator.
- Nuclide chosen from a periodic table.

![Nuclides mode: the decay chain of thorium-232](docs/screenshots/nuclides.png)

**Device**
- Identity, battery, temperature, calibration and event log.
- Sound, vibration, screen, units and alarm thresholds set from the Mac.
- Spectrum and dose resets, each behind a confirmation.

**App**
- English and French, light and dark appearance, four spectrum themes.
- Built-in help that explains every measurement and every calculation (⌘?).

## Install

Requires macOS 14 or later and Xcode or the Command Line Tools (Swift 5.10+).

```
Scripts/build-app.sh
open Radiacode.app
```

For development: `swift run Radiacode` starts the app (in French, the language of the source strings), `swift test` runs the tests.

## Before you start

- Use a USB **data** cable. Many USB-C cables only charge, and the device is then never detected.
- Turn off Bluetooth on the phone paired with the device, or close its app: two readers share the measurements and each gets only part of them.
- Only one application can open the device over USB at a time.

## Limits

- Identification compares lines; it is not an expert opinion. No health or safety decision should rest on it.
- The app does not compute activities in becquerels: that needs the detector's absolute efficiency.
- Device settings are written with the commands of the reference library and have not all been tried on every firmware. The app never writes the calibration or the firmware.

## Project layout

- `Sources/RadiacodeKit`: USB transport, device protocol and the analysis, with no interface.
- `Sources/Radiacode`: the SwiftUI app.
- `Tests/RadiacodeKitTests`: tests of the library.
- `Resources`: icon and English translation.

## Credits

The USB protocol is ported from the Python library [radiacode](https://github.com/cdump/radiacode) by Maxim Andreev, under the MIT licence (see `LICENSES/radiacode-MIT.txt`).
