# Snapmark

Capture screenshots, mark them up, or copy text straight from the screen. Snapmark runs on Apple silicon Macs with macOS 13 or later.

**[Download the latest release](https://github.com/nickcheek/Snapmark/releases/latest)**

Open the DMG and drag Snapmark into Applications. Grant Screen Recording access when prompted, then quit and reopen Snapmark.

## Updates

Snapmark checks GitHub Releases at startup and every 15 minutes while running. When a new version is available, it downloads the DMG in the background and verifies the SHA-256 checksum, developer signature, and Gatekeeper assessment. Choose **Install and Restart** to update or **Later** to dismiss that version for this session. You can also choose **Check for Updates…** from the Snapmark menu or the menu bar icon.

Screenshots and recognized text stay on your Mac. Update checks only request release information and files from GitHub.

## How it works

- Use **Screen Snap** for a crosshair capture, or its menu for a window or fullscreen capture. **Command-N** starts a crosshair capture.
- Press **Command-Shift-2** or choose **Copy Text from Screen…** and drag over text. Snapmark uses Apple Vision locally and copies plain text without opening a draft. Escape cancels. Wait for “Text copied to clipboard” before pasting. If no text is found, your clipboard stays unchanged. If Grab2Text owns the shortcut, quit it before starting Snapmark.
- Choose **Snapmark → Keyboard Shortcuts…** to bind global keys for crosshair, window, fullscreen, and text captures. The bindings work while Snapmark is running in the background, even after its windows close. If macOS or another app already uses a shortcut, Snapmark asks you to choose another.
- Each screenshot opens a new window. Any captures already open remain open, with their edits saved automatically; there is no discard prompt before taking another screenshot.
- The left rail contains arrow, text, shape, pen, stamp, pixelate, redact, and crop tools. Drag with **Redact** to cover an area with an opaque black box. Redactions are flattened into copied and exported images. Shape, pen, stamp, color, and size choices open from the rail.
- Press **Command-Shift-C** to copy the current image. Choose PNG, JPEG, or TIFF in the bottom bar. Export with the top-right button or drag the **Drag image** pill into Finder or another app.
- Captures and their editable marks are stored locally in `~/Library/Application Support/Snapmark/Drafts`. **Recent Captures** keeps the 10 newest editable drafts; older drafts are removed unless still open. Exported files remain where you saved them. The trash button moves the current capture to Finder Trash.
- Snapmark opens to a welcome canvas when it starts. Closing or trashing the last snap leaves Snapmark running in the menu bar without opening another window. Click the Dock icon or choose **Open Snapmark** from the menu bar to bring the welcome window back.
- Editable drafts retain their original images; share the exported image when you need the redaction to be final.
- The export handle is part of its document window, so closing that window closes the handle too.

## Build from source

With Xcode installed in Applications, run `SNAPMARK_SIGNING_IDENTITY=- ./build.sh` for a local ad hoc build. Open `build/Snapmark.app`. Use a consistent signing identity to help preserve Screen Recording permissions between builds.

## Publish a release

1. In `AppBundle/Info.plist`, bump `CFBundleShortVersionString` (major.minor.patch) and increment `CFBundleVersion`. Commit and push the release on main.
2. Set `NOTARY_PROFILE` to your notarytool Keychain profile and `SNAPMARK_SIGNING_IDENTITY` to the Developer ID Application certificate fingerprint. Run `./package-macos.sh`. Wait for Apple acceptance, stapling and Gatekeeper verification.
3. Publish the matching tag and both files together. Keep the tag and file naming conventions below so installed copies can find the release.

```sh
version=$(plutil -extract CFBundleShortVersionString raw AppBundle/Info.plist)
gh release create "v$version" --target "$(git rev-parse HEAD)" --title "Snapmark $version" --generate-notes \
  "dist/Snapmark-$version.dmg" "dist/Snapmark-$version.dmg.sha256"
```

The updater accepts the Snapmark bundle identifier and the original Apple developer team only. Forks distributing separate builds should change the repository, team and bundle identifier in the updater and app configuration.
