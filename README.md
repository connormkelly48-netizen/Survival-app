# ARK — Survival App

An open-source, offline-first Android toolkit for everyday use and infrastructure outages. Flutter keeps future desktop support possible. Android is the only supported target in the alpha series.

## Version 0.5.1 (alpha) — AI model selection and diagnostics
- Choose Compact (491 MB Qwen2.5 0.5B) or Balanced (1.12 GB [Qwen2.5 1.5B Instruct Q4_K_M](https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF), Apache-2.0) in Offline AI. Each is optional, independently installed, SHA-256 verified and removed; selecting one never downloads the other. Allow at least 650 MB or 1.45 GB free storage respectively, more for imports. Larger models may be slower and need more RAM; relative quality and speed are not verified.
- A conservative available-RAM check (900 MiB Compact; 2200 MiB Balanced) and severe thermal-status check run before inference. These are heuristic guards, not guarantees against an OS kill or overheating.
- Open the speedometer icon in Offline AI to run a local library lookup and a fixed fictional inventory generation test with a quantity and citation-format check. Diagnostics show elapsed, setup, prompt and generation timings, tokens/s, sampled process PSS, battery charge, temperature and thermal state where available. PSS is sampled once per second; charge change is a noisy whole-device measurement, not AI-specific energy consumption.
- To test actual offline operation: install a model first, unplug the phone, enable airplane mode and turn Wi-Fi off, open Offline AI, choose the installed model, tap the speedometer and run both tests. Repeat for the other model if desired. Copy diagnostics to share results manually (no chat history). A single test cannot establish accuracy or battery life. No telemetry is uploaded. Physical hardware measurements are still pending.

