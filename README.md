# Galette mobile

Mobile application for [Galette](https://galette.eu), built with [Flutter](https://flutter.dev).

> [!WARNING]
> The application cannot be used yet: it relies on the Galette REST API
> (`/api/v1`, `api` feature flag), which is still under development and not part
> of any Galette release.

On the Galette side, the `api` and `api-oauth2` feature flags have to be on, and the API
enabled: in the security parameters of the preferences, or with
`bin/console galette:api:enable`. While it is disabled, the application keeps the access
and shows the last card received.

Members sign in on their own Galette, in the browser (OAuth 2, `api-oauth2`
feature flag). They stay signed in as long as the application is used online at
least once every 90 days. The last membership card received is kept, encrypted, to be
shown offline; signing out erases it. The application may be locked, from its
settings, with the fingerprint, face or code of the device.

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

Debug builds accept plain `http` addresses, release ones require `https`. To use
a Galette instance served on your computer from an emulator or a USB device,
forward its port, then sign in to `http://127.0.0.1:<port>`:

```
adb reverse tcp:<port> tcp:<port>
```

Before committing:

```
dart format .
flutter analyze
flutter test
```

Each pull request is checked the same way, and provides an Android build to try
(`galette-android-test`, in the artifacts of the workflow run). It is signed with
a temporary key: uninstall the previous one first (see
[Android signing](#android-signing)). The iOS workflow is started by hand, and
provides an unsigned package that has not been tested.

## Android signing

Android only updates an application with a build signed with the same key. Builds
of `main` and of `v*` tags (`galette-android`, in the artifacts of the workflow
run) are signed with the key of the project, when the secrets below exist. Without
them, `main` is signed with a temporary key, and a tag fails. Pull requests, and
builds started by hand on another branch, never have access to the key. On your
computer, a build without a key is signed with the debug one.

The key is generated once; `keytool` asks for its password. Only use ASCII
characters in it: with an accent, the key is created but Gradle answers `keystore
password was incorrect`.

```
keytool -genkeypair -keystore galette.keystore -storetype PKCS12 -alias galette \
  -keyalg RSA -keysize 4096 -validity 10000 -dname "CN=Galette"
```

Keep the file and its password safe, outside the repository, with a backup: if
either is lost, users have to uninstall the application to get the next version.

The workflow needs two secrets in the `release` environment, which only `main` and
`v*` tags can use; the second command asks for the password:

```
base64 < galette.keystore | gh secret set ANDROID_KEYSTORE_BASE64 --env release -R galette/mobile
gh secret set ANDROID_KEYSTORE_PASSWORD --env release -R galette/mobile
```

To sign on your computer, create `android/key.properties`, which is not versioned
(a `\` in the password is written `\\`):

```
storeFile=/path/to/galette.keystore
storePassword=<password>
```

## Releasing

1. Change `version` in `pubspec.yaml`, and `appVersion` in `lib/settings.dart`. The
   number after the `+` goes up by one with each release, pre-releases included:
   Android refuses to go back to a lower one. A pre-release is written `1.0.0-beta.1+1`.
2. Once this is merged, tag `main` with the same version, without the `+` part:
   `git tag v1.0.0`, then `git push origin v1.0.0`. Only administrators can push such a
   tag.
3. The workflow checks the tag, builds and signs the application, then creates a draft
   [release](https://github.com/galette/mobile/releases) with `galette-1.0.0.apk`.
   Try it, read the notes over, and publish the draft.

The APK is for 64-bit ARM devices (`arm64-v8a`).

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
