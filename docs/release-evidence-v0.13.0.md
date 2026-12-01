# Release Evidence Manifest — CarrotType 0.13.0 (38)

- Version or change: 0.13.0 (38), combined Hy-MT3 translation, download-progress, personal-replacement and rule-editor release.
- Product source: `b5ac24a99730d7cfb53c02b9af027dee6eb7560d` — merge of R7 `8d914e1` and exact replacements `b9def1a`; published `origin/main` `5605671` is its merge base.
- Release branch: `kestgalax/release-0.13.0`; PR and final checked head are recorded in the Current Status block of `docs/roadmap.md`.
- Date and timezone: 2026-12-01, Europe/Moscow.
- Environment: macOS 27.2.1 (26B131), Apple M1 Pro arm64, Xcode 27.2 (27B52), Swift 6.4.2, local self-signed identity `CarrotType Development`.
- Owner: dispatched release worker under the owner's direct publication order; not an independent reviewer.
- Limits: this is automated build/artifact/helper evidence. It is **not** interactive GUI, microphone, TCC, capsule, model-download or manual acceptance evidence. The owner's order authorized publication; it did not enumerate manual results.

| Check ID | Profile | Procedure | Source | Environment | Result | Artifact | Scenario | Limits |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| base-integration | pure-logic | `git merge-base --is-ancestor origin/main b5ac24a`; `git diff --stat origin/main..b5ac24a` | `b5ac24a` | local git | pass | branch history | Main's 0.12.0 and Motion-removal changes are ancestors of the release source | Not a review of every product diff |
| production-regressions | pure-logic | `scripts/verify-session-lifecycle.sh`, `verify-dictation-reliability.sh`, `verify-setup-formatting.sh`, `verify-typing-speed-test.sh`, `verify-formatting-rules.sh`, `verify-launch-at-login.sh`, `verify-smart-mic-priority.sh`, `verify-ultra-models.sh`, `verify-app-updates.sh`, `verify-model-catalog-streaming.py`, `verify-brand.py` | release tree | local arm64 | pass | `/tmp/ct-checks-0.13.0/*.log` | Existing production behavior and catalogs | Logic/compile checks only |
| release-notes | pure-logic | `bash scripts/verify-release-notes.sh` | release tree | local arm64 | pass | check log | Version/build, RU/EN notes, contiguous history 37…27 and safe fallbacks | Not visual What's New inspection |
| release-build | release-distribution | `CLEAN=1 SIGN_IDENTITY="CarrotType Development" ./macos/scripts/build-release-dmg.sh` | release tree | Xcode 27.2, arm64 Release | build pass; Finder layout blocked `-1743` | `/tmp/ct-release-build-0.13.0.log` | Clean release compile, embed, inside-out signing | Finder appearance came from the documented template fallback |
| dmg-template | release-distribution | Verify published 0.12.0 DMG SHA-256 `f9431641…4497`, convert to UDRW, replace only `CarrotType.app` with `ditto`, keep `.DS_Store`/background/Applications link, detach, convert UDZO, `hdiutil verify` | `0.12.0` public DMG | local arm64 | pass | DMG log; hashes before/after `16824995…ed84`, `80495495…d64c` | Installer layout/background preserved | Not a Finder automation success |
| app-identity | model-trust-security | `PlistBuddy` on mounted final DMG app | final DMG | local arm64 | pass | `0.13.0`, build `38`, `app.carrottype.macos`, stable feed, committed Sparkle public key | Exactly one production identity | Does not prove install on a clean Mac |
| code-sign | model-trust-security | `codesign --verify --deep --strict`; `codesign -d --verbose=2` | final DMG and ZIP app | local arm64 | pass | Authority `CarrotType Development`; host/helper/Sparkle validated | Nested host, helper, Sparkle and MLX resources | Self-signed, not notarized (ADR-011) |
| package-content | release-distribution | Mount final DMG; check helper, `mlx-swift_Cmlx.bundle`, no `.safetensors`/`.gguf` weights | final DMG | local arm64 | pass | mounted inspection | Expected helper and shader bundle; no bundled model weights | Does not enumerate every packaged file |
| release-helper-translation | model-trust-security | Run the Release `CarrotTypeCleanupHelper` with protocol-v4 `translate` requests against an APFS-cloned Hy-MT3 package in a temporary production-shaped HOME | final signed app | local arm64, read-only model copy | pass | RU→EN: `The meeting will start on Friday at 2:30 PM. Please get two tickets.`; EN→RU: `Синий папка содержит три счета. Пожалуйста, держите его до понедельника.` | Actual Release helper loads, translates and stops; direction is correct | Known Hy gender/agreement defect remains; quality not accepted |
| replacements-release-optimized | pure-logic | Compile `DictationRules`, formatting pipeline and `FormattingRulesChecks` with `swiftc -O`; run replacement/acceptance fixtures | release tree | local arm64 | pass | `/tmp/ct-checks-0.13.0/formatting-rules-optimized.log` | Literal pairs in Off/Light/model, protected ranges, token rejection and fallback | Same source and optimization, not the shipped host process |
| release-launch-smoke | native-ui | Launch the signed Release binary with an isolated `HOME`/`CFFIXED_USER_HOME`, wait 6 s, confirm process and production support root, stop it | final signed app | local arm64 | pass | `/tmp/ct-gui-0130.log` | Release accepts production identity and starts without profile rejection | No Settings interaction, TCC, mic or capsule check |
| bundled-ui-strings | release-distribution | Inspect compiled `en/ru.lproj/Localizable.strings` and `ModelCatalog.json` in the Release bundle | final signed app | local arm64 | pass | `Hy-MT3`, `Личные замены`, `Всегда удалять слова`, `Проверка…`, `translateOnly: true`, `recommended: false` | Both feature surfaces are compiled into the production bundle in RU/EN | Existence is not a rendered-UI check |
| appcast-local | model-trust-security | `prepare-update.py --previous-build 37`; `sign_update --verify` feed and archive; compare app/build, enclosure URL/length and public key | final signed app | Sparkle 2.10.1, Keychain account `app.carrottype.macos.updates` | pass | `dist/updates-0.13.0/` | Signed RU/EN appcast with current + history 37…27; one ARM64 stable item | Draft/public endpoint not yet checked at preparation |
| artifact-hashes | release-distribution | `shasum -a 256` | local artifacts | local arm64 | pass | DMG `0bb30084…bab06` (25,594,044 B); ZIP `548fff96…de5e63` (25,740,036 B); appcast `9bdc3714…11c9` (54,540 B) | Byte-level release identity | Hashes are only meaningful for these files |
| hosted-ci | release-distribution | GitHub Actions `macOS checks` on the PR head | PR head | GitHub `xcode-27` | pending | PR checks | Hosted regressions and Debug arm64 compile | Private hosted AIDOS is expected to be skipped |
| draft-gate | model-trust-security | `verify-update-release.py --tag v0.13.0 --previous-build 37` | draft release | authenticated gh | pending | draft log | Downloaded draft assets, signatures, identity, version, lengths and URLs | Must pass before publication |
| public-gate | model-trust-security | `verify-update-release.py --tag v0.13.0 --previous-build 37 --published` plus anonymous DMG/appcast fetch | published stable release | public HTTPS | pending | public log | Latest stable endpoint, public archive, digest and update signature | Does not replace interactive app testing |