## Version 0.5 (alpha) — local AI assistant
- Open **Offline AI** on the dashboard or Preparedness. It searches installed knowledge packs on the device, ranks matching passages, and offers the full source article, attribution, and revision from each result.
- Optional CPU-only generative inference uses [llama.cpp b6500](https://github.com/ggml-org/llama.cpp/tree/b6500) and the [Qwen2.5 0.5B Instruct Q4_K_M GGUF](https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct-GGUF) model (about 491 MB, Apache-2.0 weights). Download in ARK or import that exact GGUF. The official file SHA-256 is checked before installation. No model weights are bundled or committed to GitHub.
- The model receives up to four local reference excerpts and the current question. Each question is independent; no conversational memory or cloud service. The UI lists the actual retrieved sources, and rejects out-of-range numeric citation markers. Citations are not proof that generated statements are correct. A small model can hallucinate; check original sources. No matching evidence means no generated answer.
- Reference-only mode uses no language model. Obvious safety-sensitive queries automatically use source excerpts instead of generated instructions (keyword-based, not a medical/safety classifier). Existing low-power appearance defaults to reference-only mode; if generation is enabled the token and thread budget are lower. The engine is CPU-only, reloads the model per question to release memory, and stops on request or when the app is backgrounded; cancellation during model loading may not be immediate.
- The AI model and articles remain device-local for offline use. The download is the only AI-related internet request, and only starts upon user confirmation. Chat history stays in the current screen session and is not uploaded or backed up. Imported articles may be untrustworthy. The assistant does not execute tools or actions.
- The 0.5 Android APK targets ARM64 only while native inference is being validated. Requires adequate free storage (at least ~650 MB before installation; file-picker caching may require more) and available RAM. Real-device speed, battery drain and model answer quality are not yet measured. The reference-only mode also works without weights.

## Version 0.4 (alpha) — offline knowledge library
- Open **Knowledge** from the dashboard or Preparedness. A built-in emergency starter pack (6 sourced articles) is installed locally on first use; three optional ARK packs (12 further articles) can be downloaded from GitHub before losing internet access.
- SQLite full-text search over titles, categories and article text, offline topic/pack filters, bookmarks, adjustable text size and source/licence information on every article.
- Download optional ARK packs explicitly, import local `.arkpack` files, or remove downloaded packs. Imports are atomic and build a native SQLite FTS4 index; duplicates are rejected. Plain-text article rendering does not execute scripts or load images or web pages.
- [Pack format, downloads and Wikipedia extraction instructions](knowledge/README.md). Each pack is limited to 64 MiB/20,000 articles. An independent Kiwix reader is required for ZIM archives; the catalog links open externally. Full Wikipedia text imports are possible only with prior offline extraction/conversion and sufficient local storage; large-scale imports have not been tested.
- ARK starter material is short editorial reference material, not full official manuals or professionally reviewed guidance. Imported claims and rights are not verified. Keep paper copies of essential references. For emergencies follow appropriate local authority guidance.
- Knowledge databases (including bookmarks) are device-local and not included in the existing records backup. Keep original packs for reinstalls. Internet permission supports explicit GitHub downloads; reading and searching installed text do not use the network.

## Version 0.3.1 (alpha) — offline navigation
- Open World map and tap the compass icon. Enable GPS and compass to request precise location permission. This uses Android's GPS provider, not an online location service. A cold satellite fix can take time; indoors it may be unavailable. Magnetic compass readings need an appropriate sensor and calibration, and differ from true bearings.
- Save the map centre or a recent satellite fix as a named waypoint (water, shelter, medical, supplies, meeting point or general). Waypoints and the last planned route are saved locally and drawn on the map. Show a waypoint or recent GPS position by centring the map.
- Plan a direct bearing or an offline walking-network route. Direct bearings do not account for obstacles. Network routes require importing an ARK walking graph separately; the displayed route joins snapped network endpoints, not the exact off-network start/end. No live rerouting or voice guidance. Check real access, conditions and safety; the graph is not a guarantee of walkability.
- Create a walking graph on a PC: obtain a small local OSM XML extract (if using PBF, convert with osmium), then run `python3 scripts/build_walking_graph.py area.osm area.graph.json` and import the output in the navigation panel. The experimental graph supports up to 300,000 nodes and 25 MB; it omits some known access restrictions but does not model every crossing, conditional restriction, closure or hazard. OSM-derived data is ODbL and requires attribution.
- GPS altitude is approximate ellipsoid height, not necessarily height above sea level. For local terrain elevation, import uncompressed SRTM-compatible 1° HGT tiles (1201×1201 or 3601×3601 samples) and sample the map centre or GPS. Only imported tiles are available. No elevation contours or profiles yet.
- Sensors stop when leaving the panel or backgrounding the activity. No continuous location tracking or location upload. Waypoints are local and not part of record backups yet.
- Android CI uses compile SDK 36, AGP 8.10.1, Gradle 8.11.1, NDK 28.1.13356709 and minimum Android API 23.

## Version 0.3 (alpha) — world vector map
- Offline world overview from Natural Earth 1:10m data: country boundaries, lakes and cities.
- Pan, pinch zoom, zoom buttons, world reset and offline city search. Geometry is vector-rendered, not a stretched image.
- Import a local **Protomaps v4 MVT PMTiles v3** archive via the World map menu to display detailed roads, buildings, water and places where the archive provides them. One imported archive at a time; the bundled world overview remains available outside its coverage.
- The built-in map is not a street map. Zooming further cannot create detail absent from the source. Full-world detailed archives can be around 120 GB, so check storage first. Regional extracts are practical alternatives.
- Download compatible data before going offline: [Protomaps downloads](https://docs.protomaps.com/basemaps/downloads). Keep a copy outside the app if you intend to uninstall it. File picking may temporarily require additional storage. Map data must be on the device for offline use; source code stays on GitHub.
- Natural Earth is public domain; optional OSM-derived data is ODbL; glyphs are Noto Sans under SIL OFL. Notices are bundled. Satellite imagery and in-app archive downloads are not available.

## Version 0.2 (alpha) — everyday tools
- Offline monthly calendar, dated events and upcoming agenda. No background reminders yet.
- Local document library: import PDFs up to 50 MB and UTF-8 TXT/Markdown up to 1 MB; read, search by filename, export or remove saved copies. Markdown is displayed as plain text; PDFs have page navigation and zoom.
- Scientific calculator: expressions, parentheses, powers, percentage, logarithms, roots, trigonometry, degree/radian modes and session history.
- Stopwatch with laps and countdown timer (while its screen remains open).
- Version 1 record backups migrate to version 2 without dropping existing records. Documents are separate files and must be exported individually before uninstalling.

### Existing tools (0.1)
- Notes: create, edit and delete locally saved text.
- Checklists: add, edit and complete tasks.
- Supplies: quantities, units and optional expiry dates.
- Emergency profile: local contact and medical notes.
- Calculator and unit converter (distance, mass, volume, temperature).
- JSON backup and restore, using the device's file picker.
- Dark dashboard and optional black, low-power appearance (not system battery management).

No network service, account or subscription is required for these tools. The app has no communications, media player, system alarms or launcher yet. These are future milestones, not simulated functionality. Do not rely on an untested alpha for emergencies.

## Android installation
After a successful GitHub Actions run, check **Releases** for an alpha APK and checksum. Alternatively, open the repository's **Actions** tab, choose the latest successful *Build Android APK* run, and download the **ARK-android-alpha** artifact. Extract its ZIP, then install `app-release.apk` on Android. Android may request permission to install from that source. This test build uses Flutter's generated debug signing configuration, so it is not suitable for production distribution or guaranteed in-place upgrades; export a backup before reinstalling.

## Build locally (optional)
Install Flutter 3.32.8, Java 21 and the Android SDK. The workflow generates the platform scaffold reproducibly, overlays the tracked Dart source and runs analysis, tests and a build. To reproduce it: create a temporary Flutter project with `flutter create --platforms=android --org io.github.connormkelly48netizen --project-name ark_survival --no-pub ark_project`, replace that project's `lib`, `test`, `pubspec.yaml` and `analysis_options.yaml` with the repository versions, apply the Android Gradle, SDK, native Kotlin overlay, permission and label configuration from the workflow; copy `knowledge/starter.arkpack` into `assets/knowledge/`, run `python3 /path/to/repository/scripts/prepare_map_assets.py` from the generated project, then prepare the pinned native llama.cpp engine and CMake configuration as shown in the workflow; run `flutter pub get`, `flutter analyze`, `flutter test` and `flutter build apk --release --target-platform android-arm64`.

## Privacy and limitations
Record data is stored in app-local preferences; imported documents are saved in the app’s local documents directory; it is **not encrypted by ARK**. The emergency profile and exported JSON may contain sensitive information. Do not upload backups, credentials, signing keys or private data to this public repository. Cloud auto-backup is disabled in the generated Android manifest. Device transfers may behave differently by OS/device. Export an independent JSON backup and each library file before uninstalling. The records backup does not include library files. A phone still requires electricity; actual emergency plans need non-digital alternatives.

## Roadmap
1. Test on real Android hardware, add secure storage and durable release signing.
2. Everyday tools (calendar, PDF/text reader, scientific calculator, clock) — implemented in 0.2; physical-device verification pending.
3. World vector maps and offline navigation — implemented in 0.3/0.3.1; physical-device verification pending. Offline knowledge packs implemented in 0.4; complete real-device verification pending.
4. Offline knowledge packs implemented in 0.4; local AI with source retrieval in 0.5 (physical-device verification pending).
5. Local AI model selection and diagnostics implemented in 0.5.1; physical-device verification pending.
6. Peer-to-peer communication, reliable backups and Windows support.

MIT licensed. See LICENSE. Dependencies have their own licences.
