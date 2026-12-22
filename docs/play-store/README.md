# Releasing to Google Play

The listing text is in [`listing.md`](listing.md), the images are in
[`graphics/`](graphics/) and the privacy policy is
[`privacy-policy.html`](privacy-policy.html).

## Before the first upload

- [ ] Get a commercial licence for the handbook's text and images from the
      King's Printer: Copyright@ontario.ca, 416-326-5153. See
      [Ontario's copyright page](https://www.ontario.ca/page/copyright-information).
- [ ] Have a driving instructor check every question and explanation.
- [ ] Fill in the contact email and date in `privacy-policy.html`, then put it
      at a public address.
- [ ] Open a Play Console account. An organization account needs a D-U-N-S
      number. A new personal account must first run a closed test with 12
      testers for 14 days in a row.

The app ID, `ca.eaststardriving.g1`, can't be changed after the first upload.

## Create the upload key (once)

From `eaststarg1_frontend/android`:

```
keytool -genkeypair -v -keystore app/upload-keystore.jks -storetype PKCS12 -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Then create `key.properties` in the same folder:

```
storeFile=upload-keystore.jks
storePassword=YOUR_PASSWORD
keyAlias=upload
keyPassword=YOUR_PASSWORD
```

Git ignores both files. Back them up somewhere safe outside the repo.

## Build

From `eaststarg1_frontend`:

```
flutter test
flutter run --release
flutter build appbundle --release
```

Try the release build on a real phone before uploading. The file to upload is
`build/app/outputs/bundle/release/app-release.aab`. Without `key.properties`,
the bundle build stops with an error.

For each later upload, raise the number after `+` in `pubspec.yaml`.

## Play Console answers

These are for a build without the AI Coach.

| Form | Answer |
|---|---|
| App or game, price | App, free (can't be made paid later) |
| App access | All functionality available without special access |
| Ads | No |
| Data safety | No data collected or shared |
| Target audience | 16 and over |
| Government apps | Not developed by or for a government |
| Financial features, health | None |
| Countries | Canada |

Upload to **Internal testing** first, install from the Play link and check it,
then go to production (or to the closed test, for a personal account).

## The AI Coach

Release builds leave the coach out unless you pass its address:

```
flutter build appbundle --release --dart-define=AI_COACH_URL=https://your-server
```

It also needs the internet permission, which release builds don't have: add it
to `android/app/src/main/AndroidManifest.xml`.

Before doing that, host the server over HTTPS with access control and rate
limits, limit request and history sizes, restrict which websites can call it,
add a way to report answers inside the app, and update the privacy
policy and the Data safety form: messages go to the server and to Google Gemini.
