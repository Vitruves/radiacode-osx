/// The manual in English. Keep it in step with `HelpTopic.french`, topic by topic.
extension HelpTopic {
    static let english: [HelpTopic] = [
        HelpTopic(id: "start", group: .start, title: "Getting started", symbol: "play.circle", text: """
        Connect the Radiacode over USB with a **data cable** (a charge-only cable is not enough). The app finds it by itself; the line at the top of the window shows its serial number.

        Turn off Bluetooth on your phone while you use the app: the device does not keep its measurements once they are read, so two readers would each get only part of them.

        ## Four modes, in the toolbar

        **Measure** shows the essentials: dose rate, spectrum and recognised sources. This is the everyday mode. Its “Sample” line gives the length of the measurement and compares it with the recorded background. “New sample” starts from zero in the app without erasing the Radiacode's spectrum, for a set duration if you wish, after which the measurement stops with a sound. “Pause” holds the count in the app: what the device counts in the meantime is left out on resuming. “Save” keeps the sample in a file to analyse later (“Open…” loads it in place of the live measurement, which goes on without being shown; “Back to live” returns to it), or writes a plain-text report: duration, counts, dose rate, comparison with the background, sources and peaks. A reopened sample is analysed afresh, with the background currently recorded if it has the same energy scale. The “α β” button (or the side panel, ⌥⌘I) opens beside the spectrum the running estimate of the alpha and beta particles emitted in the recognised sources: each source's activity comes from the net rate of its gamma lines, the crystal's efficiency and the distance you enter, then the decay chain gives the particles per second. It is an estimate within a factor of 2 for a bare point source, not a measurement. On opening, the app asks whether to resume the measurement in progress or start from zero.

        **Analysis** adds every spectrum setting, the spectrogram, the history and a side panel: isotopes, count rate, contributions, peaks, calibration, background. In the Display menu, “Sharpen peaks” draws the deconvolved spectrum (Richardson-Lucy method): the peaks the crystal widens tighten up, and two lines about one peak width apart come apart. It is a view, and it amplifies noise: the peak search and the identification still work on the spectrum as counted. For a source that is only possible so far, the panel estimates how much more measurement it would take to conclude, if its signal holds. The line library has a window of its own (Analysis menu, ⌘L).

        **Detection** looks for one specific nuclide, even as a trace.

        **Nuclides** explains where the lines come from: decay chains, how activities change with time, a calculator.

        Everything that is not on screen is in the menu bar: View, Spectrum, Analysis, Background, Device. The small ⓘ buttons open a short explanation where you are.

        ## Settings

        Radiactive › Settings (⌘,) gathers the lasting choices: the language (English or French), the app's appearance (system, light or dark), the spectrum theme (black and amber, slate, paper, or the app's own), the default plot and spectrogram, the peak threshold and the duration offered for the background. They are the same settings as in the window and the menu bar: changing one changes the other.
        """),
        HelpTopic(id: "workflow", group: .start, title: "Measuring a sample", symbol: "list.number", text: """
        To find out what an object contains, compare it with what the detector sees without it.

        **1. The background.** Move every sample away. Menu Background › Measure the background, and choose a duration. The app resets the spectrum, counts, then saves the reference.

        **2. The sample.** Place it against the back of the device, at the crystal mark. Start "Measure a sample": the spectrum restarts from zero and the background is subtracted.

        **3. Reading it.** The peaks that remain come from the sample. Analysis mode assigns them; Detection mode answers the question "is there caesium-137?" with a confidence level.

        ## How long?

        For a clearly active object (gas mantle, mineral, radium dial), a few minutes are enough. For a trace (caesium in mushrooms or soil), allow several hours for the background and for the sample. Precision improves as the square root of time: four times longer for twice as good.
        """),
        HelpTopic(id: "dose", group: .measures, title: "Dose rate and count rate", symbol: "gauge.with.dots.needle.33percent", text: """
        **The count rate** (cps, counts per second, or cpm, per minute) is what the detector really measures: the number of gamma photons that interacted in the crystal.

        **The dose rate** (µSv/h) is computed by the device from the counts and their energy. It estimates the effect of the radiation on the body. 1 µSv/h is about 100 µR/h.

        ## Orders of magnitude

        Natural background lies between 0.05 and 0.3 µSv/h depending on the ground and the altitude. In an airliner: 2 to 5 µSv/h. A dental X-ray: about 5 µSv at once. Average natural exposure in France: about 3,000 µSv per year, or 0.3 µSv/h on average.

        ## Uncertainty

        Decays happen at random. On N counts, the statistical uncertainty is √N: 100 counts give ±10 %, 10,000 counts ±1 %. The percentage shown beside the value is the one the device reports for its own running average.

        **Session dose** starts at zero when the app opens. It integrates gamma dose rates at the detector, including natural background, over the measured intervals. The Radiacode’s own dose counter is available in the Device window.

        ## Distance and time

        Gamma rays can reach you at a distance. Holding a sample brings your hand especially close to the source. A detector touching the sample measures the field at that location. To estimate the rate at your torso, place the detector where your torso would be.

        For a source small compared with the distance, with no shielding and little scattering, its contribution to the dose rate varies approximately as **1/r²**. For example, moving from 10 to 20 cm from the centre of a small source reduces its contribution to about one quarter. Ambient background adds to that rate. This approximation becomes unreliable in contact with an extended sample. At a constant dose rate, dose is proportional to exposure time.
        """),
        HelpTopic(id: "spectrum", group: .measures, title: "Reading a gamma spectrum", symbol: "waveform.path.ecg", text: """
        The caesium iodide crystal gives a flash of light for each gamma photon, brighter the more energy the photon deposited. The device sorts these flashes into 1024 channels, converted to energy (keV) by a calibration: E = a₀ + a₁·c + a₂·c².

        ## The peaks

        A nuclide emits photons of fixed energies. When a photon deposits all its energy, it falls in the **full-energy peak**, at the energy of the line. This is the signature we look for: 661.7 keV for caesium-137, 1460.8 keV for potassium-40.

        ## The rest

        Often the photon deposits only part of its energy before leaving (Compton effect): this forms a continuous plateau under each peak, ending in a **Compton edge**. A small crystal like that of the RC-103 lets many high-energy photons escape: peaks above 1 MeV are weak, and the continuum is large.

        Near 200 keV the **backscatter peak** appears (photons sent back by nearby materials); near 75 keV, the X-rays of lead or bismuth. These are not lines of the nuclide.

        ## Resolution

        A peak is not a thin line but a bell: its full width at half maximum is about 8.4 % of the energy at 662 keV (56 keV) and varies as the square root of the energy. Two lines closer than this width merge into one peak. This is the main limit of a scintillation detector, and the reason the app requires several lines before it names a source.

        ## Scales

        **Log** shows large and small peaks together: it is the working scale. **Lin** keeps the true proportions. **√** is a compromise where statistical noise has the same height everywhere.
        """),
        HelpTopic(id: "spectrogram", group: .measures, title: "Spectrogram and recent spectrum", symbol: "square.grid.3x3.fill", text: """
        The **accumulated** spectrum adds everything since the last reset: it gets sharper and sharper. The **recent** spectrum keeps only the last seconds: it reacts fast, which helps when you move around looking for a source.

        The **spectrogram** stacks these time slices: energy along the horizontal axis, aligned with the spectrum, time downwards, colour by number of counts (blue, cyan, yellow, red). A source you approach makes vertical bands appear at its energies.

        Two renderings: **Dots**, where each cell is a separate dot, readable at low count rates; **Continuous**, a full image, more readable when the count rate is high. The duration of one row can be set from 1 to 10 seconds.

        ## Identifying on the recent spectrum

        In **Recent** mode, identification and detection only use the last window (10 s to 5 min, set next to the selector). The "recent · 30 s" badge next to the recognised sources and the identified isotopes is there as a reminder. That window holds few counts: sources come and go from one second to the next. This is expected; for a steady result, switch back to **Accumulated**.
        """),
        HelpTopic(id: "background", group: .measures, title: "The background", symbol: "square.stack.3d.down.right", text: """
        With no sample at all, the detector already counts: radon progeny in the air, potassium-40 and thorium in walls and ground, cosmic rays, and a faint radioactivity of the device's own materials.

        Subtracting this reference spectrum, scaled to the same duration, leaves only what the sample adds. The background peaks disappear, including those that come from the detector itself.

        ## The price of subtraction

        A subtraction adds noise: the variance of the result is the sum of that of the measurement and that of the background, the latter multiplied by (measurement duration / background duration)². A short background subtracted from a long measurement therefore dominates the noise. Detection mode shows the share of the noise due to the background; above one half, lengthening the background helps more than lengthening the measurement.

        ## How long?

        With the duration "Until stable", the app stops the measurement when the shape of the spectrum no longer moves. It cuts the energy range into 8 bands and waits until the count rate of every significant band (at least 2 % of the counts) is known within 5 %, that is 400 counts per band, with a minimum of 10 minutes. In a natural background this takes about 25 minutes. Settings › Measure offers two other requirements: Fast (10 %, 5 minutes at least, about 6 minutes) for a clearly active sample, and Precise (2.5 %, 30 minutes at least, about 1 h 35) to look for a trace. The estimated time left is shown during the measurement.

        ## On screen

        **Overlaid**, the saved background is drawn under the spectrum as a solid grey shape, scaled to the same duration and lightly smoothed so it stays readable. **Subtracted**, it leaves the plot: a line marks zero, the axis reads "net counts" and the "Background subtracted" badge shows above the spectrum.

        ## Good practice

        Measure the background in the same place, in the same position, shortly before or after the sample: radon varies from hour to hour and from room to room. Do it again if you change location.
        """),
        HelpTopic(id: "peaks", group: .algorithms, title: "Peak search", symbol: "chart.line.uptrend.xyaxis", text: """
        For each channel, the app compares the counts of a window about 1.2 peak widths wide with the continuum estimated from two neighbouring windows, one on each side. The difference, divided by its uncertainty, gives a **significance** in standard deviations (σ).

            net = Σ centre − width × (left mean + right mean) / 2

        The peaks are the local maxima of this profile that exceed the threshold. Unlike a search for maxima on the raw curve, this method is not fooled by a falling continuum.

        The energy of the peak is the centroid of the counts above the continuum, recomputed until it settles.

        ## The threshold

        At **4 σ** (the normal setting), chance alone produces less than one false peak per spectrum. At **3 σ**, sensitivity improves but a few false peaks appear: acceptable because a source is named only if several of its lines are found. **5 σ** keeps only the indisputable. Setting: menu Analysis › Peak detection threshold.

        Below 25 keV the electronic threshold of the device dominates: the region is ignored.
        """),
        HelpTopic(id: "identification", group: .algorithms, title: "Source identification", symbol: "atom", text: """
        The peaks are compared with a library of about fifty sources (natural uranium and thorium series, potassium-40, fission products, calibration sources, medical isotopes) with their lines and intensities.

        A library line is "found" if a peak falls within half a peak width of its energy.

        ## The score

        Each expected line weighs according to its intensity and the approximate efficiency of the crystal, which falls above 150 keV. The score is the share of this expected signal that is actually found.

        ## The safeguards

        The most convincing source is accepted first and "claims" its peaks; another source may reuse a peak only if its own line is closer to it.

        A source with several lines must show at least two of them in separate peaks: a single peak cannot decide between neighbouring lines.

        A lone line below 150 keV stays "possible" at best: this region is crowded with X-rays and backscatter.

        **Highly probable**: at least 3 lines found and 60 % of the expected signal. **Probable**: the main line and at least half of the signal. **Possible**: compatible, but not enough to conclude. **Improbable**: almost none of the expected signal, or a lone line below 150 keV next to a well-identified source (americium-241 at 59.5 keV near a thorium source, for example): most often an X-ray or backscatter from that source.

        For each source, the panel lists its lines with their expected strength and, for those found, by how many σ they stand above the continuum. "9 lines of 24 · 71 % of the expected signal" is the share of the signal that is found, not a probability. The bismuth X-rays that come with the uranium and thorium series (near 76 keV) are listed apart: they explain the peak they make, without counting in the identification.

        ## Fast detection

        In parallel, the app tests every library source through all its lines at once, fitted together on the spectrum. A strong source is recognised in a few tens of seconds, before its peaks cross the threshold one by one. A source detected this way also explains its lines, its Compton edge and its backscatter: another source that only stands on those structures is graded "Improbable".

        ## Sample or background?

        When a background is saved, each peak in the list says whether it comes from the sample, is present in the background too, or is fully explained by the background. The line is fitted separately in both spectra, then the rates are compared at 3 σ.

        ## Correcting the calibration

        The device's calibration drifts, especially at high energy. When the offset shows, the panel says so below the peak list, with the Correct button (or menu Analysis › Correct the calibration on the identified lines): the app fits the channel energies on at least three reliable, well-spread lines, and refuses when the fit is not trustworthy. The correction only affects what the app displays and analyses, for the current session: nothing is written to the device.

        ## Contributions

        The share of each nuclide is that of its net counts among the assigned peaks. It is not an activity: the efficiency of the detector is not corrected for, and it favours low energies.
        """),
        HelpTopic(id: "continuum", group: .algorithms, title: "The continuum (SNIP)", symbol: "scissors", text: """
        SNIP (Statistics-sensitive Non-linear Iterative Peak-clipping, Ryan et al. 1988, improved by Morháč et al. 1997) estimates the continuous background under the peaks, with no assumption about its shape. It is the reference method of spectrometry software.

        ## Principle

        The counts are first compressed by the LLS operator, so that large and small peaks are treated alike:

            v = ln( ln( √(y + 1) + 1 ) + 1 )

        Then, for a half-window p, each channel is replaced by the mean of its two neighbours p channels away, if that mean is lower:

            v[i] ← min( v[i], ( v[i − p] + v[i + p] ) / 2 )

        A peak, narrower than the window, is shaved off; the continuum, which varies slowly, does not move. The window starts from its largest value and shrinks to 1, which preserves the edges of broad structures. The inverse transformation gives counts back.

        ## In the app

        The window follows the resolution of the detector: two peak widths on each side, so wider at high energy. Menu Analysis › Continuum (SNIP): draw it under the spectrum, or remove it to see only the peaks.
        """),
        HelpTopic(id: "detection", group: .algorithms, title: "Fine detection", symbol: "scope", text: """
        Looking for one specific nuclide is more sensitive than looking for peaks blindly: we know where to look and what shape to expect.

        ## Fitting the peak shape

        Around each line (±1.5 peak widths), the app fits by weighted least squares:

            y(c) = A · g(c) + b₀ + b₁ · c

        where g is the detector's Gaussian, of known position and width, and b₀ + b₁·c a straight continuum. Each channel weighs the inverse of its variance. A is directly the peak area in counts, and the fit gives its uncertainty σ. When the shape is known, this is the most precise linear estimate of the area: it uses every channel, where simply counting in a window treats the centre and the edges alike.

        Peaks already found next to the line are fitted at the same time, so that their flanks are not mistaken for continuum.

        ## Combining the lines

        The significances z = A/σ of the lines are combined by the weighted Stouffer method, each line weighing according to its expected signal relative to its noise:

            Z = Σ wᵢ·zᵢ / √( Σ wᵢ² )

        Lines closer than half a peak width are merged: the detector cannot separate them.

        ## The verdict

        **Detected** from 3 σ (less than one chance in 700 of a chance effect). **Hint** between 1.6 and 3 σ. Below that, **not detected**.

        ## Currie limits

        The laboratory reference since 1968. For the main line, with σ₀ the standard deviation of the net when there is no signal:

            L_C = 1.645 · σ₀        L_D = 2.71 + 3.29 · σ₀

        Above the **decision threshold L_C**, a detection is declared with 5 % false alarms. The **detection limit L_D** is the signal that would be detected 95 times out of 100: it is the sensitivity of the measurement. The "time to cross L_C" extrapolates the current net rate.

        ## What the app does not do

        No activity in becquerels: that would need the absolute efficiency of the detector and the geometry of the sample. And a signal at 662 keV does not by itself prove caesium-137: bismuth-214 (radon) has a line at 665 keV. Hence the importance of the subtracted background.
        """),
        HelpTopic(id: "decay", group: .algorithms, title: "Decay chains", symbol: "arrow.triangle.branch", text: """
        An unstable nucleus transforms by emitting radiation. **Alpha**: it loses 2 protons and 2 neutrons. **Beta minus**: a neutron becomes a proton. **Electron capture** or **beta plus**: a proton becomes a neutron. **Isomeric transition**: the nucleus, left excited, emits a gamma photon without changing its nature.

        The gamma photons the spectrometer sees accompany these transformations. In a chain they rarely come from the parent: thorium-232 itself emits almost nothing visible; its lines are those of its progeny (Ac-228, Pb-212, Bi-212, Tl-208).

        ## Half-life

        The time after which half of the nuclei have decayed. The activity (decays per second, in becquerels) is A = λ·N, with λ = ln 2 / half-life.

        ## Bateman equations

        Starting from the pure parent, the amount of the n-th member of a linear chain is:

            Nₙ(t) = N₁(0) · λ₁…λₙ₋₁ · Σᵢ e^(−λᵢt) / Πⱼ≠ᵢ (λⱼ − λᵢ)

        When the chain splits (bismuth-212 gives polonium-212 in 64 % of cases and thallium-208 in 36 %), the app adds all the paths, each weighted by its branching ratios.

        ## Secular equilibrium

        If the parent lives much longer than its progeny, each one ends up decaying as fast as it forms: all activities reach that of the parent (multiplied by the branching). It takes a few half-lives of the slowest descendant: about thirty years for the thorium series, because of radium-228.

        A sample may not be in equilibrium: a recent gas mantle, whose thorium was chemically purified, shows lines that are still growing.

        ## Inferring alpha and beta from gamma

        The detector sees neither alpha nor beta particles: the case stops them. But they can be inferred. A gamma line signs the decay of one specific nuclide, and that decay is most often a beta followed by a gamma. Seeing the line at 583 keV means knowing that thallium-208 is decaying by beta minus.

        And a nuclide can exist only if its ancestors exist: every link upstream of a nuclide that is seen must be present, even if silent. The diagram marks them "presence inferred". At equilibrium each has the same activity as its neighbours (branching aside): each gamma counted therefore corresponds to a known number of alpha and beta particles emitted in the chain. For the thorium series, 6 alpha and 4 beta per decay of thorium-232.

        This reasoning gives proportions, not becquerels: that would need the absolute efficiency of the detector.

        Half-lives and branching ratios come from evaluated data (ENSDF, DDEP); branches below 0.1 % are left out.
        """),
        HelpTopic(id: "reset", group: .device, title: "Resets", symbol: "arrow.counterclockwise", text: """
        There are two resets, in the Device menu and in the toolbar. Each asks for confirmation.

        **Reset the spectrum** erases the spectrum accumulated in the device; the measurement restarts from zero.

        **Reset device dose** clears the Radiacode’s internal dose counter. Session dose starts at zero each time the app opens.

        ## Device settings

        Menu Device › Information and settings (⇧⌘I): identity, status, calibration, event log, and the settings usually made on the device or the phone: sound, vibration, screen brightness and timeout, units, alarm thresholds. Each change is written to the device at once and is undone the same way. The app writes neither the calibration nor the firmware.

        ## Is it risky for the device?

        No. These are the same two commands as those of the official application and of the open-source cdump/radiacode library: they empty measurement counters, nothing else. They touch neither the energy calibration, nor the settings, nor the firmware. The app never writes any other parameter to the device.

        The erased data cannot be recovered, however: export the spectrum as CSV first (Spectrum menu) if you care about it.

        "Clear the spectrogram" only concerns the app's display, not the device.
        """),
        HelpTopic(id: "limits", group: .device, title: "Limits and precautions", symbol: "exclamationmark.triangle", text: """
        The RC-103 is an excellent field instrument, not a calibrated laboratory device.

        **Range**: about 25 to 2,760 keV. Pure alpha and beta emitters (polonium-210, strontium-90) are invisible.

        **Resolution**: about 8.4 % at 662 keV. Neighbouring lines merge.

        **Calibration**: that of the device, which can drift by a few keV, especially at high energy and with temperature. A peak measured at 2,595 keV for a line at 2,614.5 keV is nothing unusual.

        **Identification**: a comparison of lines, not an expert opinion. It does not replace a laboratory analysis, and no health or safety decision should rest on it.

        Radiacode is a trademark of its manufacturer; this app is independent. The communication protocol comes from the open-source cdump/radiacode library (MIT licence).
        """),
    ]
}
