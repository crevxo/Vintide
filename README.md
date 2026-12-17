# Vintide

Vintide opens Windows apps on a Mac through Wine. Choose an `.exe` and it runs. Each app gets its own files and settings.

This early macOS app supplies a small native interface for adding, opening, and removing Windows apps. Wine handles Windows compatibility underneath.

## Run it

Requirements:

- macOS 14 or later
- Xcode 16 or later

From the project folder:

```sh
swift run Vintide
```

To build a double-clickable app:

```sh
./build-app.sh
open dist/Vintide.app
```

The first time you open an `.exe`, Vintide downloads a pinned Wine build and checks it before installation. If Rosetta is missing on an Apple Silicon Mac, Vintide asks macOS to install it. Vintide also recognizes Wine Stable and common Homebrew installations. Advanced users can choose another `wine` executable in Settings.

## First time opening a Windows app

1. Choose the app's `.exe` with **Add Windows App**, drag it into Vintide, or select one Vintide finds in Downloads or on your Desktop.
2. Click **Open**. Vintide downloads and sets up Wine automatically the first time.
3. On an Apple Silicon Mac, click **Install Rosetta** if macOS asks. It is a one-time Apple component required by the Wine build.

The Windows app opens in its own window. If the `.exe` is an installer, open it once; Vintide finds the installed app and uses that directly next time.

## Updates

Vintide checks the latest GitHub Release when it opens. When a newer version is available, it offers the release page for the app download. The app checks the public `crevxo/Vintide-releases` repository so the source repository can remain private.

Create `crevxo/Vintide-releases` as a public, empty repository. Add a `RELEASES_TOKEN` Actions secret to the private source repository; it must be allowed to create releases in the public releases repository. Pushing a version tag such as `v0.2.0` then builds and attaches `Vintide.app.zip` to that public release.

To include the first-open guide, run `./Tools/make-dmg.sh` on the tagged checkout and attach `dist/Vintide.dmg` to the same release. Use `--no-build` to package an existing release build.

## What works

- Add an `.exe` with the file picker or drag and drop
- Keep a separate Wine prefix for each app
- Pass command-line arguments
- Download and verify its Wine engine on first use
- Detect common Wine installations
- Find recent Windows `.exe` files in Downloads and on the Desktop
- Find the real app after an installer finishes, then open it directly next time
- Turn a Windows app into a Finder- and Spotlight-visible Mac `.app`
- Show launch state and plain errors
- Remove an app without deleting the original `.exe`

## Before a public release

- Bundle and sign a known-good Wine build so setup is one step
- Package Vintide as a notarized `.app`
- Add Windows runtime recipes for common .NET and Visual C++ dependencies
- Detect Intel-only executables and explain Rosetta requirements
- Capture a useful per-app log instead of silencing Wine output
- Add compatibility tests against a published app list

## Icon

The icon is authored in `Supporting/AppIcon.svg`. Run `./make-icon.sh` after editing it; the script renders the vector and rebuilds `AppIcon.png` and `AppIcon.icns`.

## Installer Hand-off

Open an installer once. When it exits, Vintide compares the app's Windows files before and after installation, filters out uninstallers and helpers, and finds the main executable. The library entry points to that executable from then on, while keeping the original installer path to prevent duplicates.

## Make Mac App

Click **Make Mac App** to create a launcher in `~/Applications/Vintide Apps`. The launcher appears in Finder and Spotlight, opens through Vintide, and can be dragged to the Dock.

Wine is licensed under LGPL-2.1-or-later. A distributed build must ship the required license notices and preserve the rights that license grants. Vintide's own license has not been chosen yet.
