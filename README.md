# Galette mobile

Mobile application for [Galette](https://galette.eu), built with [Flutter](https://flutter.dev).

> [!WARNING]
> The application cannot be used yet: it relies on the Galette REST API
> (`/api/v1`, `api` feature flag), which is still under development and not part
> of any Galette release.

## Requirements

- Flutter 3.50 or later (stable channel)
- Android SDK: platform 36, build-tools 36.0.0, NDK 28.2.13676358
- JDK 17 or later
- macOS and Xcode, for iOS builds only

Run `flutter doctor` to check your setup.

## Development

```
flutter pub get
flutter run
```

Before committing:

```
dart format .
flutter analyze
flutter test
```

Each pull request is checked the same way, and provides an Android build to try
(`galette-android-test`, in the artifacts of the workflow run). It is signed with
a temporary key: uninstall the previous one first. The iOS workflow is started by
hand, and provides an unsigned package that has not been tested.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md), and [SECURITY.md](SECURITY.md) to report
a vulnerability.

## License

Copyright (c) 2026 Johan Cwiklinski

Galette mobile is free software, released under the GNU General Public License,
version 3 or (at your option) any later version (see [LICENSE](LICENSE)), with
an [additional permission](LICENSE-EXCEPTION.md) to distribute it through
application stores. Contributions are accepted under the same terms.

The logo comes from the [Galette project](https://galette.eu) (GPL version 3), and
the PT Sans font is under the [SIL Open Font License](assets/fonts/OFL.txt).
