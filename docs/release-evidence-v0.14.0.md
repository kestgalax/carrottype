# Release Evidence Manifest — CarrotType 0.14.0 (39)

- Version or change: 0.14.0 (39), opt-in exact dictation rule “Numbers as digits”.
- Product source: `main` via PR [#44](https://github.com/kestgalax/carrottype/pull/44), merge commit
  `e1d222d435878c92d200b14c498ced405594d1b1`; feature commits `96a6de4`, `544ebac`, `2b4b609`,
  `1786436`, `8932929`. Release metadata commit `6e3cf15`; final tested/tagged source `4cb4723` /
  annotated tag `v0.14.0`.
- Release branch/PR: `kestgalax/release-0.14.0`, PR
  [#45](https://github.com/kestgalax/carrottype/pull/45), merged as `4cb4723`; published
  <https://github.com/kestgalax/carrottype/releases/tag/v0.14.0>.
- Date and timezone: 2026-12-01, Europe/Moscow; published 2026-12-01T19:18:01Z (22:18 Moscow).
- Environment: macOS 27.2.1 (26B131), Apple M1 Pro arm64, Xcode 27.2 (27B52), local self-signed
  identity `CarrotType Development`.
- Owner/review: release handoff from Archi under the owner’s release order for item 18. The
  numbersAsDigits contract and prior Tester/Reviewer fixes were accepted before merge.
- Limits: automated build/artifact/helper evidence only. Interactive GUI, microphone, TCC,
  capsule, real model download and manual acceptance are not claimed.

| Check ID | Profile | Procedure | Source | Environment | Result | Artifact | Scenario | Limits |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| release-notes | pure-logic | `bash scripts/verify-release-notes.sh` | release tree | local arm64 | pass | check log | Version/build, RU/EN notes, contiguous history 38…27 and safe fallbacks | Not visual What’s New inspection |
| numbers-contract | pure-logic | `bash scripts/verify-formatting-rules.sh` and `swiftc -O` optimized run | release tree | local arm64 | pass | `/tmp/ct-checks-0.14.0/formatting-rules.log`, `formatting-rules-optimized.log` | Parser, separators, pipeline, protected prose, idempotence, late pass | Logic/compile checks only; one harmless `cursor` warning in the shipped source |
| release-build | release-distribution | `CLEAN=1 SIGN_IDENTITY="CarrotType Development" ./macos/scripts/build-release-dmg.sh` | release tree | Xcode 27.2, arm64 Release | build pass; Finder layout blocked `-1743` | `/tmp/ct-release-build-0.14.0.log` | Clean Release compile, embed, inside-out signing | Finder appearance came from the documented template fallback |
| dmg-template | release-distribution | Verify published 0.13.0 DMG SHA-256 `0bb30084…bab06`, convert to UDRW, replace only `CarrotType.app` with `ditto`, keep `.DS_Store`/background/Applications link, detach, convert UDZO, `hdiutil verify` | `0.13.0` public DMG | local arm64 | pass | DMG log; hashes unchanged `16824995…ed84`, `80495495…d64c` | Installer layout/background preserved | Not a Finder automation success |
| app-identity | model-trust-security | `PlistBuddy` on mounted final DMG app | final DMG | local arm64 | pass | `0.14.0`, build `39`, `app.carrottype.macos`, stable feed, committed Sparkle public key | Exactly one production identity | Does not prove install on a clean Mac |
| code-sign | model-trust-security | `codesign --verify --deep --strict`; `codesign -d --verbose=2` | final DMG and ZIP app | local arm64 | pass | Authority `CarrotType Development`; host/helper/Sparkle validated | Nested host, helper, Sparkle and MLX resources | Self-signed, not notarized (ADR-011) |
| package-content | release-distribution | Mount final DMG; check helper, `mlx-swift_Cmlx.bundle`, no `.safetensors`/`.gguf` weights | final DMG | local arm64 | pass | mounted inspection | Expected helper and shader bundle; no bundled model weights | Does not enumerate every packaged file |
| bundled-ui-strings | release-distribution | Inspect compiled `en/ru.lproj/Localizable.strings` and bundled release notes | final signed app | local arm64 | pass | `Numbers as digits`, `Числа цифрами`, current + history notes | New rule strings are compiled into the production bundle in RU/EN | Existence is not a rendered-UI check |
| release-launch-smoke | native-ui | Launch the signed Release binary with an isolated `HOME`/`CFFIXED_USER_HOME`, wait 6 s, confirm the process stays alive, stop it | final signed app | local arm64 | pass | `/tmp/ct-launch-0.14.0.log` | Release accepts production identity and starts without profile rejection | No Settings interaction, TCC, mic or capsule check |
| appcast-local | model-trust-security | `prepare-update.py --previous-build 38`; `sign_update --verify` feed and archive; compare app/build, enclosure URL/length and public key | final signed app | Sparkle 2.10.1, Keychain account `app.carrottype.macos.updates` | pass | `dist/updates-0.14.0/` | Signed RU/EN appcast with current + history 38…27; one ARM64 stable item | Draft/public endpoint checked separately below |
| artifact-hashes | release-distribution | `shasum -a 256` | local artifacts | local arm64 | pass | DMG `e12a5800…8fd4c` (26,161,967 B); ZIP `1b2fc3a6…cb4f` (25,750,102 B); appcast `e26f09b5…cda6` (57,663 B) | Byte-level release identity | Hashes are only meaningful for these files |
| hosted-ci | release-distribution | GitHub Actions `macOS checks` on release PR head `6e3cf15` ([46721460853](https://github.com/kestgalax/carrottype/actions/runs/46721460853)) and merge commit `4cb4723` ([46724513726](https://github.com/kestgalax/carrottype/actions/runs/46724513726)) | PR/main source | GitHub `xcode-27` | pass | both runs green | Hosted regressions, toolchain, Debug arm64, formatting app checks and Hy-MT3 checks | Private hosted AIDOS skipped; no governance success claimed |
| draft-gate | model-trust-security | `verify-update-release.py --tag v0.14.0 --previous-build 38` | draft release | authenticated gh | pass | `dist/verify-draft-0.14.0.log` | Downloaded draft DMG/ZIP/appcast match local bytes; signatures, identity, version, lengths and URLs valid | Must pass before publication |
| public-gate | model-trust-security | `verify-update-release.py --tag v0.14.0 --previous-build 38 --published` plus anonymous DMG/ZIP/appcast fetch and signatures | published stable release | public HTTPS | pass | `dist/verify-published-0.14.0.log`; public hashes match the table below | Latest stable endpoint, public archive, digest and update signature | Does not replace interactive app testing |

## Release artifacts

| Artifact | Local path | SHA-256 | Bytes |
| --- | --- | --- | --- |
| DMG | `dist/CarrotType-0.14.0.dmg` | `e12a5800eb9238fdd5f0f56cd59094862d7037e54deaf3bb4336aa9caba8fd4c` | 26,161,967 |
| Signed ZIP | `dist/updates-0.14.0/CarrotType-0.14.0-39.zip` | `1b2fc3a60f9345822b9173f4063b8e13de76c5e372d601eb5ae37fb505fdcb4f` | 25,750,102 |
| Appcast | `dist/updates-0.14.0/appcast.xml` | `e26f09b55d57310655d4f4fff41a61224b7e06d1141a83d13c5019996a02cda6` | 57,663 |

The `CarrotType Test` / `app.carrottype.macos.manual-test` archive is not a release asset. Only DMG, signed ZIP and `appcast.xml` are uploaded.

## Publication

- Tag: annotated `v0.14.0`, commit `4cb4723`; PR
  [#45](https://github.com/kestgalax/carrottype/pull/45) merged as `4cb4723`.
- Release: <https://github.com/kestgalax/carrottype/releases/tag/v0.14.0>, stable/latest,
  published 2026-12-01T19:18:01Z, not a draft and not a prerelease.
- Assets: DMG, signed ZIP and `appcast.xml` only. No `CarrotType Test` archive and no demo asset.
- Direct public downloads:
  - <https://github.com/kestgalax/carrottype/releases/download/v0.14.0/CarrotType-0.14.0.dmg>
  - <https://github.com/kestgalax/carrottype/releases/download/v0.14.0/CarrotType-0.14.0-39.zip>
  - <https://github.com/kestgalax/carrottype/releases/latest/download/appcast.xml>
- Anonymous fetch returned the exact lengths and SHA-256 in the artifact table. The latest appcast
  item is 0.14.0 (39), its enclosure points to the versioned ZIP and its length, and
  `sign_update --verify` passed for both feed and archive. The public DMG passed `hdiutil verify`;
  the mounted app is `app.carrottype.macos` 0.14.0 (39) and passes
  `codesign --verify --deep --strict` with Authority `CarrotType Development`.

## Skipped checks

- Local AIDOS governance was **skipped**: the private AIDOS checkout/pin is not available in this
  environment. Hosted governance was also skipped without `AIDOS_READ_TOKEN`; no governance success
  is claimed.
- No interactive GUI, microphone, Accessibility, text insertion, model-download UI, VoiceOver or
  macOS 14 runtime check was run. Those remain manual coverage gaps.
- The shipped source has one non-fatal Swift warning in `SpokenNumbersToDigits`
  (`cursor` declared as `var` but never mutated). It was found only after the artifacts were built
  and published; no code or artifact was changed for a warning-only cleanup.
