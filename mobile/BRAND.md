# TripThrd look and feel

One source for each thing. Change the source, not the copies.

| Thing | Source | Used by |
| --- | --- | --- |
| Colors, type scale, component styles | `lib/utils/app_theme.dart` | Every screen |
| Fonts (Playfair Display, DM Sans) | `assets/fonts/`, listed in `pubspec.yaml` | The theme |
| Logo, app icons, splash art | `tool/generate_brand_assets.py` | Android, iOS, web, `TripThreadLogo` |
| Splash background | `AppTheme.ink` / `darkBackground` | `values*/colors.xml`, `LaunchScreen.storyboard`, `SplashScreen` |

## Rules for new UI

- Text styles come from `Theme.of(context).textTheme`. Name a family only through `AppTheme.displayFont` or `AppTheme.bodyFont`.
- Colors come from `Theme.of(context).colorScheme` or `AppTheme`. White and black are fine over photos. Map pins stay red, green and blue.
- Buttons, inputs, cards, chips, dialogs and sheets are styled by the theme. Do not restyle them per screen.
- Show the logo with `TripThreadLogo`.
- Draw art as vectors. Do not commit a resized PNG of the logo.
- Check light and dark mode.

## Changing the logo or icon

The logo's blue-to-teal gradient is its own and does not follow `AppTheme.accent`. Edit the geometry or colors in the generator, run `python3 tool/generate_brand_assets.py`, and commit what it writes.

## Before a release

1. `flutter test test/utils/brand_consistency_test.dart test/utils/warm_theme_test.dart`
2. Raise the build number in `pubspec.yaml`.
3. `./scripts/distribute_apk.sh`
4. Install over the previous release on a real phone and look at the icon, splash, login and home.

## Signing

Tester APKs currently sign with the debug key, matching 1.0.0+6. Before a store release, restore signing from `android/key.properties`. Neither the keystore nor `key.properties` belongs in git. Google sign-in and app links need that key's SHA-1 (Google Cloud console) and SHA-256 (`public/.well-known/assetlinks.json`).
