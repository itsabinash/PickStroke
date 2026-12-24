<div align="center">
  <img src="assets/icon/app_icon.png" alt="Pickstroke Logo" width="96" height="96">

  <h1>Pickstroke</h1>

  <p><strong>Free, open-source Android guitar practice app</strong> — sample-accurate metronome, speed trainer, strumming &amp; Indian Taal visualizer, chromatic tuner, scale highway, and local chord sheets.</p>

  <p>
    <a href="https://github.com/itsabinash/PickStroke/releases/latest">
      <img src="https://img.shields.io/github/v/release/itsabinash/PickStroke?style=flat-square&color=FFB020&label=Release" alt="Latest Release">
    </a>
    <a href="LICENSE">
      <img src="https://img.shields.io/badge/License-GPL--3.0-00E676?style=flat-square" alt="License: GPL-3.0">
    </a>
    <img src="https://img.shields.io/badge/Platform-Android%20(API%2024%2B)-lightgrey?style=flat-square" alt="Platform: Android">
    <img src="https://img.shields.io/badge/Built%20with-Flutter-02569B?style=flat-square&logo=flutter" alt="Built with Flutter">
  </p>

  <p>
    <a href="https://github.com/itsabinash/PickStroke/releases/latest"><strong>Download Latest APK</strong></a>
    &nbsp;&middot;&nbsp;
    <a href="https://itsabinash.github.io/PickStroke/">Website &amp; Showcase</a>
    &nbsp;&middot;&nbsp;
    <a href="https://youtu.be/jWhmxfOpUa8">Feature Preview Video</a>
    &nbsp;&middot;&nbsp;
    <a href="https://github.com/itsabinash/PickStroke/issues">Report a Bug</a>
  </p>
</div>

---

## Feature Preview

<div align="center">
  <a href="https://youtu.be/jWhmxfOpUa8">
    <img src="https://img.youtube.com/vi/jWhmxfOpUa8/hqdefault.jpg" alt="Watch Pickstroke Feature Preview on YouTube" width="520">
  </a>
  <br>
  <em>Click to watch the feature walkthrough on YouTube</em>
</div>

## Screenshots

| Practice &amp; Strum Guide | Speed Trainer | Daily Session Builder | Chromatic Tuner |
| :---: | :---: | :---: | :---: |
| <img src="docs/screenshots/continuous-mode.jpeg" width="180" alt="Continuous Mode"> | <img src="docs/screenshots/speed-mode.jpeg" width="180" alt="Speed Trainer Mode"> | <img src="docs/screenshots/daily-session-builder.jpeg" width="180" alt="Daily Session Builder"> | <img src="docs/screenshots/tuner.jpeg" width="180" alt="Chromatic Tuner"> |

| Scale Highway (Landscape) | In-Practice Controls |
| :---: | :---: |
| <img src="docs/screenshots/scale-practice-landscape.jpeg" width="360" alt="Landscape Scale Highway"> | <img src="docs/screenshots/landscape-controls.jpeg" width="360" alt="Landscape Controls"> |

More screenshots and full showcase on the **[Pickstroke Website](https://itsabinash.github.io/PickStroke/#screenshots)**.

## Features

- **Real-Time Metronome & Speed Trainer** — Powered by [`flutter_soloud`](https://pub.dev/packages/flutter_soloud) with `Stopwatch`-compensated scheduling, `4/4`, `3/4`, `6/8`, `2/4`, `5/4`, `7/8`, and `10/8` time signatures, subdivisions, tap tempo, optional 1-bar count-in, Beat-1 screen flash, and multi-step BPM ramping.
- **Color-Coded Strumming Pattern Visualizer** — 42 built-in patterns (including Hindustani Taals such as Keherwa, Dadra, Rupak, and Jhaptaal) plus custom pattern creation, synced in real time with the metronome.
- **Chromatic Guitar Tuner** — Real-time YIN pitch detection (`68–1000 Hz`) with cents needle, Standard & Drop D presets, and synthesized reference tones.
- **Scales & Indian Classical Thaats** — 17 scale formulas including all 10 Hindustani Thaats across 12 chromatic keys with degree-aware pitch spelling, landscape fretboard highway, `10%–125%` slow-motion speed control, and round-end auto-ramp.
- **10 / 20 / 30-Min Daily Session Builder** — Structured practice blocks combining finger-independence warm-up drills and tiered scale practice with optional 30-second reset breaks, pin/swap controls, and session resume.
- **Song Finder & Local Chord Sheets** — Search 149 bundled English & Hindi song presets or look up tempo/key metadata online, then practice with a transposable, BPM-synced auto-scrolling chord/lyric sheet and Capo adjustment.

## Privacy & Permissions

Pickstroke has **no ads, no analytics, no tracking, and no user accounts**.

| Permission | Purpose |
| :--- | :--- |
| `RECORD_AUDIO` | Real-time on-device pitch detection for the chromatic tuner (requested only when opening the Tuner). Audio is never recorded, stored, or transmitted. |
| `INTERNET` | Used only when you actively search for song metadata or open a web search for chord sheets. |
| `WAKE_LOCK` | Keeps the screen awake while practicing. |

For full details, see the [Pickstroke Website & Privacy Policy](https://itsabinash.github.io/PickStroke/#privacy).

## Project Structure

```text
├── android/                  # Android Gradle config, manifest, and Kotlin MainActivity
├── assets/                   # App icon, bundled en_global/hi_in song packs, flagship etude JSON
├── docs/                     # GitHub Pages showcase & privacy page (index.html + screenshots)
├── lib/
│   ├── config/               # App version, API configuration, and website/legal URLs
│   ├── models/               # Metronome, preset, song, strum pattern, scale, and etude models
│   ├── providers/            # ChangeNotifier state for metronome, tuner, and scale trainer
│   ├── screens/              # Practice, Songs & Chords, Tuner, and Landscape Etude screens
│   ├── services/             # AudioEngine, PitchDetector, SongLookupService, generators, storage
│   ├── theme/                # Dark stage-friendly color palette and ThemeData
│   └── widgets/              # Reusable UI cards, pattern picker, sheets, and highway painter
└── test/                     # Unit and widget tests
```

## Getting Started

### Prerequisites

- Flutter SDK (`stable` channel) & Dart SDK
- Android SDK (`minSdk 24`, `compileSdk 37`) and Java 17

### Build & Run

```bash
git clone https://github.com/itsabinash/PickStroke.git
cd PickStroke
flutter pub get
flutter run
```

### Run Tests

```bash
flutter test
```

### Building a Release APK

```bash
flutter build apk --release
```

To sign the release APK with your own upload keystore, create `android/key.properties` (excluded by `.gitignore`) with `storePassword`, `keyPassword`, `keyAlias`, and `storeFile` pointing to your keystore inside `android/app/`. If `android/key.properties` is absent, Gradle falls back to debug signing so local builds continue to work.

Optionally, pass a GetSongBPM API key at build time:

```bash
flutter build apk --release --dart-define=GET_SONG_BPM_API_KEY=your_key_here
```

## Contributing & License

Contributions, bug reports, and pull requests are welcome! Feel free to open an [Issue](https://github.com/itsabinash/PickStroke/issues) or submit a Pull Request.

Pickstroke is licensed under the **GNU General Public License v3.0 (GPL-3.0)** — see [LICENSE](LICENSE) for details.

## Acknowledgments

- Tempo & key metadata attribution: [GetSongBPM.com](https://getsongbpm.com)
- Built, directed, and hardware-tested on real guitars with AI-assisted coding (`Antigravity`).