## Release artifacts

| Artifact | Local path | SHA-256 | Bytes |
| --- | --- | --- | --- |
| DMG | `dist/CarrotType-0.13.0.dmg` | `0bb30084a4010903765d86d205ddf1a046766bf78e253b3e243972f8d91bab06` | 25,594,044 |
| Signed ZIP | `dist/updates-0.13.0/CarrotType-0.13.0-38.zip` | `548fff9614a05840d451c8ada3f959cfb5e3cc9629647b9b7e85cf6a3645de63` | 25,740,036 |
| Appcast | `dist/updates-0.13.0/appcast.xml` | `9bdc3714892557c7c03543b14dac3f7aff3b170f2d529871db33c0be5dd311c9` | 54,540 |

The `CarrotType Test` / `app.carrottype.macos.manual-test` archive is not a release asset. Only DMG, signed ZIP and `appcast.xml` are uploaded.

## Independent review and skipped checks

- Local AIDOS governance was **skipped**: the private AIDOS checkout/pin is not available in this environment. Hosted governance is also expected to be skipped without `AIDOS_READ_TOKEN`; no governance success is claimed.
- No independent review was performed by the release worker. The repository's reviewer role and the product/ADR history document earlier Hy-MT3 R2/R3 review; this release evidence does not claim a new independent approval.
- No interactive translated-selection capsule, microphone, Accessibility, text insertion, download cancel/retry UI, VoiceOver or macOS 14 runtime check was run. Those remain manual coverage gaps.
- Translation quality was not accepted: the recorded EN→RU output still shows the known gender/agreement defect, and the release notes make no quality claim.
