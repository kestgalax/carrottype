# Roadmap

## Current Status

- Status as of: 2026-12-01 (Europe/Moscow).
- Active work: none for a new version; collect feedback on 0.14.0. AIDOS stays **private maintainer tooling** — no public cross-promo from CarrotType; schema 2 / `contractVersion: 2` / domain specs remain deferred opt-in.
- Released: **0.14.0 (39)**, tag `v0.14.0` / `4cb4723`, stable/latest since 2026-12-01T19:18:01Z: opt-in exact dictation rule “Числа цифрами” / Numbers as digits. Production identity `app.carrottype.macos`; the `CarrotType Test` archive is not published. Release PR [#45](https://github.com/kestgalax/carrottype/pull/45) merged as `4cb4723`; feature PR [#44](https://github.com/kestgalax/carrottype/pull/44); release [v0.14.0](https://github.com/kestgalax/carrottype/releases/tag/v0.14.0). Previous stable **0.13.0 (38)** / `95dbb36` (PR [#43](https://github.com/kestgalax/carrottype/pull/43)).
- Authorized: the owner directly ordered the production 0.14.0 release for item 18 on 2026-12-01; numbersAsDigits was already accepted through the frozen contract and PR #44.
- Blocked: none.
- Last verified: release-PR CI `46721460853` and merge-head CI `46724513726` passed; local artifacts/signatures/draft/public gates passed; draft and published `verify-update-release.py` gates passed; anonymous public DMG/ZIP/appcast bytes, 0.14.0 (39) feed, enclosure URL/length and both Sparkle signatures match; public DMG is VALID and its app passes deep/strict codesign. Interactive GUI/TCC/microphone/model-download acceptance is not claimed; full evidence is in [release evidence](release-evidence-v0.14.0.md).
- Next action: collect feedback; no next feature stage selected. Historical mic-priority spec: [Spec](specs/tasks/smart-mic-priority.md), [sheet design](superpowers/specs/2026-11-16-mic-priority-sheet-design.md).

## Opt-in spoken numbers as digits (2026-12-01)

Implemented on `kestgalax/feat/numbers-as-digits` from `main` `28dba81`; merged in PR [#44](https://github.com/kestgalax/carrottype/pull/44) and shipped in 0.14.0 (39). `DictationRules` gains
`numbersAsDigits` (missing key defaults **false**, legacy payloads unchanged). The exact rule runs in
`DictationFormatting.perform` after explicit word removal and replacement tokenization, before
Off/Light/model cleanup, and again on the final exact text. Scope is cardinals plus an explicit
spoken dot marker (`точка`, `dot`, `point`) between parts; adjacent number words without a marker
convert separately and are never joined into a version (`два три` → `2 3`, not `2.3`/`23`).
Protected code/URL/email/technical prose and replacement tokens keep `mapProse` boundaries,
including leading/trailing spaces around protected spans. One conservative deterministic parser
handles RU and EN; FluidAudio's NeMo ITN is deliberately not used because it also rewrites times,
currency, ordinals and adjacent cardinals outside v1 scope. A dotted component may contain adjacent
digit words (`ноль пять` → `05`, `двадцать ноль пять` → `2005`); without a dot they stay separate.

Separators follow the frozen contract: intra-cardinal continuation is only an ordinary space or
hyphen; newlines/tabs/NBSP, sentence punctuation, commas and em/en dashes are boundaries
(`one thousand, two cats` → `1000, 2 cats`, `двадцать\n\nтри` → `20\n\n3`). A dot-marker bridge also
accepts soft `,;:` and absorbs it (`four, point five` → `4.5`, `four point, five` → `4.5`), while
em/en dashes never bridge (`four — point five` → `4 — point 5`). The English `and` survives when no
valid number follows it (`one hundred and apples`).
Settings → Dictation → Formatting rules shows the toggle and hint in the exact controls.

Verification: `scripts/verify-formatting-rules.sh` (default/legacy decode, RU/EN cardinals and
multi-scale values, dotted chains and digit components, no-marker separation, protected prose,
idempotence, Off/Light/model ordering, pair protection) and `scripts/verify-formatting-app.py`
(actual app binary with FluidAudio linked: persisted flag, RU version, EN no-marker/protected
spaces, Light path, reset default off) pass, along with setup-formatting, dictation-reliability and
ultra-model checks and an arm64 Debug build. Out of scope: phones,
currency/dates, STT weights, GigaAM, transform bindings and guessing versions without a spoken dot.

## 0.14.0 publication closeout — 2026-12-01 (Moscow)

The owner ordered a production release for item 18 after the numbersAsDigits contract passed
Tester/Reviewer and PR #44 merged as `e1d222d`. Stable was 0.13.0 (38), so the next feature version
is **0.14.0 (39)**. Release PR [#45](https://github.com/kestgalax/carrottype/pull/45) merged as
`4cb4723`; annotated tag `v0.14.0`; release
<https://github.com/kestgalax/carrottype/releases/tag/v0.14.0> published stable/latest at
2026-12-01T19:18:01Z.

Clean arm64 Release build. Finder layout returned `-1743` again, so the checksum-verified 0.13.0
DMG (`0bb30084…bab06`, 25,594,044 B) was reused as the installer filesystem template:
`CarrotType.app` replaced with `ditto`, `.DS_Store`/background hashes unchanged, transient
`.fseventsd` removed. Final DMG `hdiutil verify` VALID; mounted app 0.14.0 (39) with
`app.carrottype.macos`, deep/strict signature valid, host + `CarrotTypeCleanupHelper` +
`mlx-swift_Cmlx.bundle` present, no weights. Signed ZIP `CarrotType-0.14.0-39.zip` and RU/EN inline
`appcast.xml` prepared with `prepare-update.py --previous-build 38` (key stayed in Keychain).
Artifacts: DMG `e12a5800…8fd4c` (26,161,967 B), ZIP `1b2fc3a6…cb4f` (25,750,102 B), appcast
`e26f09b5…cda6` (57,663 B).

Draft gate `verify-update-release.py --tag v0.14.0 --previous-build 38` passed
(`dist/verify-draft-0.14.0.log`); downloaded draft assets matched local bytes. Release published as
stable/latest (not draft, not prerelease) with only DMG, signed ZIP and appcast. The `--published`
gate passed (`dist/verify-published-0.14.0.log`), and anonymous downloads returned the same lengths
and SHA-256. The public appcast reports 0.14.0 (39) with the versioned ZIP URL and valid signatures;
the public DMG is VALID and its mounted app passes deep/strict codesign. Hashes and limits:
`docs/github-release-notes-v0.14.0.md`, `docs/release-evidence-v0.14.0.md`.

Self-signed/unnotarized posture remains; no interactive GUI/TCC/microphone/capsule/VoiceOver/macOS-14
or real model-download UI acceptance is claimed. No installed app, user data, published asset or
private key was modified or exported.

## Isolated manual-test Debug profile (2026-11-25)

Implemented on `kestgalax/debug-profile-isolation` from `9b7bd76` (the plan commit). Ordinary **Debug is now the manually shared `CarrotType Test.app`** with `app.carrottype.macos.manual-test`; **Release keeps the unchanged production identity, feed and Sparkle key**. `macos/Shared/RuntimeProfile.swift` is a pure resolver called as the first operation of `CarrotTypeApp.init`; it maps compile-time flavor to signed plist metadata and fails closed (exit 78, short stderr reason) for missing/unknown IDs, Debug+production, Release+test, marker/feed mismatches and symlinked profile roots. The single startup factory (`RuntimeFactory.swift`) constructs profile-scoped defaults, model/statistics paths, a fixed Hub cache and temp directory, a no-op updater/login client and a hotkey service that registers the user's configured dictation/transform/Escape/PTT chords for manual-test (fixture/update-staging stay silent). The same profile drives the nested helper's jail and environment; the helper derives it from its real executable path, never from stdin/env. The Settings surface shows the Test name, data path and the instruction to quit the working app before using the Test copy's own normal shortcuts.

Verification on the pre-commit tree (source identical to the committed code): arm64 Debug `BUILD SUCCEEDED`; `scripts/verify-debug-isolation.py` **86/86** checks passed on a signed copy, including plist/codesign `--deep --strict`, identity negatives, helper jail/traversal/symlink negatives, inherited-HF rejection and a Release production control. Existing regression scripts (`reg-*.log`) and the Sparkle staging A/B (`PASS available/install-A-to-B/no-new-version`, tampered/corrupt rejected) passed. The isolated artifact is `dist/.builds.noindex/Isolated-Debug-candidate/CarrotType Test.app` (zip SHA-256 `1ec7c162…243c4e`), self-signed `CarrotType Development`, not notarized.

Open: interactive launch with a real home, TCC prompts, microphone capture/caret paste, real helper inference with downloaded weights, and the synthetic neighbouring-data integration remain unverified. The probe/wrapper launches used during verification must not be repeated in the owner's session; run them only in a disposable macOS user/VM. No merge, publication or handoff was performed.

**Hotkey policy update (R5, 2026-11-25).** The owner closes the working CarrotType for the manual trial, so the manually shared Test copy now registers its normal dictation, transform, Escape and PTT chords from its own defaults domain; the separate probe chord and its UI were removed. This is the only isolation relaxation. Fixture and update-staging profiles keep `registersGlobalHotkeys == false`, while the separate bundle ID, defaults, models/cache/support paths, sibling helper jail, and disabled production login/updates remain unchanged.


## Optional Hy-MT3 translation experiment (2026-11-25)

Implemented on the isolated branch from `5605671`; implementation commit `0f2dfc5`. One optional Translate-only MLX package for selection translation, reusing the existing `CarrotTypeCleanupHelper`, capsule and source selection. Scope: `mlx-swift-lm` 3.32.3, optional `cleanup.hy-mt3-1.8b-4bit` catalog entry with install-time integrity checks, explicit per-binding `specializedModelID`, helper protocol v4, and UI hints in Models and Text actions. Excluded: dictation/formatting, Smart, Custom, automatic fallback, global mode, new runtime, macOS-minimum bump and any publication.

Verification: helper + host arm64 Debug build, all production regression scripts, `verify-formatting-app.py`, and the new `verify-hy-translation-app.py` (catalog/migration/policy/readiness/negative v4/real RU→EN→RU through the embedded helper). A fixed six-case synthetic comparison shows Hy is fast (~2.1–2.6 s) and small (1.0 GB) but behind Gemma on gender/«passes»/«act»; Qwen3 0.6B is clearly worse at translation. Local signed Debug: `dist/.builds.noindex/Hy-MT3-Debug/CarrotType.app`.

Open: macOS 14 arm64 run, interactive UI/TCC/hotkey/capsule, real download/cancel/delete, cold-cache latency and peak memory, real dictation/Custom on Gemma/Qwen, independent review. The macOS 14 runtime check and user quality acceptance stay open. [ADR-012 amendment](decisions/ADR-012-selection-transform.md), [task spec](specs/tasks/hy-mt3-translation.md).

### R2 review fixes (2026-11-25)

Independent review returned Request Changes. A separate fix commit keeps the explicit Hy choice's saved companion (Gemma-first fallback), never rewrites `cleanupMode`/override on a temporary fallback, requires `LICENSE.txt`/`NOTICE`, asserts affine quantization, rejects escaping file symlinks, pins BOS/EOS/pad IDs and template markers, and makes Cancel a real forwarded cancellation with resumable Retry and package-only Delete. Real Hub cancel → not-downloaded (no Ready) → retry Ready → delete passed against a fresh cache. The “Рекомендуется для перевода” wording was retained at R2 by explicit request; it was removed in R6 after the owner's manual comparison. Fix commit `80722f2`; new signed Debug: `dist/.builds.noindex/Hy-MT3-Debug-R2/CarrotType.app` (host SHA-256 `84191556…55bd`); the first `Hy-MT3-Debug` artifact is left untouched for the parallel test.

### R3 ready-commit race fix (2026-11-25)

The R2 re-check approved the Debug and left one Low race: Cancel during the post-download SHA could still publish `.ready`/`.hub-revision`. R3 moves readiness to a single main-actor commit serialized with Cancel, makes validation/hashing cancellation-cooperative, binds publication to a per-package generation, treats Cancel as active-download-only and requires both markers for Ready. The download e2e now cancels exactly during validation and verifies no markers, successful Retry, no-op cancel after commit and Delete. Fix commit `9687e1c`; separate signed Debug: `dist/.builds.noindex/Hy-MT3-Debug-R3/CarrotType.app` (host SHA-256 `1c46dbef…2108`); R1/R2 artifacts stay untouched. No publication/push.

### R4 download progress by real URLSession bytes (2026-11-25)

Implemented on local branch `kestgalax/mlx-download-progress-impl` from R3 `db57155`. On a fresh cache the 1 GB Hy weight stayed at 0 % for ~508 s because the only sources were the aggregate Hub `Progress` and a disk estimate, while `URLSessionDownloadTask` keeps its body in a temporary file until EOF. Each MLX attempt now builds its own foreground `URLSession`/`HubClient` through a factory boundary kept for `debug-profile-isolation` (#9) and samples that session's download tasks every 200 ms: only 200/206, the original repo path before the CDN redirect and the current revision count; a Range offset applies only with a confirmed `Content-Range`; per-file maxima survive a task leaving `allTasks`; verified same-revision files merge by path via max. `ModelManager` takes the maximum of session bytes, aggregate Hub fraction and destination-only disk fallback — never their sum — publishes only changed whole percents, keeps the value monotonic, caps it at 99 % until the Ready commit and shows bytes without a percent when no denominator is honest. Transfer ends in a distinct `.verifying` phase before SHA/size validation; late transfer callbacks are ignored, Cancel stays active through verification, generation invalidation prevents old cleanup from touching a Retry, and an immediate Retry waits for the old writer.

Verification: `--fixture-download` (loopback tree/HEAD/GET, slow body then held) observed 12 %→30 % before EOF with an empty destination, a stable pause, no growth after Cancel, a real `.verifying` phase, cancel during verification, Retry→Ready and Delete; pure sampler cases cover 200/206/`Content-Range`/errors/cap. Real Hy HTTPS (`--real-download-progress`) reported 1 % at 11 350 807 B and 2 % at 20 817 861 B before the weight file existed, then Cancel left no markers. The R3 `--download-e2e`, `verify-setup-formatting.sh`, `verify-ultra-models.sh` and catalog streaming checks were rerun. Qwen/Gemma share this MLX path; Ultra remains on FluidAudio.

Verification state on the final tree: those fixture, real-progress and e2e results belong to the build immediately preceding the last `ModelManager` edit; the final source only has a successful arm64 Debug `build` and the base checks (`HY_MT3_CHECKS_OK` without network phases). The repeat `--download-e2e` on the final tree was interrupted while the harness staged and signed its temporary app, produced no check output and must be rerun in a separate session. Open: after merging #9, pass the profile session/client through the factory, keep the profile destination/cache and rerun the fixture/e2e inside the isolated profile; macOS 14 arm64 and interactive UI/TCC remain manual. No push, publication or production-ID artifact.

### R6 optional Hy without recommendation (2026-11-25)

The owner compared Hy-MT3 with Gemma manually: Gemma is better by meaning. Hy-MT3 1.8B stays in the existing “Перевод” section as an optional model, but the star/“Рекомендуется для перевода” / “Recommended for translation” badge and picker suffix are removed; the RU/EN note now says only that the model is used by “Перевести выделенное”, with no quality claim. The unused localization key and its two UI branches were deleted. Download, explicit selection, no auto-fallback/default, Gemma/Qwen behavior, hotkeys, UserDefaults and both bundle/profile identities are unchanged. Local signed Debug: `dist/.builds.noindex/Manual-Hy-MT3-R6/CarrotType Test.app`; no push, merge or publication.

### R7 full-row disclosure headers (2026-11-25)

Implemented on `kestgalax/debug-profile-isolation` from R6 `13be5a6`. One narrowly applied `FullRowDisclosureGroupStyle` in `Views/AppStyle.swift` replaces the native header hit area in the three inline disclosures: both `TransformBindingEditor` bindings (Text actions), the Dictation model-rules summary, and the formatting trial. The entire header row — chevron, label text, trailing chord/model metadata and empty space — is one standard plain `Button` that toggles the existing binding once; the arrow is decorative and hidden from accessibility, the button keeps the localized label plus a localized expanded/collapsed `accessibilityValue`, and `configuration.content` stays a separate sibling so body fields/buttons and neighbouring rows are outside the hit area. Existing behavior is unchanged: `Set<UUID>` expansion and auto-expand on add, hotkey capture cancellation on collapse/disappear, summary internal state, `$showTrial`, Reset, trial run/cancel, Model/HF/hotkey policy and architecture.

Compile/build only: arm64 Debug `BUILD SUCCEEDED` and signed `dist/.builds.noindex/Manual-Hy-MT3-R7/CarrotType Test.app` (zip SHA-256 `a407b0d0…2cdf3e`), identity `app.carrottype.macos.manual-test`, debug flavor, no `SUFeedURL`/`SUPublicEDKey`, `codesign --verify --deep --strict` valid, self-signed `CarrotType Development`. Owner manual check remains: full-row mouse clicks in both states, body controls/hotkey capture cancellation, keyboard Tab/Space focus, and VoiceOver name/state on macOS 14; comparison to R6 geometry. No app/helper launch, GUI/TCC, Xcode tests, push, merge, tag or publication.

## Personal exact dictation replacements — implementation for review (2026-11-25)

Base: local `main` `5605671c95b881a71a4173573a600b1c59b915cc`; branch
`kestgalax/exact-dictation-replacements`. Settings → Dictation → Exact controls gains a collapsed
**Personal replacements (N)** row after removed words with literal add/edit/delete, Return/Save
commit, Escape/Cancel and immediate delete; reset clears the list and says so. Pairs persist in the
existing `carrottype.dictationRules.v1` payload, absent means empty, malformed rows are dropped
per-element without resetting legacy rules, the first canonical duplicate wins, ids are made unique
in memory, and load never rewrites the profile. Bounds: 64 pairs, 128 trigger graphemes, 256
replacement graphemes; overflow is explained rather than truncated.

Matching is NFC + fixed-locale Unicode case folding by grapheme, flexible Tab/Zs separators, literal
punctuation, word boundaries, protected code/URL/email/technical ranges, earliest/longest
non-overlapping selection and no rescan. Word removal runs first. Triggers become session-only tokens
before Light/model work and the exact RHS is restored after the case/final-period controls; helper
requests carry no pair list. A dropped/duplicated/reordered/recased/code-moved token rejects the
model result to visible Light with `rejected`; tokens and pairs never reach UI/logs/history. Off,
Light and model paths insert the literal RHS; live draft, Translate/Custom and delivery are
unchanged. ADR-018 is amended; no new engine, dependency, network sink, permission or version.

Verification on this branch: `scripts/verify-formatting-rules.sh` (persistence/limits, acceptance
table, protected ranges, overlaps/chains, exact Off/Light/model RHS, token corruption fallback),
`scripts/verify-formatting-app.py` (actual AppState trial/persistence/edit/delete/reset), setup and
session-lifecycle regressions, native whole-Settings layout checks, and an arm64 Debug build.
Independent test/review, real owner pairs and any release decision remain separate.

Review fix (2026-11-25): an explicitly entered technical identifier such as `foo.bar`, `foo_bar` or
`foo/bar` now matches when the whole protected technical span equals the trigger or is contained in
a longer explicit trigger; URL/email/inline/fenced code and longer identifiers still block. Triggers
containing a recognized URL, email or backtick are rejected in validation/UI instead of silently
never matching. Add/Edit focuses the trigger field, Save has the default Return action and Cancel
keeps Escape. Regressions also cover е≠ё, Cyrillic/Latin confusables, emoji adjacency, and model
timeout/empty/recased/glued markers falling back to visible Light without marker leakage.

UI follow-up (2026-11-26): the exact-rules block now uses the same full-header disclosure pattern
as R7 `kestgalax/debug-profile-isolation`. Chevron, title/count and empty header space toggle the row;
the body remains a separate sibling so pair editing, Add/Delete, text selection, Return/Escape and the
trial editor keep their own actions. A native synthetic-hit-test regression covers chevron, label and
empty space, repeat close and an independent body button; the Text actions pane was not changed.

UI follow-up (2026-11-26): the duplicate inner **Exact controls** heading and its extra row/divider
are removed; the one model-independent hint remains a secondary caption at the start of the exact
rules. **Always remove these words** is now a native one-field + **Add** row with Return/click
addition, focus retention and compact removable chips. Empty, duplicate, multi-word/symbol, 32-word
and 500-character inputs are rejected visibly. The persisted comma/newline `removedWords` contract,
old saved lists and removal logic are unchanged. A real anonymized-profile Settings snapshot is
under `dist/.builds.noindex/RemovedWords-Native-Review/native/settings-dictation-ru-light-exact.png`.

Expanded-sections follow-up (2026-11-26): **Always remove words (N)** and **Personal replacements
(N)** are independent full-row disclosures that start collapsed even with saved content; both can be
open together. The pair section exposes Recognized → Insert and + Add immediately, adds on
click/Return with two valid fields, clears and refocuses the first field, and keeps editing/cancel/
delete plus the existing validation and saved format. Create/edit drafts survive collapsing or
switching sections. RU/EN collapsed and expanded screenshots at 720 pt are generated on anonymized
settings: `dist/.builds.noindex/Sections-Native-Review/rules-fixture/rules-{ru,en}-{collapsed,expanded}.png`.

## Motion OS removed (2026-11-17)

Motion OS dogfood (`motion/`, `motion.config.json`, `scripts/run-motion.mjs`, `ops/release-motion.md`, `ops/motion-tooling.md`, `.agents/skills/carrottype-release-motion/`) is removed from this repository. Release assets stay DMG / signed ZIP / `appcast.xml` only. Historical release notes that mention a waived 0.12.0 demo remain factual; do not restore the consumer without a new maintainer decision.

Everything below is retained historical release history unless it explicitly refers to this block.

## Historical status — 0.11.1 closeout (retained)

Milestone 0–2 vertical slice shipped; **release 0.11.1 (36)** is published stable/latest as a metadata-only bugfix for update-note language alignment, the explained download-toggle dependency and quit draining for install-on-quit; accepted application behavior stays frozen at `f0cff02`. **Release 0.11.0 (35)** with the Settings organization (General / Dictation / Text actions) remains the prior release. **GitHub Release `v0.9.0`**: Dynamic Island Full/default, Minimal and Menu-bar-only modes. **v0.8.2**: cumulative release notes across skipped versions. **v0.8.1**: opt-in launch at macOS sign-in. **v0.8.0**: exact dictation rules including first-sentence lowercase, text trial, two offered cleanup models and System/Light/Dark. **v0.7.0**: native settings, accessibility/confirmation polish and selected carrot-microphone A brand. **v0.6.2**: coordinated dictation lifecycle, awaited teardown and generation-safe live draft; production regressions. **v0.6.1**: offline What’s New, structured localized signed update notes and persistent version access. **v0.6.0**: guided setup/local trial, compact bindings and formatting feedback. **v0.5.0**: signed in-app GitHub updates (ADR-017). **v0.4.0**: Ultra-only dictation, explicit migration and optional legacy-model cleanup (ADR-016). **v0.3.10**: dictation recovery, clipboard safety, visible errors and helper IPC reliability. **v0.3.9**: parallel Wave Link unmute + live-draft auto language / silence hygiene. **v0.3.8**: Storage UX — installed packages + catalog-scoped HF download cache clear. **v0.3.7**: Secure Coding hardening (ADR-015). **v0.3.6**: recorder-first live draft. **v0.3.5**: Escape cancel Copy capsule. **v0.3.4** live draft (ADR-014). **v0.3.3** Parakeet Ultra. **v0.3.2** Statistics characters + WPM. **v0.3.1** hid DMG folders. **v0.3.0** usage stats (ADR-013). **v0.2.2** Walkie-talkie. **v0.2.1** custom DMG window. **v0.2.0** Selection Transform (ADR-012).

Latest published artifact: `CarrotType-0.12.0.dmg` — SHA-256 `f943164101df9045e4e9646dd67799f38e21b0bdf35e5e18d16d0d88970f4497`; signed ZIP/feed hashes in [release notes](github-release-notes-v0.12.0.md). Previous: `CarrotType-0.11.1.dmg` — SHA-256 `11de7b60656b6f90773743e22f055ee3dfedc7dd7f8b4e8111e29a2f9e5df4bf`.

**Release acceptance:** maintainer asked to review the locale/quit-install Debug fix and publish if acceptable; coordinator accepted Debug `f0cff02` / evidence `7633120` and authorized 0.11.1 (36). Stable/latest 0.11.1 (36) published 2026-11-12T00:10:38Z from tag `v0.11.1` / `5bc877b`; PR [#33](https://github.com/kestgalax/carrottype/pull/33) merged as `17ab70d` after hosted `macOS checks` [43124371738](https://github.com/kestgalax/carrottype/actions/runs/43124371738) passed. Individual manual device/TCC/VoiceOver outcomes were not enumerated. [Evidence/limits](debug-review-v0.11.1.md).

Published 0.9.0 (33) after approved Debug and verified draft. Evidence: [0.9.0 release notes](github-release-notes-v0.9.0.md), [release review](debug-review-v0.9.0.md).

**Release acceptance:** maintainer accepted the signed Dynamic Island Debug and authorized publication («можно публиковать»). Stable 0.9.0 (33) published 2026-11-11; individual manual device/TCC/VoiceOver outcomes not enumerated. [Evidence/limits](debug-review-v0.9.0.md).

**Current focus:** collect feedback on the published 0.11.1 update-language and install-on-quit behavior, including the documented next-launch timing of the Sparkle language bridge and the download toggle's dependency on automatic checks. No further implementation stage or version is selected. Individual device/IME/VoiceOver/TCC results were not enumerated; GigaAM remains deferred.

Privacy / supply-chain governance: `.ai/constraints.md` + `docs/security/`. Full offline network audit (Little Snitch / airplane) remains deferred.

## Parallel planning — typing-speed calibration (2026-11-11)

Maintainer requested a small typing test beside Statistics WPM, inspired by Monkeytype, with native usability and minimal overhead. [Codex design/tasks](specs/tasks/typing-speed-test.md): optional local 30 s RU/EN sheet, three difficulty levels and locally randomized prompts from small bundled original corpora, explicit application to existing WPM, RAM-only attempts and no new runtime/network. Accuracy is informational; no hard quality gate. Approved for OpenCode implementation: «отлично, мне нравится, давай реализовывать». Planning branch rebased onto published 0.9.0 main `58bdca2`; published Dynamic Island remains unchanged. Release version and future Debug/manual/publication acceptance are not selected.

## Milestone 0: Product Intent

Goal: clarify why the project exists and what success means.

Exit criteria:

- `docs/product-intent.md` describes the hotkey → record → local STT → caret paste loop.
- Non-goals exclude voice studio / cloud-first scope.

Status: **Done**

## Milestone 1: Architecture Decision

Goal: decide the initial architecture and runtime stack through ADRs.

Status: **Done** — ADR-002 Accepted (native Swift macOS + on-device STT). `docs/architecture.md` updated.

## Milestone 1.5: Dev Environment

Goal: define the local development environment for the accepted stack.

Checklist:

- [x] Local runtime and package manager are selected (Xcode / Swift / SPM).
- [x] `ops/environments.md` documents local/test environments.
- [x] Model catalog + cleanup policy accepted (`ADR-003`, `docs/specs/ux-setup-status.md`).
- [x] `ops/ci.md` documents governance checks for CI.
- [x] Xcode app skeleton exists (`macos/CarrotType`, XcodeGen `project.yml`).

Status: **Done**

## Milestone 2: First Feature

Goal: deliver the first traced feature through AIDOS workflow (`docs/specs/features/hotkey-carrottype-caret-paste.md`), including Setup status for models and permissions.

Checklist:

- [x] Real HTTPS download of ggml Whisper into Application Support (progress / cancel).
- [x] On-device STT via WhisperMetalKit (ADR-004).
- [x] Hotkey toggle → record → transcribe → Light cleanup → caret paste (⌘V + Accessibility).
- [x] Parakeet STT runtime via FluidAudio CoreML (ADR-006) + catalog download.
- [x] Qwen3 Smart/Smart+ cleanup via MLX (ADR-005) + idle unload / Settings-scoped mic meter.
- [x] Smart idle footprint: MLX `Memory.clearCache()` on unload + unload when leaving Smart; formatting footer marks Smart as optional.
- [x] Storage: Active/Unused markers on installed packages (aligned with delete-unused).
- [x] Optional Whisper Turbo q5 (ggml) + SHA-256 verify for ggml packages.
- [x] Release `.dmg` build script (`macos/scripts/build-release-dmg.sh`) without notarization + Gatekeeper install docs (`ops/deploy.md`).
- [x] Custom Finder window for the Release `.dmg` (background + drag arrow) — `docs/superpowers/specs/2026-08-18-dmg-installer-design.md`.
- [x] Clean Parakeet/Whisper package delete (FluidAudio sibling layout) + select-only-when-ready UX.
- [x] Settings copy polish (dictation model / post-dictation formatting) + optional retain-in-clipboard + RU/EN localization.
- [x] «Make active» on Ready STT packages (same pattern as post-dictation formatting).
- [x] Reliable Whisper ggml download (stage temp file before URLSession cleanup) — fixes Small/Turbo move errors.
- [x] Language switch no longer remounts Settings / kills the mic meter.
- [x] Publish GitHub Release `v0.1.0` with DMG + `docs/github-release-notes-v0.1.0.md`.
- [x] Publish GitHub Release `v0.1.1` — experimental Wave Link unmute during dictation (ADR-007) + `docs/github-release-notes-v0.1.1.md`.
- [x] Publish GitHub Release `v0.1.2` — Escape cancel / soft silent cancel + Status version + Check for updates + `docs/github-release-notes-v0.1.2.md`.
- [x] Publish GitHub Release `v0.1.3` — Settings sidebar + default hotkey ⌥/ + window chrome polish + `docs/github-release-notes-v0.1.3.md`.
- [x] Optional Apple SpeechAnalyzer STT (ADR-008) — catalog `stt.apple-speechanalyzer`, macOS 26+, Prepare assets (not recommended).
- [x] Flip catalog `recommended` STT to Parakeet TDT 0.6B v3 (`docs/stt-ru-en-quality-note.md`).
- [x] Publish GitHub Release `v0.1.4` — Parakeet recommended + Apple SpeechAnalyzer + Models/Storage polish + `docs/github-release-notes-v0.1.4.md`.
- [x] Publish GitHub Release `v0.1.5` — Smart idle MLX cache clear + Storage Active/Unused + Smart+ RAM blurb + `docs/github-release-notes-v0.1.5.md`.
- [x] Out-of-process Smart cleanup helper (`CarrotTypeCleanupHelper`, ADR-009) — host no longer links MLX inference; helper exits after each Smart session.
- [x] Publish GitHub Release `v0.1.6` — OOP Smart cleanup + `docs/github-release-notes-v0.1.6.md`.
- [x] Publish GitHub Release `v0.1.7` — Status Capsule session chrome + `docs/github-release-notes-v0.1.7.md`.
- [x] Publish GitHub Release `v0.1.8` — idle menu bar icon `waveform.badge.microphone` + `docs/github-release-notes-v0.1.8.md`.
- [x] Optional Gemma 4 E2B cleanup package beside Qwen Smart/Smart+ (ADR-010).
- [x] Publish GitHub Release `v0.1.9` — optional Gemma cleanup + literal prompt + `docs/github-release-notes-v0.1.9.md`.
- [x] Public MIT distribution posture (ADR-011) — `LICENSE`, README branding/install notes; notarization not required for visibility.
- [x] Publish GitHub Release `v0.2.0` — Selection Transform bindings + bidirectional Translate (ADR-012) + `docs/github-release-notes-v0.2.0.md`.
- [x] Publish GitHub Release `v0.2.1` — custom DMG install window + `docs/github-release-notes-v0.2.1.md`.
- [x] Publish GitHub Release `v0.2.2` — Walkie-talkie dictation mode + `docs/github-release-notes-v0.2.2.md`.
- [x] Publish GitHub Release `v0.3.0` — local opt-in usage statistics (ADR-013) + `docs/github-release-notes-v0.3.0.md`.
- [x] Publish GitHub Release `v0.3.1` — hide DMG packaging folders (`.background` / `.fseventsd`) + `docs/github-release-notes-v0.3.1.md`.
- [x] Publish GitHub Release `v0.3.2` — Statistics character total + WPM above Bindings + `docs/github-release-notes-v0.3.2.md`.
- [x] Optional Parakeet Ultra STT beside v3 (ADR-006, FluidAudio 0.17.7). Catalog default stays v3.
- [x] Publish GitHub Release `v0.3.3` — optional Parakeet Ultra + `docs/github-release-notes-v0.3.3.md`.
- [x] Live dictation draft via offline re-transcribe preview (ADR-014) — Capsule adapts with full context; dynamic size; paste on stop via WAV; default off.
- [x] Publish GitHub Release `v0.3.4` — live draft + `docs/github-release-notes-v0.3.4.md`.
- [x] Live-draft Escape cancel → Copy capsule (non-empty preview, no paste; 5 s auto-dismiss; ADR-014 / F-004) — implemented on `feat/live-draft-cancel-copy`.
- [x] Settings → General: per-toggle caption hints (Walkie-talkie, clipboard retain, live draft + Escape Copy note).
- [x] Publish GitHub Release `v0.3.5` — live-draft cancel Copy + Settings hints + `docs/github-release-notes-v0.3.5.md`.
- [x] Live draft recorder-first session start (ADR-014 / F-004) — mic/WAV before Parakeet load; concurrent attach; cancel or a newer start invalidates the in-flight Parakeet `start` before it can publish (v0.3.6) — `feat/live-draft-recorder-first`.
- [x] Publish GitHub Release `v0.3.6` — recorder-first live draft + `docs/github-release-notes-v0.3.6.md`.
- [x] Secure Coding / OWASP Mobile Top 10 pass — checklist + supply-chain docs, helper path jail, MLX `hubRevision`, clipboard restore/copy, notarization prep (ADR-015) — `feat/secure-coding-hardening`.
- [x] Publish GitHub Release `v0.3.7` — security hardening + `docs/github-release-notes-v0.3.7.md`.
- [x] Storage UX — two-section pane + catalog-scoped HF download cache clear (`feat/storage-cache-ux`).
- [x] Publish GitHub Release `v0.3.8` — Storage cache UX + `docs/github-release-notes-v0.3.8.md`.
- [x] Parallel Wave Link unmute + live-draft language/silence fixes (ADR-007 / ADR-014) — `feat/unmute-live-draft-latency`.
- [x] Publish GitHub Release `v0.3.9` — unmute latency + live draft hygiene + `docs/github-release-notes-v0.3.9.md`.
- [x] Publish GitHub Release `v0.3.10` — last-result recovery, clipboard safety, persistent errors, helper transport hardening; all Debug manual checks accepted; verified Release DMG + `docs/github-release-notes-v0.3.10.md`.
- [x] Publish GitHub Release `v0.4.0` — Ultra-only STT, explicit preference migration, optional confirmed legacy-file cleanup; Debug manual checks accepted; clean Release DMG verified + `docs/github-release-notes-v0.4.0.md`.
- [ ] Optional: notarized GitHub Release (Apple Developer ID) — trust polish only, not a publish gate; prep scripts ready, credentials not yet available.

Status: **v0.5.0 self-signed/unnotarized DMG and signed update assets published** on GitHub Releases.

## Next focus (ordered)

The task breakdown, files, acceptance criteria, verification and ADR gates are in the [2026-11-09 improvement plan](superpowers/plans/2026-11-09-product-improvements.md).

Preserve existing useful features throughout these stages. Removing, hiding or reducing a feature requires specific user agreement; the agreed Ultra-only STT scope does not authorize removing other capabilities.

1. [x] **0.3.10 — Reliability:** clipboard ownership/restore, last-result recovery, visible session errors, robust cleanup helper IPC (R1–R4).
2. [x] **0.4.0 — Ultra-only dictation:** quality-note Result + catalog ADR, simplified model UI/runtime, explicit migration and optional legacy-weight removal (M1–M3). Qwen/Gemma remain for formatting/transform.
3. [x] **0.5.0 — GitHub app updates:** Sparkle ADR + explicit network sinks, signed update archives, appcast, update UI and staging upgrade verification (U1–U3). Published after Debug delivery, explicit publication authorization, clean Release and remote artifact/signature checks; independent manual TCC continuity remains unverified. First updater-enabled installation is manual; publishing is a separate instruction.
4. [x] **0.6.0 — Setup/settings:** X1–X3 published (26) after user Debug acceptance, clean Release and signed local/draft/public asset verification. Guided readiness/local trial, compact bindings, visible formatting fallback; all existing functions retained.
5. [x] **0.6.1 — Update presentation:** structured CarrotType release notes, styled signed inline Sparkle notes and offline installed-version What’s New with a persistent button/unread badge (N1–N3). [Task](specs/tasks/update-release-notes-ux.md). Published (27) after its own user Debug acceptance and clean Release/local/draft/public signature/digest verification. Independent interactive/TCC limits remain recorded.
6. [x] **0.6.2 — Maintainability:** C1–C2 released as (28) after explicit Debug/publication authorization and verified clean Release/DMG/signed draft/public assets. Hosted app checks and Debug CI compilation passed; hosted AIDOS explicitly skipped without private tooling access, local governance passed. [Task](specs/tasks/dictation-session-lifecycle.md), [checklist/evidence](debug-review-v0.6.2.md).
7. [x] **0.7.0 — UI/UX and brand:** D1/D2 discussion and D3 native UI, accessibility/confirmation, shared formatting and final carrot-microphone A delivered. Published (29) after signed Debug acceptance/explicit authorization, clean Release and local/draft/public signed-asset verification. Final-source hosted app checks/build pass; useful functions retained. [Task](specs/tasks/uiux-and-brand-refresh.md), [evidence](debug-review-v0.7.0.md).
8. **Optional trust:** when Developer ID exists — sign + `notarytool` + staple (`ops/deploy.md` / `notarize-dmg.sh`); sign both host and helper. Not a prerequisite to begin updater integration; unsigned upgrade/TCC behavior must be tested.
9. Post-v1 spikes when useful (`docs/research-post-v1-spikes.md`): Sotto cleanup, Qwen3-ASR, etc.

## In progress / on branch

- `feat/native-ui-brand-0.7`, PR #25: 0.7.0 (29) published from `v0.7.0` / `2bb5555`; reviewed native interface A and final carrot-microphone A. Source CI passed; final documentation-only closeout leaves app/workflow unchanged. Initial exploration and subsequent alternatives retained.

- `refactor/dictation-session-lifecycle`, PR #24 merged: 0.6.2 (28) published from tag `14dacf3` after authorized Debug and verified Release/assets. CI-only correction handles private AIDOS without publishing tooling or installing broad credentials; hosted app checks and Debug compile passed (run `42815581126`). Next: 0.7.0 UI/UX/logo discussion.

- `feat/update-release-notes-ux`, PR #23: 0.6.1 (27) published after accepted Debug and verified Release/assets (`docs/debug-review-v0.6.1.md`). Planning commits retained. Next: 0.6.2 lifecycle, then 0.7.0 UI/UX/logo.
- Previous `feat/setup-and-settings-polish`, PR #22 merged: X1–X3 released as v0.6.0; acceptance/release evidence in `docs/debug-review-v0.6.0.md`. Unrelated local research/cache files remain untouched.

## Near-term polish candidates (if release is blocked)

Small, user-visible fixes that do not expand scope:

- [x] Settings sidebar panes (General / Setup / Models / Storage) + Status header + chrome polish — `docs/superpowers/specs/2026-07-23-settings-sidebar-design.md` (shipped in v0.1.3).
- [x] Default hotkey ⌥/ (shipped in v0.1.3; Reset in Settings if an old chord was saved).
- [x] Status Capsule session chrome (Listening → Understanding → Writing → Inserted) — `docs/superpowers/specs/2026-07-24-status-capsule-design.md` (replaces notch REC/waveform island).
- Historical Whisper Small / Turbo download validation retired by ADR-016 in 0.4.0; no longer a current release task.
- Menu-bar remaining-hints refresh after language change (if any stale copy remains).
- [x] Recommended STT is Parakeet (first-run CTA targets Parakeet when not Ready).
- [x] Optional Gemma 4 E2B formatting package (ADR-010) — download / Make active / Delete beside Smart/Smart+.
- [x] Walkie-talkie / hold-to-talk dictation mode (Settings toggle, default off; same dictation hotkey).
- [x] Local opt-in time-saved statistics (ADR-013) — Settings → Statistics; month estimates; WPM default 50; per-binding transform counts (shipped in v0.3.0).
- Sparkle app updates shipped in `0.5.0` (U1–U3), with native check action replacing the old Releases link. Released with the maintainer’s explicit authorization. Developer ID/notarization remains separate.

## Post-v1 research spikes (no runtime yet)

- **Cleanup:** Sotto LFM2.5-350M MLX (EN dictation cleanup, low rewrite) vs Qwen3 1.7B for RU.
- **STT quality tier:** Qwen3-ASR 0.6B MLX beside Ultra (research only; new runtime/offerings require an ADR).

### 0.7.0 final brand/release authorization

Maintainer accepted the UI and selected the original carrot-microphone A after a second icon comparison, explicitly instructing «публикуй тогда версию». Plain geometric carrot superseded; concept history retained. Final icon Debug rebuild and clean Release, signed update/DMG verification are in progress before publication. No authorization is inferred for future versions.

## 0.7.0 published — 2026-11-10

Maintainer accepted Debug UI and explicitly selected the original carrot-microphone A from the second comparison, then authorized publication: «оставляем изначальный / согласен / публикуй тогда версию». Stable/latest **0.7.0 (29)** published from tag/source `v0.7.0` / `2bb5555`, PR #25. Final signed Debug and fresh clean Release/DMG pass; signed ZIP/feed and downloaded draft/public assets pass signatures, metadata, lengths, URLs and exact local byte hashes. Anonymous stable feed/archive match. Native Sparkle probe using isolated build-28 host found the live update without installation. Isolated candidate-code A28→B29 installer and negative scenarios passed; not independent historical-binary/TCC proof. Final-source hosted app CI passed (runs `42828743848` and `42828835461`); private hosted AIDOS explicitly skipped, local validate/trace/review passed. No user installation/data replacement, key export, new engine/dependency/trust or feature removal. Full independent device/VoiceOver/TCC/network checks remain unverified. Artifact hashes: `docs/github-release-notes-v0.7.0.md`; acceptance/limits: `docs/debug-review-v0.7.0.md`. Next: collect feedback; no further implementation stage selected. Later releases retain their own Debug/manual/publication gate.

## 0.8.0 — post-dictation rules and theme (quality rework required)

Next focus: [R1–R4 completion proposal](superpowers/plans/2026-11-10-formatting-rework.md), requested after the real Gemma trial failed acceptance. Acceptance cases/ADR → deterministic word/case/final-period controls → separately assessed business style and stage outcomes → signed Debug/manual acceptance. Proposal only; no new implementation claimed. Safe Light fallback is not successful rule compliance. Preserve other 0.8 work/settings/functions; stable remains 0.7.0 and no publication is authorized.

Maintainer confirmed Qwen3 0.6B + Gemma, requested System/Light/Dark and authorized the nearest stage. P1–P3 implemented: catalog compatibility/ADR-018, shared rules/purpose-v3/budgeting/integrity checks and safer Light, General controls/text-only trial/theme. P4 local production/native regressions and installed-Gemma synthetic evaluation run; Debug 0.8.0 (30) prepared for manual review. Existing models/data/features retained. Qwen absent (no hidden download), full comparative latency/RAM/quality and interactive system-theme/VoiceOver/device/TCC checks remain unverified. Gemma still inconsistently follows self-correction/paragraph rules; observed protected-literal losses are rejected to visible Light fallback. [Task](specs/tasks/dictation-rules-and-theme.md), [evidence/limits](debug-review-v0.8.0.md). No 0.8 release authorization; 0.7.0 remains stable.

## Deferred — GigaAM v3 research (historical proposed number, not the 0.9.0 Dynamic Island release)

**Deferred at maintainer request on 2026-11-10; no target version/date.** The 0.9.0 number is now used by the Dynamic Island release; GigaAM remains deferred and is **not** part of it. Keep research/security findings for a future explicit resumption; do not proceed to downloads, runtime spike or integration automatically.

Historical proposal: Maintainer requested alternatives to Ultra as a separate stage/version after 0.8.0. [Current-source research and S1–S4 plan](2026-11-10-dictation-alternatives.md): maintainer subsequently narrowed the stage to **Ultra vs GigaAM v3 only**. Assess v3 E2E CTC/RNNT native feasibility, Russian quality/latency and mixed-language limitations; other ASR families and GigaAM Multilingual are outside active scope. No measured winner, runtime change, weight download or release yet. Ultra remains default; target at most one extra offered engine only after demonstrated benefit, user direction and Accepted ADR replacing the relevant ADR-016 constraint. Benchmark → discuss tradeoff/select → native integration → signed Debug/manual/explicit publication gate. 0.8.0 keeps postprocessing/rules/theme separate.

0.9.0 architecture feasibility: [GigaAM static/API check](2026-11-10-gigaam-architecture-fit.md), upstream SDK `95bd42a` (29 sources) typechecks against current Debug dependencies, MLX 0.31.6/macOS 14 manifest compatible. Main pipeline/session/delivery architecture can remain; routing/catalog and helper/cancellation/live-draft/longform integration still required. No full resolve/link/inference or measured quality/memory claim.

0.9.0 provenance/security follow-up: [third-party GigaAM port assessment](2026-11-10-gigaam-provenance-safety.md), conversion not independently reproduced; SDK model path confinement missing in a synthetic fixture, parser bounds review required. Add pinned official-source/reproducible conversion, asset allowlist/hash/path/bounds verification and isolated offline checks to S1. No weights downloaded, no security acceptance; helper process is not a sandbox.

### 0.8.0 Debug feedback — System theme

Maintainer reported that returning from forced Light/Dark to System did not visually apply. Reproduced in an isolated native SwiftUI host: AppKit/window reset to inherited appearance while SwiftUI retained Light. Removed the duplicate preferredColorScheme override; NSApplication appearance now owns the full theme. Native Settings-host regression checks rendered environment across repeated Light/Dark → System without remount; rebuilt signed Debug supplied in `dist/.builds.noindex/CarrotType-0.8.0-Theme-Fix/CarrotType.app`. Initial source hosted CI passed ([42868789703](https://github.com/kestgalax/carrottype/actions/runs/42868789703)); fix-source CI/manual recheck pending. Stable still 0.7.0, publication not authorized.

### 0.8.0 Debug feedback — Settings scrollbar

At the maintainer's request, hide the outer window scrollbar in every Settings Form (including Welcome/Details), keeping scrolling and nested text-editor indicators. Use SwiftUI `.scrollIndicators(.never)` for the outer Forms; `.hidden` still shows the native track under the current system preference. Text editors explicitly use automatic visibility. Debug compiled; isolated native RU/EN/light/dark layouts and scroll-container inspection verify hidden outer indicators with a still-changing content offset. No global macOS preference or content/navigation change. Current signed app: `dist/.builds.noindex/CarrotType-0.8.0-UI-Review/CarrotType.app`. Theme-fix hosted CI passed ([42874592078](https://github.com/kestgalax/carrottype/actions/runs/42874592078)); scrollbar-source CI/manual review pending. No publication authorization.

### 0.8.0 Debug feedback — combined Gemma rules

Maintainer requested rechecking four free-text rules (remove ну, no last full stop, lowercase, business tone), then supplied a text for local testing. Actual AppState.runFormattingTrial with installed Gemma confirms rule delivery; short rules apply partially, while combined/style edits remain unreliable and may lose punctuation/intent. Corrected conflicting prompt priority and made explicit style intent possible under content guards; rejected few-shot variants that contaminated unrelated rules. Added conservative existing-question-mark loss rejection and actual-mode/prominent fallback UI. Local production/native/build checks and real model trials recorded in `docs/2026-11-10-formatting-quality-0.8.0.md`; no claim that the four-rule combination is fixed. Raw maintainer text is not committed.

Open quality decision before relying on arbitrary combined rules: consider explicit structured controls for word deletion/case/final punctuation, with model-based tone separately assessed; no ad-hoc parser of natural-language rules or new engine selected. Signed Debug/manual and separate release authorization remain pending.


### 0.8.0 R1–R4 progress — exact controls delivered for review

R1/R2: backward-compatible persisted word/lowercase/final-period controls, shared pre/post processing under Off/Light/model/fallback, protected fragments and empty output. Typed failures and separate tone/unchanged/generated statuses; original transform error contract retained. Added real-AppState synthetic opt-in Gemma diagnostic and production/native regressions. Signed Debug app: `dist/.builds.noindex/CarrotType-0.8.0-Rules-Fix/CarrotType.app`; archive SHA-256 `dd2abeccc9993fa91c0b82a66dde9178cdbbbd8f0ab5c2bec706639c4f85a31b`. Old app installation and potentially running earlier Debug copies untouched.

R3 evaluated two prompt candidates: held-out RU restyling improved, but unchanged wording and rejection persist; supplied maintainer message produced an invented extra question, now rejected specifically for tone. Exact controls survive its Light fallback. No four-rule/style acceptance claim, no private text committed. R4 local build/signatures/native/layout/regressions/governance passed; hosted CI/manual review pending. Next: review exact-control Debug and resolve business-tone quality before declaring 0.8 release-ready. No new models/runtime/download/network/trust or useful-feature removal.


### 0.8.0 Debug addition — first sentence starts lowercase

At maintainer request add independent first-letter lowercase, default off/backward-compatible. Changes only the first letter after word/model/base/fallback processing; other letters and later sentence initials retain case. Protected leading code/link/technical data is untouched. Full-prose lowercase has priority; UI explains/disables redundant control without clearing it. Production tests cover RU/EN/quotes/newlines/emoji/digits/protected starts/persistence/precedence and Off/Light/fallback; Debug compiled. New signed review app: `dist/.builds.noindex/CarrotType-0.8.0-First-Lowercase/CarrotType.app`, leaving potentially running earlier review app untouched. Previous source d02c1e4 hosted CI passed (42888614542 and 42888536100); this addition has separate checks. No publication or whole-version manual acceptance inferred; business-tone quality remains open.


### 0.8.0 manual acceptance and publication authorization

After testing the exact controls and first-sentence initial option, maintainer instructed «ок, пока остановимся, хорошо получилось, давай релизить». This accepts the current signed Debug 0.8.0 (30) and authorizes publication of its current scope. Known business-tone limitations were disclosed before acceptance; retain the experimental/off-by-default control and do not claim R3 semantic quality passed. Earlier release-readiness blocks describe the pre-acceptance state; the maintainer now accepts this scope/limitation for release. Freeze application source at 0edde77; only release evidence/docs follow. Clean Release, signed local/draft/public asset verification and final-source CI remain required before publication. No authorization for later versions inferred.


## 0.8.0 published — 2026-11-11

Maintainer accepted the signed first-sentence Debug and authorized release: «ок, пока остановимся, хорошо получилось, давай релизить». Stable/latest **0.8.0 (30)** published on 2026-11-11 from tag/source `v0.8.0` / `819286a` (application code `0edde77`), PR #27. Known business-tone failures remain disclosed/experimental/off by default; release acceptance is not a semantic quality pass. Fresh clean Release arm64, signed host/helper/Sparkle, mounted DMG/layout/background, no bundled weights and real installed-Gemma Release helper smoke passed. Local governance passed; hosted regressions/Debug/actual native checks passed ([42891053801](https://github.com/kestgalax/carrottype/actions/runs/42891053801), [42891040649](https://github.com/kestgalax/carrottype/actions/runs/42891040649)); private hosted AIDOS explicitly skipped. Signed ZIP/feed and downloaded draft/public artifacts passed digests, signatures, lengths, identity/URLs; anonymous latest feed/archive match. Isolated A29→B30 install and negative cases passed; public native Sparkle probe found 0.8.0 from isolated build-29 metadata without installation. No user app/profile/model replacement or private-key export. Full independent device/TCC/VoiceOver/network and Qwen comparison remain unverified. Hashes: `docs/github-release-notes-v0.8.0.md`. Stop feature iteration per maintainer; collect feedback, no next stage selected; GigaAM stays deferred.


## 0.8.1 — launch at login (Debug review)

Maintainer requested a small startup patch for restart/power-on. Implemented opt-in General switch via native SMAppService.mainApp (ADR-019), truthful macOS enabled/pending/error status, refresh on General appearance/app activation and native settings action. No shadow saved Boolean or automatic registration; installation guard prevents disposable/DMG review paths from being registered. Existing entries can still be explicitly removed after moving an app. No helper/LaunchAgent, recording on login, model/runtime/dependency/network/trust change or useful-feature removal. `verify-launch-at-login.sh` exercises injected system adapter/policy without modifying real login items; Debug compiled. [Task](specs/tasks/launch-at-login.md), [manual checks/evidence](debug-review-v0.8.1.md). Installed-app self-signed registration and actual relogin/restart remain unverified until maintainer checks. Revised signed Debug accepted for publication by maintainer («публикуй»); clean Release and artifact verification in progress. Stable remains 0.8.0 until publication.


## 0.8.1 publication closeout

Maintainer accepted the revised signed Debug and instructed «публикуй». Stable/latest **0.8.1 (31)** published on 2026-11-11, tag/source `v0.8.1` / `d8e166b` (application code `fe2e9bc`), PR #28. Opt-in native launch at macOS sign-in lives at the bottom of General without persistent hints. Clean Release arm64, signed host/helper/Sparkle, final mounted DMG/resources/metadata/no weights and ZIP/feed signatures passed. Initial DMG creation returned Resource busy; checksum-verified 0.8.0 filesystem template reused with unchanged layout/background. Local governance and hosted final-app regressions/Debug/native checks passed (42983616038, 42983623123); private hosted AIDOS explicitly skipped. Isolated candidate-code A30→B31 install and negative checks passed, not historical-binary or TCC proof. Downloaded draft/public files matched digests/signatures/length/identity/URLs; anonymous latest feed/archive matched. Native isolated build-30 Sparkle probe found the live update without installation. No user installation/profile/model/login-item replacement or private-key export. Individual actual reboot/system-approval results were not enumerated; independent device/TCC/VoiceOver/network checks remain unverified. Hashes: `docs/github-release-notes-v0.8.1.md`; evidence: `docs/debug-review-v0.8.1.md`. Next: collect startup feedback, no further stage selected; GigaAM remains deferred. Later releases retain their own Debug/manual/publication gate.


## 0.8.2 — cumulative release notes (Debug review)

Implemented immutable bundled 0.6.1–0.8.1 history, offline previous-installed-build range persisted through relaunch/read, grouped native notes and explicit incomplete coverage. Signed inline Sparkle HTML filters installed/older notes through its documented native build marker and CSS; existing clients supported, unknown builds see available history/start. Current JSON schema/GitHub Markdown retained; no new dependency/network/trust/installer or dictation changes. Swift/Python range/escaping/schema tests, actual AppState regressions and Debug passed. Native pinned Sparkle WK with content JS disabled verified builds 31/27/26/unknown; native RU/EN light/dark sheet images inspected. Signed Debug and focused checklist: [review](debug-review-v0.8.2.md); [task](specs/tasks/cumulative-release-notes.md). Isolated signed A31→B32 installer and offline/tampered-feed/corrupt-archive/no-new-version checks passed; local governance passed; interactive/VoiceOver/TCC manual review remains. No publication authorization for this patch; stable 0.8.1.


## 0.8.2 publication closeout

Maintainer accepted the signed Debug and instructed «можно опубликовать». Stable/latest **0.8.2 (32)** published on 2026-11-11, tag/source `v0.8.2` / `62082f6` (application code `4f85180`), PR #29. All skipped structured release notes (history since 0.6.1) are grouped by release offline and in signed inline Sparkle HTML, using its native installed-build CSS marker; unknown/incomplete coverage is explicit. Clean Release arm64, inside-out signed host/helper/Sparkle, final read-only mounted DMG/resources/current+history/no weights and signed ZIP/feed passed. Finder layout automation denied (-1743); checksum-verified 0.8.1 installer filesystem reused with unchanged layout/background. Signed archive and both feed locales contain the same six release records; actual native pinned WK on signed-feed HTML filters builds 31/27/26/unknown with content JS disabled. Local governance and hosted final-app regressions/Debug/native checks passed (42995366888, 42995404697); private hosted AIDOS explicitly skipped. Isolated candidate-code A31→B32 install and negative checks passed, not historical-binary or TCC proof. Downloaded draft/public assets match local digests/signatures/length/identity/URLs; anonymous latest feed/archive match. Native isolated build-31 Sparkle probe finds the live update without installation. No user installation/profile/model/login-item edits or private-key export. Temporary indexed packaging copies removed after verification; retained app is noindex. Individual manual results not enumerated; full independent interactive/device/TCC/VoiceOver/network verification remains limited. Hashes: `docs/github-release-notes-v0.8.2.md`; evidence: `docs/debug-review-v0.8.2.md`. Collect feedback; no next stage selected, GigaAM deferred. Later releases retain separate Debug/manual/publication acceptance.

## Dynamic Island settings — implementation for review (no version assigned)

Maintainer approved the Codex design («согласовываю, давай делать мне нравится») and OpenCode implemented D1–D3 on the fresh main-based `kestgalax/dynamic-island-implementation` Orca worktree from `d0a4058`, including the authoritative spec commit `0b3e27c`. A new Settings pane directly after General owns `carrottype.dynamicIslandMode` (Full default for absent/invalid, Minimal, Menu bar only). The live-draft switch moved with its exact key/value, stays visible but disabled outside Full, and restores its saved choice. Session mode and effective preview are captured at start; Minimal/Menu-only make zero preview calls and have no Escape draft Copy, while stop still uses the WAV → STT → formatting → paste path. Transform processing/results and paste-failure recovery stay full in every mode; suppressed panels expose the last Light fallback in the menu and Details. Review fixes R1–R3 (`0908750`) make the preview follow the selected mode with shared production visuals, use a vertical RU/EN selector, keep the approved **Dynamic Island** name in both languages, and prove the actual whole 720×520 Settings shell with Dynamic Island selected plus bottom-scroll reachability in RU/EN light/dark and all modes. Shared production policy plus actual AppState/coordinator fake-adapter tests, existing lifecycle/setup/reliability/catalog checks, offscreen snapshots and a new signed arm64 Debug app are delivered under `dist/.builds.noindex/Dynamic-Island-Debug-R1R3-2026-11-11`. No engine/model/network/catalog/storage/history change, no version bump and no publication authorization. Real notch/external display/fullscreen, VoiceOver and menu-bar-auto-hide checks remain manual; [implementation/evidence](debug-review-dynamic-island.md). Codex review is the next gate.


## 0.9.0 — Dynamic Island feature release (draft prepared)

Maintainer accepted the delivered signed Debug and authorized publication: «можно публиковать»; individual manual outcomes were not enumerated. Application source/behavior is frozen at `0908750`; version/build 0.9.0 (33), the 0.8.2 ReleaseNotes record archived unchanged into immutable history, RU/EN notes, clean arm64 Release, DMG, signed ZIP/appcast and isolated A32→B33 staging are prepared. The normal DMG script hit the documented Finder `-1743` limitation, so the checksum-verified 0.8.2 filesystem template preserved layout/background/Applications link; mounted app/helper/MLX/identity/no-weights checks passed. No engine/model/network/catalog/preference/install/login-item changes; GigaAM remains deferred. Draft release ID `441884470` (tag `v0.9.0`, source `d97f6c2`) is verified and pending coordinator final gate; it is **not** published. PR [#30](https://github.com/kestgalax/carrottype/pull/30) and hosted macOS checks passed in [run 43048767504](https://github.com/kestgalax/carrottype/actions/runs/43048767504) and final [run 43050922068](https://github.com/kestgalax/carrottype/actions/runs/43050922068). Stable/latest remains 0.8.2 (32). See [release notes](github-release-notes-v0.9.0.md) and [review evidence](debug-review-v0.9.0.md).


## 0.9.0 publication closeout — 2026-11-11

Maintainer accepted signed Debug and instructed «можно публиковать». Stable/latest **0.9.0 (33)** published after Codex final gate. Tag `v0.9.0` / `d97f6c2`, accepted app behavior `0908750`, version/notes metadata `c6f801e`; PR #30 merged as `8dccb00`, final-source CI `43052628002` passed (`4f37b5e`). Clean arm64 Release, checksum-verified 0.8.2 installer-template fallback (Finder -1743), mounted DMG/helper/MLX/no weights, signed ZIP/feed, immutable notes archive, isolated A32→B33 plus negatives, downloaded draft and anonymous public byte/signature/length/identity/URL checks passed. Native isolated build32 Sparkle found the live update without installation. Python public verification used the system CA bundle after its default environment lacked a chain; no TLS bypass. GitHub connector merge403 was handled through authorized gh CLI. No user app/profile/model/login-item replacement or key export. Real-device/TCC/VoiceOver/fullscreen/network limits remain; individual manual results not enumerated. Notes/hashes: `docs/github-release-notes-v0.9.0.md`, evidence `docs/debug-review-v0.9.0.md`. Collect feedback; GigaAM deferred. Separate typing-speed calibration is a Codex proposal pending agreement, not included or implementation-authorized.


## Typing-speed calibration — implementation for review (no version assigned)

Maintainer approved the revised design with three levels and local prompt variation
(«отлично, мне нравится, давай реализовывать»). T1–T4 are implemented on a fresh main-based
`kestgalax/typing-speed-test` Orca worktree, preserving 0.9.0 behavior and the published
Dynamic Island release. The authoritative spec is
[docs/specs/tasks/typing-speed-test.md](specs/tasks/typing-speed-test.md); ADR-013 is amended for
the RAM-only, explicit-Apply calibration.

Delivered: compact **Measure…** beside the existing Statistics WPM Stepper; native 600×390 sheet
in the real 720×520 Settings shell; RU/EN independent text; Easy/Medium(default)/Advanced
original local corpora with a seeded injectable PRNG; one 30 s attempt from the first committed
grapheme; per-character feedback and timed result; explicit **Use N WPM** only; no accuracy
threshold and no silent clamp; no stats/model/mic/Accessibility/network dependency. The test
reserves the install gate only while running, suspends only CarrotType hotkeys by token while
its input owns focus, and releases both exactly once on completion/cancel/close/deactivation/
sleep/quit/install. No attempt text/keys/result/seed is persisted.

Verification: production model fixtures for all 3×2 modes, metric/deadline/correction/NFC/IME/
refill/range fixtures, actual AppState/hotkey/gate/native-input fakes, 20-cycle cleanup,
existing setup/lifecycle/reliability/usage/Dynamic Island regressions, native whole-Settings+
sheet snapshots, local governance and a signed arm64 Debug app (`af39ec2`). Measured corpus 15,359 UTF-8
bytes; model event processing 13.88–19.22 ms per 650 committed graphemes (0.021–0.030 ms/event).
Codex review and maintainer manual acceptance remain; no merge, push, version bump or publication is authorized. Evidence/limits: [debug review](debug-review-typing-speed-test.md).

### Typing-speed R1/R2 review fixes — 2026-11-11

Codex changes requested resolved without redesign. R1: Start no longer calls focus before the
armed/running branch has mounted `TypingTestInputView`; the model publishes a token, the field
focuses once after real window attachment (one deterministic main-loop hop, stale-token safe),
and a failed `beginRun` rebuilds a fresh engine/prompt so Start is retryable. R2: the custom
prompt view exposes the full reference text as accessible value with separate typed/prompt
progress. A new actual `NSHostingView`/`NSWindow` regression mounts the real sheet in Ready,
invokes production Start, asserts native first responder, commits a grapheme and verifies
Running/gate/timer/hotkey restoration through Repeat/Cancel. Evidence:
[review findings](specs/reviews/typing-speed-test.md), [Debug review](debug-review-typing-speed-test.md).
New signed Debug: `dist/.builds.noindex/Typing-Speed-Debug-R1R2-2026-11-11/CarrotType.app`
(prior app preserved). Codex re-review approved the R1/R2 fixes and real-window regression;
independent diff/signature checks passed. Next: maintainer live typing/IME/VoiceOver acceptance
of the delivered Debug, then integration and the already approved settings reorganization
(direct Orca ZCode/GLM-5.3 implementation, Codex design/review). No merge, push, version bump
or publication has occurred.

## 0.10.0 — typing-speed release (draft prepared)

Maintainer accepted the delivered Debug and explicitly authorized publication:
«мне нравится, можем публиковать». Individual device/IME/VoiceOver/TCC results were not
enumerated; those limits remain. Application behavior/source is frozen at `1736262` (accepted
R1/R2); only version metadata 0.10.0 (34), notes/history and documentation change. The
published 0.9.0 `ReleaseNotes.json` was archived unchanged into immutable history (33→27) and
RU/EN notes were authored from the bundled single source. Dynamic Island remains untranslated;
GigaAM and the settings reorganization are not part of this release.

Release base is fetched main `58bdca2`; latest stable remains 0.9.0 (33). Clean arm64 Release,
checksum-verified 0.9.0 installer-template fallback (Finder `-1743`), mounted app/helper/MLX/
identity/no-weights, signed ZIP/appcast and isolated A33→B34 plus offline/tampered-feed/
corrupt-archive/no-new-version staging passed. `docs/debug-review-v0.10.0.md` records exact
hashes and the candidate-code fixture limits; `docs/github-release-notes-v0.10.0.md` is the
release body. PR [#31](https://github.com/kestgalax/carrottype/pull/31) targets `main`; tag
`v0.10.0` is `3b14844`; draft release ID `442184838` contains byte-verified DMG/ZIP/appcast.
Hosted `macOS checks` run `43096217758` remained queued with zero jobs because of the external
GitHub Actions major outage (incident `dvy0t3mvh1lg`); no green CI is claimed and no duplicate
run was created. Nothing is merged or published by this preparation; required hosted CI and
publication remain the coordinator's already granted final gate.


## 0.10.0 publication closeout — 2026-11-12 (Moscow)

Maintainer accepted the delivered Debug and explicitly authorized publication: «мне нравится, можем публиковать». Stable/latest **0.10.0 (34)** published at 2026-11-11T21:09:29Z (00:09 Moscow, November 12). Accepted application code `1736262`, metadata `7c1dfdc`, immutable tag/source `v0.10.0` / `3b14844`; final premerge head `99a7bbc` differs from the tag only in documentation. PR #31 merged as `bd387d8`. Final-head hosted macOS checks **43099456972 passed** (5m46s); private hosted AIDOS explicitly skipped, local validate/trace/review passed.

Correction to preparation-era statements: the docs-only `99a7bbc` push automatically created a second CI run; earlier run 43096217758 was superseded. Thus the prior “no duplicate run” statement is incorrect. GitHub Actions major outage delayed scheduling; final-head CI subsequently succeeded. No workflow/runner bypass or unverified CI success was used.

Coordinator independently checked PR/head/tag/application-source freeze and successful final-head CI, reran authenticated draft signature/identity/version/length/URL gate, merged the exact checked head, and published the already verified draft. Post-publication `verify-update-release.py --published` passed public latest/archive signatures, metadata, URLs and asset digests. Native resolved Sparkle CLI with isolated manual-A build33 identity and production public key probed the live HTTPS latest feed: exit0, update available; probe only, no installation (log `dist/public-native-0.10.0.log`). DMG/ZIP/feed hashes remain those recorded above. Self-signed/unnotarized posture, candidate-code fixture and independent device/IME/VoiceOver/TCC limitations remain. No installed app, user preferences/models/login items or private keys were changed/exported.

Next authorized work: settings reorganization (General, Dictation including formatting, Text actions) on a new branch/worktree from updated main, via **OpenCode 2** under the maintainer’s latest instruction «давай тогда через opencode продолжим». Codex retains design/review. Direct ZCode readiness did not work; do not claim it is executing. No publication authorization for that future version is inferred.

## Settings organization — implementation for review (no version assigned)

The maintainer had approved the Codex proposal («ок, мне нравится, тогда после интеграции теста
печати, переходим к этому изменению»); the typing-speed dependency is satisfied by published
0.10.0. Implemented S1–S4 on a fresh main-based `kestgalax/settings-organization` worktree from
`origin/main` `22536e7`, preserving the authoritative spec/history from `design/settings-organization`.

Sidebar order is now **General / Dictation / Text actions / Dynamic Island / Setup / Models /
Storage / Statistics**. General keeps language, theme, updates and launch-at-login (last);
Dictation keeps the same shortcut/PTT/clipboard controls and the same Ready-only formatting
selector plus exact rules, model preferences/My Rules and trial; Text actions keeps the same
Translate/Custom bindings. No ninth pane, no runtime/model/prompt/dictation/transform/statistics/
updater/trust/network/dependency/default/history change, no new saved values, and no automatic
download. The 200 pt sidebar, 720×520 minimum and General-if-ready/Setup-if-not-ready default are
unchanged; only the navigation list can scroll while Details/version/What’s New stay pinned.
Departing a pane cancels chord capture and restores registration; leaving Dictation cancels an
in-flight text trial through the existing gate teardown, while language/theme changes do not
remount or cancel it.

Verification: full before/after control inventory, actual AppState/pane/trial/hotkey checks,
existing setup/formatting/lifecycle/Dynamic Island/typing-speed/launch/catalog regressions, native
whole-Settings RU/EN light/dark at 720×520 for all eight panes (including a scrolled Dictation
bottom), and a signed arm64 Debug app. [Spec](specs/tasks/settings-organization.md),
[evidence/limits](debug-review-settings-organization.md). Codex review and a separate manual/
publication gate remain; no merge, push, version bump or release.

## 0.11.0 — settings-organization release (draft prepared)

Maintainer accepted the delivered Debug and authorized publication («все ок, можно публиковать»),
correcting the version to **0.11.0 (35)** because 0.10.0 (34) is already published. Application
behavior is frozen at `6cb6212`; metadata `a78d549` changes version/build, RU/EN notes, immutable
history (34→27) and documentation only. The eight-pane sidebar, preserved controls/defaults,
Ready-based starting pane, 720×520 minimum and pinned footer follow the accepted spec.

Clean arm64 Release, checksum-verified 0.10.0 installer-template fallback (Finder `-1743`), mounted
app/helper/MLX/identity/no-weights, signed ZIP/appcast and isolated A34→B35 plus offline/tampered-
feed/corrupt-archive/no-new-version staging passed. Notes, settings-organization/typing-speed/
formatting/Dynamic Island actual checks, relevant production regressions and local AIDOS
validate/trace/review passed. `docs/debug-review-v0.11.0.md` records exact hashes and the
candidate-code fixture limits; `docs/github-release-notes-v0.11.0.md` is the release body.
Hosted `macOS checks` 43112615078 passed on `3b561d9`; PR #32 merged as `b1ba27e`, tag `v0.11.0`
is `791603e`, and the post-publication public gate plus isolated native probe passed.
Stable/latest is 0.11.0 (35).

## Post-0.11.0 — update language and quit-install bugfix

Maintainer reported that the changelog/version description ignored the selected language and that
“download updates and install on quit” looked broken. [Task note](specs/tasks/update-locale-and-quit-install.md)
scopes a Debug-only fix: shared `AppLanguageCode` resolution for `L10n` and release notes, an
app-domain `AppleLanguages` bridge so Sparkle's standard window uses the in-app language on the next
launch (both appcast descriptions preserved, no JS), an explicit explanation for Sparkle's
checks→download dependency, and a quit path that drains active work instead of cancelling when an
install-on-quit is staged. Automatic checks/downloads remain opt-in and the standard install-on-quit
path never forces a relaunch. Evidence: [Debug review](debug-review-update-locale-quit.md). No
publication, version bump, DMG or GitHub release in this stage; the maintainer's separate
Debug/publication gate still applies.

## Smart microphone priority — implementation for review (2026-11-16, no version assigned)

The coordinator approved smart microphone failover; OpenCode implemented it on the fresh
main-based `feat/smart-mic-priority` worktree from `027dd52` (published 0.11.1). The single-mic
mental model is replaced by an ordered priority list (`carrottype.audioInputPriorityUIDs`): the
active input is the first connected preferred UID, disconnected UIDs stay for reconnect, and the
resolved device keeps writing `carrottype.selectedAudioInputID`. An existing single selection
migrates once into a one-entry list; normalized duplicates/empty values are ignored.

Core Audio device/default-input listeners refresh and re-resolve only while idle. A dictation or
setup trial freezes the device captured at start (`DictationSessionSettings.deviceUID`), so no
hot-plug can switch the microphone under recording, live draft, the optional meter or Wave Link
unmute (ADR-007 unchanged). Setup shows a native **Microphone priority** list with availability,
active/default state, up/down reordering and a short RU/EN explanation; the menu picker promotes the
chosen mic to the front. No new engine, dependency, network sink, system-default-input change or
ADR; no publication, version bump, DMG or PR.

Verification: `scripts/verify-smart-mic-priority.sh` (normalization, migration, ordered failover,
retention, promote, bounded move, defaults round-trip), the existing no-device regression scripts,
local governance where available, and an arm64 Debug build. Real USB hot-plug, Setup reorder by
mouse/VoiceOver and menu behavior remain a manual Debug check; the priority list can accumulate
stale UIDs by design because nothing is pruned automatically.
[Spec](specs/tasks/smart-mic-priority.md).

## 0.12.0 — smart microphone priority (release preparation, 2026-11-16)

Maintainer accepted the working behavior («отлично, теперь все работает») and authorized **release
preparation** for **0.12.0 (37)**. (A Motion companion was planned then waived at publish; Motion OS
tooling was later removed from the repo on 2026-11-17.) This stage was not publication:
stable/latest and GitHub Release assets remained a later coordinator gate.

Follow-ups committed on top of `ec05e11` before the version bump:

- **Usable-microphone model.** Core Audio enumeration now carries transport type, manufacturer and
  input channels. Wave Link virtual mixes count as usable only while physical Wave hardware is
  present, so an orphan `Voice`/`Stream` endpoint cannot pin failover or own the first dictation.
  An empty priority list is seeded once with the built-in mic by preference (built-in > USB >
  Bluetooth > other > virtual > aggregate, Continuity/iPhone demoted).
- **Dictation sheet.** The full ordered list moved out of the Setup form into
  `MicrophonePrioritySettingsSection` + `MicrophonePrioritySheet` (native `.sheet`, `List` +
  `onMove` drag reorder, RU/EN caption, Done). Dictation and Setup show only the active microphone
  and **Настроить…**; Setup keeps permissions, meter and Wave Link unmute. Design/mockups:
  [sheet design](superpowers/specs/2026-11-16-mic-priority-sheet-design.md),
  `docs/mockups/mic-priority-mockup-a-*.jpg`.
- **Settings focus after TCC.** While Settings is open the app joins the regular activation cycle
  (LSUIElement → regular) and retries a bounded focus restore after the microphone sheet; it
  returns to accessory activation when the last Settings window closes. No polling loop and no new
  permission.
- **Metadata.** `CFBundleShortVersionString`/`CFBundleVersion` 0.12.0 (37) in `project.yml` and
  `Info.plist`; `ReleaseNotes.json` rewritten for 0.12.0 with 0.11.1 archived unchanged into
  `ReleaseNotesHistory.json` (contiguous 37→27); [release notes](github-release-notes-v0.12.0.md)
  with a **Демо** placeholder that was later waived at publish («без демо»).

Verification for this stage: `verify-smart-mic-priority.sh` (adds Wave Link usability, seed
preference and the unusable-default failover case), `verify-release-notes.sh` (37→27 history,
RU/EN, safe render), arm64 Debug build, and the existing setup/lifecycle regressions. Real USB
hot-plug, sheet drag by mouse, VoiceOver and TCC focus outcomes remain a manual Debug check; the
DMG, staged update, GitHub Release assets and publication were not done in this stage.
