# CarrotType 0.14.0 (39) — release notes and checksums

Published stable/latest on 2026-12-01 from tag `v0.14.0` (commit `4cb4723`), release PR
[#45](https://github.com/kestgalax/carrottype/pull/45) and feature PR
[#44](https://github.com/kestgalax/carrottype/pull/44). Release:
<https://github.com/kestgalax/carrottype/releases/tag/v0.14.0>. Hashes below match the published
assets; see [release evidence](release-evidence-v0.14.0.md) for the check manifest.

## What’s new

- **Numbers as digits.** An optional exact rule under Settings → Dictation → Formatting rules turns
  spoken cardinals into digits: «двадцать один» → `21`, and a version dictated with an explicit
  `точка` / `dot` / `point` becomes `4.20` or `4.20.0.59.1`. It works in Off, Light and model
  formatting, applies from the next dictation, and is **off by default**.
- **Predictable number boundaries.** Adjacent numbers without a spoken dot stay separate (`два три`
  → `2 3`), code, links and email addresses stay protected, and the rule does not guess times,
  currency, dates or ordinals. Commas, newlines and sentence breaks end a number; soft commas around
  the dot marker are accepted only when they join one explicit version component.

## Artifacts

| File | SHA-256 | Size |
| --- | --- | --- |
| `CarrotType-0.14.0.dmg` | `e12a5800eb9238fdd5f0f56cd59094862d7037e54deaf3bb4336aa9caba8fd4c` | 26,161,967 B |
| `CarrotType-0.14.0-39.zip` | `1b2fc3a60f9345822b9173f4063b8e13de76c5e372d601eb5ae37fb505fdcb4f` | 25,750,102 B |
| `appcast.xml` | `e26f09b55d57310655d4f4fff41a61224b7e06d1141a83d13c5019996a02cda6` | 57,663 B |

## Install

1. Download `CarrotType-0.14.0.dmg`, open it and drag **CarrotType** to **Applications**.
2. First launch is usually blocked by Gatekeeper because this build is self-signed and not
   notarized. Right-click the app → **Open**, then use **System Settings → Privacy & Security →
   Open Anyway** if macOS still blocks it.
3. Grant **Microphone** and **Accessibility**, and download **Parakeet Ultra** in Setup if needed.

`xattr -dr com.apple.quarantine /Applications/CarrotType.app` can clear quarantine, but some macOS
versions still require the Privacy & Security step.

## Public verification

Published stable/latest 2026-12-01T19:18:01Z. Anonymous downloads from
`https://github.com/kestgalax/carrottype/releases/download/v0.14.0/` returned the exact DMG, ZIP and
appcast lengths and SHA-256 above. The latest appcast reports 0.14.0 (39), points the enclosure to
the versioned ZIP and passes both Sparkle `sign_update --verify` checks. The public DMG passed
`hdiutil verify`; its mounted app reports `app.carrottype.macos`, 0.14.0 (39), and passes
`codesign --verify --deep --strict` with Authority `CarrotType Development`. Full procedure and
limits: [release evidence](release-evidence-v0.14.0.md). This build is self-signed and not
notarized; interactive GUI, microphone, Accessibility and macOS 14 checks are not claimed by
automation.
