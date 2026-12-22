# Releasing an Android update

How to put a new version of the Godview Android app on Google Play, from any
Mac. No secrets live in this file; the two private files you need are listed
under [Private files](#private-files).

## What the app is

- A **Capacitor** app: the React website (`frontend/`) packaged inside an
  Android project (`frontend/android/`).
- Package name **`in.godview.app`** (permanent).
- **Live on Google Play (production)** since 14 Dec 2026, India only.
- The website's screens are **copied into the app when it's built**. A change
  to godview.in reaches the app only after a new build is uploaded to Play.
- Play App Signing is on: Google holds the app signing key; we sign uploads
  with our own **upload key**.

There's no waiting period any more. The 12-testers × 14-days closed test was
a one-time step to unlock production. Updates can go out any time; Google
reviews them, usually within a few hours to 1–2 days.

## Release history

Update this table with every upload. The next upload must use the next
version code.

| Version code | Version name | Date | Where | Notes |
|---|---|---|---|---|
| 1 | 1.0 | 17 Nov 2026 | Internal testing | First build |
| 2 | 1.1 | 20 Nov 2026 | Closed testing | Privacy and delete-account pages |
| 3 | 1.2 | 14 Dec 2026 | **Production** | First public release |
| 4 | 1.3 | 14 Dec 2026 (built) | Never uploaded | Godview app icon and loading screen (were Capacitor's); replaced by code 5 |
| 5 | 1.3 | 22 Dec 2026 | Production | Built from master ef08d34: UPI fee payments, new Home cards, receptionist role, parent portal, school colours |
| 6 | 2.0 | 22 Dec 2026 | **Production** | **Flutter app** (`mobile/`) replaces the Capacitor app; same package and upload key. Transport, admissions, fee setup, certificates, staff management and Excel reports are on godview.in only for now |
| **7** | | | | **← next** (Capacitor or Flutter) |

## Private files

These are **not on GitHub** and must never be. Keep a backup (pen drive or a
password manager), not on WhatsApp or email.

| File | What it is | Where it lives on the Mac |
|---|---|---|
| `godview-upload.jks` | The **upload key**. Play rejects any update not signed with it. | `~/godview-signing/` |
| `keystore.properties` | The key's file path, alias and passwords | `~/godview-signing/`, linked into `frontend/android/` |
| `frontend/.env` | Supabase URL and public key for the build (see `frontend/.env.example`) | in the repo folder (git ignores it) |

`keystore.properties` looks like this (values are private):

```properties
storeFile=/Users/<you>/godview-signing/godview-upload.jks
storePassword=…
keyAlias=…
keyPassword=…
```

`storeFile` is a **full path**. On a new Mac, change it to that Mac's path.

**Upload key lost?** It can be replaced: Play Console → **Test and release →
Setup → App integrity → App signing → Request upload key reset**. Google
takes a few days, so keep the backup.

## Setting up a new Mac (once)

1. **Install:**
   - [Node.js](https://nodejs.org) (LTS) and git
   - [Android Studio](https://developer.android.com/studio). It brings
     Java (JDK 21) and the Android SDK. Open it once and let it finish
     downloading the SDK.
2. **Get the code:**
   ```sh
   git clone https://github.com/tridevtaa/GodView.git
   cd GodView/frontend
   npm install
   ```
3. **Copy the private files** from the backup:
   - the `godview-signing` folder to your home folder (`~/godview-signing/`)
   - `.env` to `GodView/frontend/.env`
4. **Link the signing settings** and fix the path inside:
   ```sh
   ln -s ~/godview-signing/keystore.properties android/keystore.properties
   ```
   Then edit `~/godview-signing/keystore.properties` so `storeFile` points
   at `~/godview-signing/godview-upload.jks` written out in full (e.g.
   `/Users/<you>/godview-signing/godview-upload.jks`).
5. **Tell the build where Java and the SDK are** (add to `~/.zshrc` to keep):
   ```sh
   export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
   export ANDROID_HOME="$HOME/Library/Android/sdk"
   ```
   If Java is installed somewhere else, point `JAVA_HOME` there instead.
   (The original Mac uses `~/.local/jdk/jdk-21.0.13+9/Contents/Home`.)

## Releasing an update

### 1. Get the latest code

```sh
cd GodView
git checkout master
git pull
```

### 2. Bump the version

In `frontend/android/app/build.gradle`:

```gradle
versionCode 4        // +1 from the last upload (see Release history)
versionName "1.3"    // what users see
```

`versionCode` must be higher than every earlier upload, even ones that only
went to testing. Commit this change (on a branch, then merge, like any other).

### 3. Build

```sh
cd frontend
npm install                 # only if package.json changed
npm run build               # the website, into dist/
npx cap sync android        # copies dist/ into the Android project
cd android
sh gradlew bundleRelease    # the signed release bundle
```

The file is `frontend/android/app/build/outputs/bundle/release/app-release.aab`.
Copy it somewhere with a clear name, e.g. `~/Desktop/godview-v4-1.3.aab`.

**Check it's signed** (should print `jar verified.`):

```sh
"$JAVA_HOME/bin/jarsigner" -verify app/build/outputs/bundle/release/app-release.aab
```

If the build isn't signed, `keystore.properties` wasn't found or its path is
wrong (step 4 of the setup).

### 4. Upload to Play

1. [Play Console](https://play.google.com/console) → Godview → **Test and
   release → Production → Create new release**.
2. **Upload** the `.aab`. Check the version shows as e.g. **4 (1.3)**.
3. **Release name:** the version name, e.g. `1.3`.
4. **Release notes:** one or two plain sentences of what's new:
   ```
   <en-US>
   What changed, in plain words.
   </en-US>
   ```
5. **Next.** Two warnings are normal and safe to ignore:
   - "no deobfuscation file" (the code isn't minified)
   - "native code … debug symbols" (from Android's own libraries)

   Red **errors** must be fixed before going on.
6. **Save → Publishing overview → Send changes for review.** Managed
   publishing is off, so the update goes live by itself once Google approves.
7. Add the new row to [Release history](#release-history) and commit it.

## The Flutter app (`mobile/`)

Since 2.0 (code 6, 22 Dec 2026) the Play app is the Flutter app, under the
same package name. The Capacitor app (`frontend/android/`) is no longer
uploaded; an upload of it now would replace the Flutter app for everyone.
Version codes carry on from the table above.

1. Link the upload key once: `ln -s ~/godview-signing/keystore.properties mobile/android/key.properties`
   (git ignores it; without it the build is signed with debug keys and Play rejects it).
2. Set `version:` in `mobile/pubspec.yaml`, e.g. `2.0.0+6` (name + code).
3. `cd mobile && flutter build appbundle --release --dart-define-from-file=env.json`
4. Upload `mobile/build/app/outputs/bundle/release/app-release.aab` to
   **Test and release → Production** (steps as in [Upload to Play](#4-upload-to-play)).

## Testing a build before release (optional)

To try a version with testers first, upload it to **Testing → Closed testing
(Alpha)** instead, then later **Promote release → Production** from there.
Testers in that track see the app as "Godview (Beta)"; everyone else sees
"Godview".

## Play Console access for someone else

Don't share the Google account password. Play Console → **Users and
permissions → Invite new users**, and give them only **Releases** permissions.

## Still to do

- **Trader status** (banner in Play Console), due by **Feb 2027**. Godview
  is a business, so declare as a trader; the contact details become public,
  so use a business email.
