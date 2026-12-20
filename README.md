# ARK — Survival App

An open-source, offline-first Android toolkit for everyday use and infrastructure outages. Flutter keeps future desktop support possible. Android is the only supported target in this first prototype.

## Version 0.1 (alpha)
- Notes: create, edit and delete locally saved text.
- Checklists: add, edit and complete tasks.
- Supplies: quantities, units and optional expiry dates.
- Emergency profile: local contact and medical notes.
- Calculator and unit converter (distance, mass, volume, temperature).
- JSON backup and restore, using the device's file picker.
- Dark dashboard and optional black, low-power appearance (not system battery management).

No network service, account or subscription is required for these tools. The app has no AI, offline maps, communications, document library, calendar or launcher yet. These are future milestones, not simulated functionality. Do not rely on an untested alpha for emergencies.

## Android installation
After a successful GitHub Actions run, check **Releases** for an alpha APK and checksum. Alternatively, open the repository's **Actions** tab, choose the latest successful *Build Android APK* run, and download the **ARK-android-alpha** artifact. Extract its ZIP, then install `app-release.apk` on Android. Android may request permission to install from that source. This test build uses Flutter's generated debug signing configuration, so it is not suitable for production distribution or guaranteed in-place upgrades; export a backup before reinstalling.

## Build locally (optional)
Install Flutter 3.32.8, Java 17 and the Android SDK. The workflow generates the platform scaffold reproducibly, overlays the tracked Dart source and runs analysis, tests and a build. To reproduce it: create a temporary Flutter project with `flutter create --platforms=android --org io.github.connormkelly48netizen --project-name ark_survival --no-pub ark_project`, replace that project's `lib`, `test`, `pubspec.yaml` and `analysis_options.yaml` with the repository versions, apply the label and backup configuration from the workflow, run `flutter pub get`, `flutter analyze`, `flutter test` and `flutter build apk --release`.

## Privacy and limitations
Data is stored in app-local preferences; it is **not encrypted by ARK**. The emergency profile and exported JSON may contain sensitive information. Do not upload backups, credentials, signing keys or private data to this public repository. Cloud auto-backup is disabled in the generated Android manifest. Device transfers may behave differently by OS/device. Export an independent backup before uninstalling. A phone still requires electricity; actual emergency plans need non-digital alternatives.

## Roadmap
1. Test on real Android hardware, add secure storage and durable release signing.
2. Calendar, document reader, richer calculator, and local data import.
3. Licensed map and knowledge packs.
4. Local AI with searchable verified reference sources.
5. Peer-to-peer communication, reliable backups and Windows support.

MIT licensed. See LICENSE. Dependencies have their own licences.
