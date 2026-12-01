# Release Evidence Manifest — CarrotType 0.14.0 (39)

- Version or change: 0.14.0 (39), opt-in exact dictation rule “Numbers as digits”.
- Product source: `main` via PR [#44](https://github.com/kestgalax/carrottype/pull/44), merge commit
  `e1d222d435878c92d200b14c498ced405594d1b1`; feature commits `96a6de4`, `544ebac`, `2b4b609`,
  `1786436`, `8932929`. Release metadata commit is recorded after the release branch is merged.
- Release branch/PR: `kestgalax/release-0.14.0`; tag and public release are recorded after publication.
- Date and timezone: 2026-12-01, Europe/Moscow.
- Environment: macOS 27.2.1 (26B131), Apple M1 Pro arm64, Xcode 27.2 (27B52), local self-signed
  identity `CarrotType Development`.
- Owner/review: release handoff from Archi under the owner’s release order for item 18. The
  numbersAsDigits contract and prior Tester/Reviewer fixes were accepted before merge.
- Limits: automated build/artifact/helper evidence only. Interactive GUI, microphone, TCC,
  capsule, real model download and manual acceptance are not claimed.

| Check ID | Profile | Procedure | Source | Environment | Result | Artifact | Scenario | Limits |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| release-notes | pure-logic | `bash scripts/verify-release-notes.sh` | release tree | local arm64 | pass | check log | Version/build, RU/EN notes, contiguous history 38…27 and safe fallbacks | Not visual What’s New inspection |
| numbers-contract | pure-logic | `bash scripts/verify-formatting-rules.sh` | release tree | local arm64 | pass | `/tmp/ct-checks-0.14.0/formatting-rules.log` | Parser, separators, pipeline, protected prose, idempotence, late pass | Logic/compile checks only |
| release-build | release-distribution | `CLEAN=1 SIGN_IDENTITY="CarrotType Development" ./macos/scripts/build-release-dmg.sh` | release tree | Xcode 27.2, arm64 Release | build pass; Finder layout blocked `-1743` | `/tmp/ct-release-build-0.14.0.log` | Clean Release compile, embed, inside-out signing | Finder appearance came from the documented template fallback |
| dmg-template | release-distribution | Verify published 0.13.0 DMG SHA-256 `0bb30084…bab06`, convert to UDRW, replace only `CarrotType.app` with `ditto`, keep `.DS_Store`/background/Applications link, detach, convert UDZO, `hdiutil verify` | `0.13.0` public DMG | local arm64 | pass | DMG log; hashes unchanged `16824995…ed84`, `80495495…d64c` | Installer layout/background preserved | Not a Finder automation success |
| app-identity | model-trust-security | `PlistBuddy` on mounted final DMG app | final DMG | local arm64 | pass | `0.14.0`, build `39`, `app.carrottype.macos`, stable feed, committed Sparkle public key | Exactly one production identity | Does not prove install on a clean Mac |
| code-sign | model-trust-security | `codesign --verify --deep --strict`; `codesign -d --verbose=2` | final DMG and ZIP app | local arm64 | pass | Authority `CarrotType Development`; host/helper/Sparkle validated | Nested host, helper, Sparkle and MLX resources | Self-signed, not notarized (ADR-011) |
| package-content | release-distribution | Mount final DMG; check helper, `mlx-swift_Cmlx.bundle`, no `.safetensors`/`.gguf` weights | final DMG | local arm64 | pass | mounted inspection | Expected helper and shader bundle; no bundled model weights | Does not enumerate every packaged file |
| appcast-local | model-trust-security | `prepare-update.py --previous-build 38`; `sign_update --verify` feed and archive; compare app/build, enclosure URL/length and public key | final signed app | Sparkle 2.10.1, Keychain account `app.carrottype.macos.updates` | pass | `dist/updates-0.14.0/` | Signed RU/EN appcast with current + history 38…27; one ARM64 stable item | Draft/public endpoint not yet checked at preparation |
| artifact-hashes | release-distribution | `shasum -a 256` | local artifacts | local arm64 | pass | DMG `e12a5800…8fd4c` (26,161,967 B); ZIP `1b2fc3a6…cb4f` (25,750,102 B); appcast `e26f09b5…cda6` (57,663 B) | Byte-level release identity | Hashes are only meaningful for these files |
| draft-gate | model-trust-security | `verify-update-release.py --tag v0.14.0 --previous-build 38` | draft release | authenticated gh | pending | `dist/verify-draft-0.14.0.log` | Downloaded draft DMG/ZIP/appcast match local bytes | Must pass before publication |
| public-gate | model-trust-security | `verify-update-release.py --tag v0.14.0 --previous-build 38 --published` plus anonymous fetches | published stable release | public HTTPS | pending | `dist/verify-published-0.14.0.log` | Latest stable endpoint, public archive, digest and update signature | Does not replace interactive app testing |

## Release artifacts

| Artifact | Local path | SHA-256 | Bytes |
| --- | --- | --- | --- |
| DMG | `dist/CarrotType-0.14.0.dmg` | `e12a5800eb9238fdd5f0f56cd59094862d7037e54deaf3bb4336aa9caba8fd4c` | 26,161,967 |
| Signed ZIP | `dist/updates-0.14.0/CarrotType-0.14.0-39.zip` | `1b2fc3a60f9345822b9173f4063b8e13de76c5e372d601eb5ae37fb505fdcb4f` | 25,750,102 |
| Appcast | `dist/updates-0.14.0/appcast.xml` | `e26f09b55d57310655d4f4fff41a61224b7e06d1141a83d13c5019996a02cda6` | 57,663 |

The `CarrotType Test` / `app.carrottype.macos.manual-test` archive is not a release asset. Only DMG, signed ZIP and `appcast.xml` are uploaded.

## Publication

Pending. Record tag, merged metadata commit, release URL, publication time, asset bytes and the
`--published` result here after the stable release is live.
