"""Rebuild the offline OpenGamma data pack from a checkout of Gamma-Spectrum-Database."""
import argparse
import json
import math
from pathlib import Path
import re
import shutil
import subprocess
import zipfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("checkout", type=Path)
args = parser.parse_args()
out = Path(__file__).resolve().parents[1] / "Sources/RadiacodeKit/Resources/OpenGamma"
out.mkdir(parents=True, exist_ok=True)
revision = subprocess.check_output(["git", "-C", str(args.checkout), "rev-parse", "HEAD"], text=True).strip()
# Keep the signed, net counts until after broadening. Sum into 2 keV intervals, finer than the RC resolution.
records = []
with zipfile.ZipFile(out / "originals.zip", "w", zipfile.ZIP_DEFLATED) as originals:
    for path in sorted((args.checkout / "assets/spectra").glob("*.html")):
        html = path.read_text()
        start = re.search(r"""newPlot\(\s*['"][^'"]+['"]\s*,\s*""", html).end()
        traces, _ = json.JSONDecoder().raw_decode(html[start:])
        trace = next(t for t in traces if t["name"] in ("Clean Spectrum", "Spectrum"))
        energies = list(map(float, trace["x"]))
        counts = list(map(float, trace["y"]))
        assert len(energies) == len(counts) and all(a < b for a, b in zip(energies, energies[1:]))
        assert all(math.isfinite(v) for v in energies + counts)
        bins = [0.0] * (math.floor(energies[-1] / 2) + 1)
        for energy, count in zip(energies, counts):
            if energy >= 0:
                bins[math.floor(energy / 2)] += count
        records.append(dict(id=path.stem, bins=[round(v, 6) for v in bins]))
        originals.write(path, "assets/spectra/" + path.name)
    for path in sorted((args.checkout / "collections/_spectrum").glob("*.md")):
        originals.write(path, "collections/_spectrum/" + path.name)
    originals.write(args.checkout / "LICENSE", "LICENSE")
shutil.copyfile(args.checkout / "LICENSE", out / "COPYING.txt")
(out / "spectra.json").write_text(json.dumps(records, separators=(",", ":"), allow_nan=False) + "\n")
(out / "SOURCE.txt").write_text(
    f"Open Gamma Project, Gamma Spectrum Database. GPLv3. See COPYING.txt.\n"
    f"https://github.com/OpenGammaProject/Gamma-Spectrum-Database/tree/{revision}\n"
    "RadioCount adaptation: signed counts from the published Plotly traces grouped into 2 keV intervals. "
    "Original exports and measurement notes are in originals.zip.\n")
