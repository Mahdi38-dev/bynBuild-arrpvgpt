# ARROWVERSE — Flutter Android source

## Build APK with GitHub Actions
1. Create an empty GitHub repository.
2. Upload the contents of this folder to the repository root.
3. Push to any branch, or open Actions and run **Build ARROWVERSE APK** manually.
4. Download the `arrowverse-release-apk` artifact from the completed workflow.

The workflow generates Android platform files using `flutter create --platforms=android .`, removes the template `test` folder, adds INTERNET permission, and builds a release APK.

## Notes
- Flutter/Dart source is in `lib/main.dart`.
- Progress and hint balance are saved locally with shared_preferences.
- No API keys, external image assets, signing keys, or manually supplied platform files are required.
- This is an offline playable first release. Sound toggle currently controls the UI preference; audio cues are not yet implemented.
- The level generator creates guaranteed-safe boards by constructing a removal order. It is a prototype generator and should be play-tested/tuned before commercial release.
