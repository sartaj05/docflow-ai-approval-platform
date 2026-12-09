# Mobile deep-link association

DocFlow routes approval links such as `/requests/42` and
`/requests/42/documents` into the Flutter application. The Android manifest
uses the `deepLinkHost` Gradle property and defaults to `app.example.com` so
local builds remain reproducible.

## Android App Links

Build a release with the production host:

```powershell
flutter build appbundle --release --android-project-args="-PdeepLinkHost=approvals.example.com"
```

Publish `deploy/deeplinks/assetlinks.json.example` as
`https://approvals.example.com/.well-known/assetlinks.json` after replacing
the certificate fingerprint with the SHA-256 fingerprint of the signing
certificate. The package name must remain `com.docflow.docflow_flutter`.

## iOS Universal Links

This repository does not currently contain an `ios/` Flutter runner. When the
iOS runner is generated, add the Associated Domains capability with:

```text
applinks:approvals.example.com
```

Publish `deploy/deeplinks/apple-app-site-association.example.json` as
`https://approvals.example.com/.well-known/apple-app-site-association` after
replacing `REPLACE_WITH_TEAM_ID` with the Apple development team ID. Serve it
without a file extension, over HTTPS, with `application/json` content type.

The Flutter route parser is platform-neutral, so Android intents and iOS
universal-link callbacks reach the same request and document screens.
