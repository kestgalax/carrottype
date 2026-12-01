# CarrotType 0.13.0 (38) — release notes and checksums

Published stable/latest on 2026-12-01 from tag `v0.13.0` (commit `95dbb36`), PR
[#43](https://github.com/kestgalax/carrottype/pull/43). Release:
<https://github.com/kestgalax/carrottype/releases/tag/v0.13.0>. Hashes below match the published
assets; see [release evidence](release-evidence-v0.13.0.md) for the check manifest.

## Artifacts

| File | SHA-256 | Size |
| --- | --- | --- |
| `CarrotType-0.13.0.dmg` | `0bb30084a4010903765d86d205ddf1a046766bf78e253b3e243972f8d91bab06` | 25,594,044 B |
| `CarrotType-0.13.0-38.zip` | `548fff9614a05840d451c8ada3f959cfb5e3cc9629647b9b7e85cf6a3645de63` | 25,740,036 B |
| `appcast.xml` | `9bdc3714892557c7c03543b14dac3f7aff3b170f2d529871db33c0be5dd311c9` | 54,540 B |

## Install

1. Download `CarrotType-0.13.0.dmg`, open it and drag **CarrotType** to **Applications**.
2. First launch is usually blocked by Gatekeeper because this build is self-signed and not
   notarized. Right-click the app → **Open**, then use **System Settings → Privacy & Security →
   Open Anyway** if macOS still blocks it.
3. Grant **Microphone** and **Accessibility**, and download **Parakeet Ultra** in Setup if needed.
   Hy-MT3 is a separate optional model in Models and is never downloaded automatically.

`xattr -dr com.apple.quarantine /Applications/CarrotType.app` can clear quarantine, but some macOS
versions still require the Privacy & Security step.

## Public verification

Published stable/latest 2026-12-01T09:51:19Z. Anonymous downloads from
`https://github.com/kestgalax/carrottype/releases/download/v0.13.0/` returned the exact DMG, ZIP and
appcast lengths and SHA-256 above. The latest appcast reports 0.13.0 (38), points the enclosure to
the versioned ZIP and passes both Sparkle `sign_update --verify` checks. The public DMG passed
`hdiutil verify`; its mounted app reports `app.carrottype.macos`, 0.13.0 (38), and passes
`codesign --verify --deep --strict` with Authority `CarrotType Development`. Full procedure and
limits: [release evidence](release-evidence-v0.13.0.md).
