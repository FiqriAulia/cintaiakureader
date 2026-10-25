# CintaiAkuReader

[Bahasa Indonesia](README.md) · **English**

**An unofficial engine for macOS and iPad** for visual novels built on the **NeXAS** engine (`.pac` archives). The archive reader, script virtual machine and player were rewritten from scratch in Swift,
so games that were originally Windows-only can run on a Mac or iPad from a single codebase. Platforms: macOS 13+ and iPadOS 16+.
The project is a *reverse-engineering* study done with AI assistance (LLM agents), verified with automated tests and by comparison with recordings of the original game.

> **Not an official product.** Not affiliated with, endorsed by, or approved by the developers or publishers of any game. Game and brand names belong to their rights holders
> and are mentioned only to indicate compatibility. The sample app is called "Cintai Aku dengan Serius" (a literal Indonesian rendering of the game's English title) purely as a working name.
>
> **SUPPORT AND BUY THE ORIGINAL GAME** at [JAST USA](https://jaststore.com/games/jast023/majikoi-love-me-seriously). Buy the original game before even trying to do this.

> **Language note:** the documentation in `docs/` and the code comments are written in **Indonesian**. This README is the English entry point; the links below point to the Indonesian documents.

## What is NOT in this repository
**The engine only.** No game assets: no images, audio, video, fonts, story text, `.pac` archives, saves or executables, and no game screenshots. You must own a legitimate copy of the game.
The documents describe formats and behaviour based on analysis; quotations from the game are intentionally left out.

## Contents
| Part | Purpose |
|---|---|
| `Sources/CintaiAkuReader` | `.pac` archive reader (read per entry, no extraction), script parser, script virtual machine, data tables |
| `Sources/CintaiAkuReaderPlayer` | the player: 800×600 renderer (CoreGraphics), system UI (config, save/load, gallery), audio, a pure-Swift Ogg Vorbis decoder, touch/keyboard/gamepad input |
| `Sources/cintaiakureader-player`, `Sources/cintaiakureader-player-s`, `Sources/cintaiakureader-cli` | the macOS apps and the command-line tool (entry listing, disassembler, corpus audit) |
| `ios/` | the iPad app shell (XcodeGen) |
| `docs/` | format notes, analysis results, feature status and confidence labels (Indonesian); start with [`docs/pemetaan-dan-tabel.md`](docs/pemetaan-dan-tabel.md) (how script ids map to files and tables, config mapping between the editions, data in `docs/data/`) and [`docs/panduan-melanjutkan.md`](docs/panduan-melanjutkan.md) (contributor guide: setup, code map, open work on the "S" edition, analysis recipes) |
| `scripts/` | `.app` builders, iPad builder, game copier for iPad, coverage chart generator |
| `tools/` | Python analysis helpers: read/write original "S" save files, match recorded audio against archive audio, measure rotation between two frames, and a copyright scanner that checks the repo for game text before you commit |

Other useful documents: [`docs/save-format-s.md`](docs/save-format-s.md) (original save format), [`docs/asset-formats.md`](docs/asset-formats.md) (archives and `.dat` tables), [`docs/script-format.md`](docs/script-format.md) (script functions).

## Getting started
```bash
export CINTAIAKUREADER_GAME_DIR="/path/to/your/game"      # folder containing Script.pac, System.pac, ...
swift build
swift test                                                # tests that need the game are skipped automatically without it
./scripts/make-app.sh                                     # macOS: output in build/CintaiAku.app (no game assets are bundled)
./scripts/build-ipad.sh sim                               # iPad simulator (needs xcodegen)
```
For a real iPad see `docs/aplikasi-ipad.md` (a free Apple ID signature lasts 7 days; replace `<TEAM_ID>` with your own).

## Script-function coverage
How many of the games' script functions are already translated to Swift and how many are not (counted over all scripts of both games; only function numbers and call counts, no game content):

![Script-function translation coverage](docs/coverage.svg)

| Game | Distinct functions | Translated | Call-weighted |
|---|---|---|---|
| Game 1 | 158 | 158 (100.0%) | 100.0% |
| "S" edition | 169 | 101 (59.8%) | 92.4% |

For the first game, 61 functions are verified, 81 are approximations and 16 are intentionally no-ops. The list of untranslated functions and how to regenerate the chart: [`docs/coverage.md`](docs/coverage.md), `scripts/make-coverage.py`.

## Status and limitations
- Developed and tested on **two games** of the same series; other games on the same engine are untested. The first game is playable from start to finish; support for the "S" edition is incomplete (some screen effects are not drawn yet).
- Every finding carries a label: **V** verified, **K** strong guess, **D** guess, **?** unknown. Do not treat guesses as facts.
- This code was written with AI assistance and comes with no warranty of any kind.

## Ethics and law
Use only with your own copy of the game and only for personal or educational purposes. Check your game's license terms (EULA) and your local law on reverse engineering.
For copyright concerns or takedown requests, open an issue or contact the repository owner.

## Credits and related projects
This repository contains no third-party code; the items below were used as tools or references, and their copyrights belong to their respective owners.

**Tools and references used**
- [Ghidra](https://ghidra-sre.org/) (NSA, Apache-2.0): static analysis of the game executable to understand the original engine's behaviour.
- The [Vorbis I specification](https://xiph.org/vorbis/doc/Vorbis_I_spec.html) and [libvorbis](https://github.com/xiph/vorbis) (Xiph.Org): references for the pure-Swift Ogg Vorbis decoder; its output is compared in tests against the system decoder and libvorbis table values.
- Apple frameworks (CoreGraphics, ImageIO, AVFoundation, SwiftUI) and the [Swift](https://www.swift.org/) language.
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) for the iPad project.
- Analysis helpers in `tools/` (run separately, not part of the apps): [FFmpeg](https://ffmpeg.org/), [NumPy](https://numpy.org/), [OpenCV](https://opencv.org/), [Pillow](https://python-pillow.org/).
- AI assistance (LLM agents) for writing code and analysis, verified with tests and comparison against the original game.

**Game rights holders**
The game, its names and brands belong to their rights holders (developer Minato Soft; English release by [JAST USA](https://jaststore.com/games/jast023/majikoi-love-me-seriously)). Please buy the original game.

**Related projects (not sources of this repository's code)**
- [uyjulian/zbspac](https://github.com/uyjulian/zbspac): archive and script utility for NeXAS games (a different PAC variant; the repo is archived).
- [morkt/GARbro](https://github.com/morkt/GARbro): VN asset viewer/extractor that can open NeXAS PAC archives.

## License
MIT, see `LICENSE`.
