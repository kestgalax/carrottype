# Memory

Project memory lives in repository artifacts — not in chat transcripts.

## 0.13.0 combined translation/replacements release — 2026-12-01

The owner directly ordered a stable release of combined product commit `b5ac24a` (R7 history plus
the five exact-replacement commits) on a new worktree from published `origin/main` `5605671`.
Stable was 0.12.0 (37), so the next free feature version is **0.13.0 (38)**. The release ships the
optional Hy-MT3 Translate-only package, real MLX URLSession download progress and a Verifying phase,
personal exact replacements that never reach an LLM, and the full-row removed-words/replacement
editors. The production Release keeps `app.carrottype.macos`, the stable feed and the committed
Sparkle key; the isolated `CarrotType Test` profile/archive is not released. Release notes are
0.13.0 RU/EN with 0.12.0 archived unchanged into `ReleaseNotesHistory.json` (38 is current; history
37…27 is contiguous). Published stable/latest 2026-12-01T09:51:19Z from tag `v0.13.0` / `95dbb36`,
PR #43; DMG `0bb30084…bab06`, ZIP `548fff96…de5e63`, appcast `9bdc3714…11c9`. Public anonymous
bytes, version 0.13.0 (38), enclosure URL/length and both Sparkle signatures were verified.
ADR-012 has a separate 2026-12-01 amendment lifting only the Test-only gate for this release.
During CI, two test-harness issues were fixed without app changes: native SwiftUI host probes now
skip under headless `CI`, and the formatting harness disables Sparkle because direct `AppState`
construction otherwise showed the “Unable to Check For Updates” modal for a feed-less fixture.
Verification, hashes and limits are in `docs/release-evidence-v0.13.0.md` and
`docs/github-release-notes-v0.13.0.md`.

## Optional Hy-MT3 Translate-only package — 2026-11-25

Maintainer requested a separate test build that can translate a selection with Hy-MT3. Isolated
branch `kestgalax/hy-mt3-translation` from `5605671`; docs amendment first (`80f3a90`), implementation
`0f2dfc5`, UI fallback hint `8150eda`. Narrow ADR-012/018 amendment: one optional `cleanup.hy-mt3-1.8b-4bit` package through the
existing helper, explicit per-binding `specializedModelID`, never a `CleanupMode`, never Custom,
dictation, Smart or automatic fallback. `mlx-swift-lm` pinned 3.32.3 (mlx-swift 0.32.3), deployment
target unchanged at 14.0; one API fix for `Generation.rejectedToolCall`. Helper protocol v4 adds
`operation`/`targetCode`/`specializedModelID` and exact pinned-directory validation. Install validates
config/quantization/shard sizes/weight SHA-256 before Ready; relaunch avoids re-hashing 1 GB. Real
Swift smoke (six fixed synthetic cases) shows correct direction/EOS but retains semantic/gender errors
(«пропуска»→tickets, «Синий папка», «акт»→report); Gemma is better on 4/6, Qwen3 0.6B clearly worse.
Greedy is used; Tencent's sampling did not improve the fixed set. Signing: local signed Debug at
`dist/.builds.noindex/Hy-MT3-Debug/CarrotType.app` only; no version bump, tag, merge, push or
publication. Open: macOS 14 runtime, interactive UI/TCC/hotkey/capsule, real download/delete, cold
latency/peak memory, independent review and user quality acceptance. [Spec](docs/specs/tasks/hy-mt3-translation.md).

## Hy-MT3 review R2 — 2026-11-25

Independent review of `5605671..33e2eb6` requested changes. Fixed in a separate commit: a missing
explicit Hy choice now resolves to the binding's saved companion general mode (Gemma) before the
Smart/Gemma order, and a temporary fallback never rewrites `cleanupMode` while
`specializedModelID` stays saved. Hardened the pinned package: `LICENSE.txt`/`NOTICE` required,
affine quantization asserted, file symlinks/escapes rejected, BOS 120000/EOS 120020/pad 120002 and
template markers pinned offline. Cancel now forwards to the Hub task and normalizes the Xet
`-999` cancellation, so the UI reports not-downloaded without a Ready marker; a fresh-cache real run
cancelled after 3 s (9.6 MB partial), retried to Ready and deleted cleanly. The “Рекомендуется для
перевода” hint is deliberately retained (explicit user request; role hint, not a quality claim).
Fix commit `80722f2`; signed Debug in a new directory `dist/.builds.noindex/Hy-MT3-Debug-R2/`
(host SHA-256 `84191556…55bd`); the first Debug stays untouched for parallel testing.
Full evidence: `dist/.builds.noindex/Hy-MT3-Debug-R2/REPORT.md`. No publication/push.

## Hy-MT3 review R3 — 2026-11-25

R2 re-check approved the Debug and left one Low race: Cancel during the post-download SHA could
publish `.ready`/`.hub-revision` while the UI showed not-downloaded. R3 removes marker writes from
the background downloader and publishes readiness in one main-actor commit (`.ready` + pinned
`.hub-revision`) serialized with `cancelDownload`, bound to a per-package generation; SHA/validation
check cancellation per chunk; Cancel only acts on an active download and is a no-op after commit;
both markers are required for Ready; partial weights remain for explicit Retry. The download e2e now
sets a DEBUG-only validation delay and cancels exactly during validation, asserting no markers,
successful Retry, no-op cancel after commit and clean Delete. Restored the lost newline in
`CleanupHelperRequest`. Fix commit `9687e1c`; separate signed Debug:
`dist/.builds.noindex/Hy-MT3-Debug-R3/CarrotType.app` (host SHA-256 `1c46dbef…2108`); R1/R2
artifacts untouched. Full evidence: `dist/.builds.noindex/Hy-MT3-Debug-R3/REPORT.md`.
No publication/push.

## Hy-MT3 R4 — download progress from real URLSession bytes — 2026-11-25

Issue #8: a fresh 1 GB Hy cache showed 0 % for ~508 s because the only sources were the aggregate
Hub `Progress` and a disk estimate, while `URLSessionDownloadTask` keeps its body in a temporary file
until EOF. Each MLX attempt now creates its own foreground `URLSession`/`HubClient` through a factory
kept for `debug-profile-isolation` (#9) and samples that session's download tasks every 200 ms
(200/206 only, original repo path before the CDN redirect, current revision; a Range offset applies
only with a confirmed `Content-Range`; per-file maxima survive a task leaving `allTasks`; verified
same-revision files merge by path via max). `ModelManager` takes the maximum of session bytes,
aggregate Hub fraction and destination-only disk fallback, never their sum; the visible percent is
monotonic, published only on a changed whole percent, capped at 99 % until the Ready commit, and when
no honest denominator exists it shows bytes without a percent. Transfer ends in a distinct
`.verifying` phase before SHA/size validation; late callbacks are ignored; Cancel stays active through
verification; generation invalidation protects a newer Retry, which also waits for the old writer.
Comments/spec now say Retry is a new attempt and no partial-weight reuse is promised.

Evidence: loopback `--fixture-download` and real Hy HTTPS `--real-download-progress` runs and the R3
`--download-e2e` were completed on the build immediately before the last `ModelManager` edit; the
final tree has a successful arm64 Debug build and base check output only. The repeat e2e on the final
tree was interrupted after staging/signing the temporary app (no check output) and must be rerun in a
separate session. No merge, publication, push or production-ID artifact.


Maintainer asked to drop Motion OS from the CarrotType repo after 0.12.0 shipped without a demo
(«без демо»). Removed `motion/`, `motion.config.json`, `scripts/run-motion.mjs`,
`ops/release-motion.md`, `ops/motion-tooling.md`, the release-motion skill/symlinks, and related
pilot/design specs. Release lifecycle assets are DMG/ZIP/appcast only. No Swift/runtime change.

## 0.12.0 mic priority release preparation — 2026-11-16

Maintainer accepted the working smart-mic behavior («отлично, теперь все работает») and authorized
release preparation (not publication); a Motion companion was planned then waived at publish.
Follow-ups on `feat/smart-mic-priority`: Core Audio transport/manufacturer enumeration, Wave Link
virtual mixes usable only with physical Wave hardware, first-run seed preferring the built-in mic,
the priority editor moved into a Dictation/Setup compact row + native drag-reorder sheet, and
Settings focus restored after the microphone TCC sheet (LSUIElement → regular while Settings is
open). Bumped to **0.12.0 (37)** in `project.yml`/`Info.plist`; `ReleaseNotes.json` rewritten,
published 0.11.1 archived unchanged into `ReleaseNotesHistory.json` (contiguous 37→27). PR #41
merged; 0.12.0 published stable/latest without a demo mp4. No new ADR/engine/dependency/network
sink.

## Smart microphone priority — implementation for review — 2026-11-16

Coordinator approved ordered microphone failover; OpenCode implemented it on the main-based
`feat/smart-mic-priority` worktree from `027dd52`. `carrottype.audioInputPriorityUIDs` is the ordered
preference (first connected UID wins, disconnected UIDs stay for reconnect); the legacy
`carrottype.selectedAudioInputID` migrates once into a one-entry list and keeps receiving the
resolved active UID. An empty preference is seeded once with the resolved default. Core Audio
device/default-input listeners re-resolve only while idle; `AppState` suspends auto-switch for the
whole session, preserving the frozen `DictationSessionSettings.deviceUID` for capture, live draft
and Wave Link unmute (ADR-007). Setup originally showed ordered rows with explicit up/down
reordering and RU/EN copy (later superseded by the 0.12.0 compact row + drag-reorder sheet); the
menu promotes the chosen mic. No new ADR, engine, dependency, network sink or publication; real
hot-plug/VoiceOver remains a manual Debug check.
[Spec](docs/specs/tasks/smart-mic-priority.md).

## AIDOS private, no public promo — 2026-11-12

Maintainer decided AIDOS is private maintainer tooling only, not a product to advertise through CarrotType. Public README cross-promo removed; schema/domains/`contractVersion: 2` stay skipped for now. Internal `.aidos` / `AIDOS_ROOT` / `ops/tooling.md` pin remain for local governance. Product focus resumes on CarrotType.

## AIDOS tooling pin — 2026-11-12

After AIDOS PR #2 landed on `main` (`be33ba2`) and CarrotType pilot PR #35 merged, maintainer authorized a tooling pin: CI checks out that AIDOS commit into `.aidos` and runs `npm install`; local launcher uses `AIDOS_ROOT` or `aidos` on PATH and no longer defaults to sibling `../AIDOS`. Pin and upgrade steps live in `ops/tooling.md`. No Swift/version/DMG/feed change; `schema` / `contractVersion: 2` remain deferred.

## AIDOS pilot migration — 2026-11-12

Maintainer authorized a reversible AIDOS governance/template pilot on the separate branch `kestgalax/aidos-pilot-migration` from published `origin/main` `c26fc7f` (0.11.1/36). Only future-artifact templates and additive guidance were refreshed; `.ai/memory.md`, custom privacy/trust/release gates and all ADR/feature/review history were kept, `contractVersion` stays 1, and no Swift, version, DMG, feed or publication change exists. The pilot used `AIDOS_ROOT` against AIDOS tip `74a4d8b`; permanent pin followed in a separate PR. Evidence: `docs/debug-review-aidos-pilot-migration.md`. Merged as PR #35.

## 0.11.1 published — 2026-11-12

Maintainer asked to review the locale/quit-install Debug fix and publish if acceptable. Coordinator accepted Debug `f0cff02` / evidence `7633120` and authorized **0.11.1 (36)** because stable was already 0.11.0 (35). Application behavior stayed frozen at `f0cff02`; release metadata `d719170` and evidence `5bc877b` change only version/build, `ReleaseNotes.json`/`ReleaseNotesHistory.json` (published 0.11.0 archived unchanged, contiguous history 35→27) and documentation. Stable/latest 0.11.1 (36) published 2026-11-12T00:10:38Z; tag `v0.11.1` / `5bc877b`, PR [#33](https://github.com/kestgalax/carrottype/pull/33) merged as `17ab70d` after hosted `macOS checks` 43124371738 passed. DMG/ZIP/appcast hashes, isolated A35→B36 staging, draft/public gates and the native public probe are recorded in `docs/debug-review-v0.11.1.md` and `docs/github-release-notes-v0.11.1.md`. Known accepted design notes are not defects: the Sparkle language bridge applies on the next launch, the download toggle depends on automatic checks, and `willInstallUpdateOnQuit` returns `false` (ADR-017, no forced relaunch). No user app/profile/model/Keychain/login item or published asset was changed; no key export. Next: collect feedback; no further stage selected.

## Typing-test implementation authorized — 2026-11-11

Maintainer approved the revised Codex design: «отлично, мне нравится, давай реализовывать». Implement native30s RU/EN test from Statistics WPM, Easy/Medium(default)/Advanced, fresh local combinations from small original bundled corpora, explicit Apply, RAM-only attempts and informational accuracy (no95% gate). T0 complete; OpenCode T1–T4 in a fresh main-based Orca child worktree, Codex review before signed Debug delivery. No future release version/publication authorization; 0.9.0 already published and immutable, GigaAM deferred. Authoritative spec `docs/specs/tasks/typing-speed-test.md` on `design/typing-speed-test`; historical pending entries below retained.

## Dynamic Island Codex review — 2026-11-11

OpenCode application source `0908750`, evidence `d44e65c` reviewed by Codex. R1 selected-mode shared preview, R2 actual minimum whole-shell layout/scroll evidence, R3 untranslated RU/EN Dynamic Island resolved. No blocking code findings for Debug delivery. Final app `dist/.builds.noindex/Dynamic-Island-Debug-R1R3-2026-11-11/CarrotType.app`, independent deep-strict signature/executable hash and native screenshots checked. Formal review: `docs/specs/reviews/dynamic-island-settings.md`. Next maintainer manual recording/notch/fullscreen/results/VoiceOver evaluation; no version bump, merge, publication or installed app replacement authorized by this review.

## Dynamic Island planning — 2026-11-11

Maintainer approved the Codex proposal: «согласовываю, давай делать мне нравится». Full remains default; minimal recording/processing indicator and menu-bar-only status, no hidden preview in either; preserved saved live-draft choice, transform/recovery Copy/Close exceptions. Authorize OpenCode D1–D3 implementation in a new main-based Orca child worktree, then Codex review and signed Debug delivery. Do not treat this as Debug acceptance or publication authorization. This supersedes the pending-decision status below; old worker draft remains independent history.

Maintainer clarified roles: Codex researches/designs the solution and agrees it with them; OpenCode implements only afterward in a separate Orca worktree. Earlier research dispatch `ctx_423a01c1cb56` was explicitly stopped (closed agent terminal/ptyKilled confirmed). App tracked files were unchanged in that worktree; an untracked package-lock.json was observed and left untouched. Codex plan on fresh main-based `design/dynamic-island-settings`: `docs/specs/tasks/dynamic-island-settings.md`. Proposed dedicated pane plus full/minimal/menu-bar-only dictation modes, preserved live-draft preference and explicit result/recovery exceptions. Proposal pending user agreement, no implementation/version/release selected. GigaAM remains deferred; prior history below is retained.

Late OpenCode report arrived after stop: documentation commit `17cf2a3` exists on its separate branch; inspected stat confirms four documentation files only. Preserve it as an independent draft, do not merge it over the Codex proposal. Codex planning branch local AIDOS validate/trace/review and diff whitespace checks pass; local spec links resolve. Native indicator geometry remains unverified until an approved implementation prototype.

## Typing-speed calibration proposal — 2026-11-11

Maintainer asked to research a Monkeytype-inspired test near Statistics WPM while the Dynamic Island release agent continues separately. Codex inspected current global manual WPM/estimate path and proposed an offline native 30 s RU/EN sheet, explicit Use, RAM-only attempts, no WebView/models/network, lifecycle-owned hotkey/gate cleanup. Spec: `docs/specs/tasks/typing-speed-test.md`; fresh main-based branch `design/typing-speed-test`. Proposal only, needs agreement; no OpenCode implementation or future release authorization. Preserve Dynamic Island 0.9.0 preparation in its separate worktree; use updated main for any later typing-test implementation. Existing WPM changes recalculate all displayed periods, not stored counts.

## Canonical sources

- Product: `docs/product-intent.md`
- Status / next steps: `docs/roadmap.md`
- Staged improvement plan (2026-11-09): `docs/superpowers/plans/2026-11-09-product-improvements.md` — reliability `0.3.10 (23)` published after all Debug manual checks and verified Release DMG (`docs/debug-review-v0.3.10.md`); Ultra-only dictation `0.4.0 (24)` published after its own Debug acceptance and verified Release DMG (2026-11-10); GitHub updates 0.5.0 (25) is published with signed feed/archive, operation install gate and isolated real native A → B/negative checks passed (ADR-017, `docs/debug-review-v0.5.0.md`); The user explicitly authorized publication after Debug delivery, then separately authorized public code/history on 2026-11-10 after private visibility was found; visibility was changed and verified. Individual UI/TCC results were not enumerated; Clean Release, signed draft/public assets and anonymous native feed checks passed; release/DMG/ZIP/appcast published. 0.6.0 (26) X1–X3 is published after its own user Debug acceptance/authorization on 2026-11-10. Clean Release/DMG, local/draft/public signatures/digests and anonymous feed/archive checks passed; native Sparkle probe from isolated build 25 found the update (`docs/debug-review-v0.6.0.md`, PR #22). Next is 0.6.1 update presentation/What’s New (maintainer request 2026-11-10; `docs/specs/tasks/update-release-notes-ux.md`); retain lifecycle/tests as 0.6.2. Now published as 0.6.1 (27) after explicit Debug acceptance and verified Release/signed assets (see publication evidence below). Styled Sparkle notes plus offline installed-version window/button, no automatic popup or extra network sink.
- Architecture: `docs/architecture.md`
- Decisions: `docs/decisions/` (ADR-001 … ADR-017)
- Setup UX: `docs/specs/ux-setup-status.md`
- Security: `docs/security/secure-coding-checklist.md`, `docs/security/supply-chain.md`
- Release notes: `docs/github-release-notes-v0.6.0.md` (prior: `v0.5.0`, `v0.4.0`, `v0.3.10` … `v0.1.0`)
- License / public posture: `LICENSE`, ADR-011, `ops/deploy.md`
- Ops: `ops/deploy.md`, `ops/environments.md`, `ops/notarization.env.example`

## Rules

- Пользователь (2026-11-09): для каждой версии сначала подготовить Debug build для ручной проверки; публиковать только после его явного подтверждения результатов. Автоматические проверки не заменяют этот gate.
- Пользователь (2026-11-09): не удалять, не скрывать и не ухудшать существующие полезные функции без отдельного согласования. Согласованное сокращение моделей диктовки до Parakeet Ultra не разрешает удалять другие возможности; при рефакторинге и упрощении UI проверять их сохранность.
- Prefer updating these files over relying on conversation context.
- Do not delete ADRs, specs, reviews, or roadmap history unless a human maintainer explicitly instructs it.
- When correcting outdated status (e.g. public vs private distribution), update roadmap and deploy notes in the same change.

## Planned UI/UX and logo stage — 2026-11-10

Maintainer requested a separate 0.7.0 stage after 0.6.1 update presentation and 0.6.2 lifecycle: audit the real UI/UX, discuss improvements/visual directions and explore a modern minimal logo based on CarrotType/current carrot. References named: OpenBot and GrogBot (confirm exact products during research). Present comparable concepts and discuss before replacing UI/logo; preserve useful features. Task: `docs/specs/tasks/uiux-and-brand-refresh.md`, D1–D3 in staged plan. Planning only; no audit, designs or asset changes claimed. Existing per-version Debug/manual/publication gate remains.

## 0.6.1 implementation — 2026-11-10

N1–N3 implemented on `feat/update-release-notes-ux`, from main with planning commits retained. Debug 0.6.1 (27) delivered in dist, subsequently accepted and released (publication evidence below). Offline bundled What’s New/native buttons/read-version badge, single localized JSON → signed inline HTML/Markdown and unique per-run/scenario staging identities. No standard updater/gate/trust replacement. Production tests, Debug and isolated native installer/negative checks pass; offscreen production SwiftUI layout inspected, actual GUI observation still permission_denied. Manual checklist/evidence: `docs/debug-review-v0.6.1.md`. Latest stable 0.6.0. Next after acceptance/release: 0.6.2 lifecycle, then 0.7.0 UI/UX/logo discussion. This version’s explicit confirmation was received before publication; future releases retain their own gates.

## 0.6.1 release authorization — 2026-11-10

Maintainer accepted the delivered Debug: «все ок, публикуем». This version’s publication gate is satisfied; clean Release packaging and signed draft/public asset verification completed before stable/latest publication. Individual manual checklist results were not enumerated; preserve independent GUI/TCC/network limits. No authorization for later version releases is inferred.

## 0.6.1 published — 2026-11-10

User accepted Debug: «все ок, публикуем». Stable/latest 0.6.1 (27) published; clean Release/DMG, signed bundled/local/draft/public assets and anonymous feed/archive digests passed. Native Sparkle probe with isolated build-26 host found the update. Tag/source 7207548; PR #23; release notes/checksums and evidence in `docs/github-release-notes-v0.6.1.md`, `docs/debug-review-v0.6.1.md`. No independent post-release TCC/GUI/network audit claim; no key export. Next: 0.6.2 lifecycle, then separate 0.7.0 UI/UX/logo discussion; new branches and per-version Debug acceptance remain required.

## 0.6.2 implementation — 2026-11-10

C1–C2 on `refactor/dictation-session-lifecycle` from main after PR #23. Debug 0.6.2 (28): single session owner, snapshotted model/formatting/device/mode, joined preview/unmute/teardown and awaited model unload; model maintenance shares the install gate. Streaming pass/feed/recorder peak/fanout are epoch-bound; actual actor tested with test-only SDK. Normal Quit drains cleanup; Sparkle trust/gates preserved. Production helpers replace mirrors; local checks/mutations and Debug pass, Actions workflow added with pinned tooling and no distribution keys. Manual acceptance and publication pending; details: `docs/debug-review-v0.6.2.md`, `docs/specs/tasks/dictation-session-lifecycle.md`. No user models or data removed. Next after this version’s approval/release: separate 0.7.0 UI/UX/logo exploration, options discussed before replacement.

0.6.2 delivery closeout: signed Debug verified against the final successful arm64 build; all local regression suites passed. GitHub refused workflow push (OAuth missing `workflow`); connector writes returned 403. No remote branch/PR/CI run created; commits and workflow remain local. Do not report CI success. Manual checklist at `docs/debug-review-v0.6.2.md`; no publication authorization for 0.6.2 yet.

## 0.6.2 release authorization — 2026-11-10

After signed Debug delivery and the focused lifecycle checklist, maintainer instructed «публикуй». This satisfies this version’s publication authorization; individual manual results were not enumerated. Prepare clean Release/DMG and verify signed local/draft/public assets before stable publication. Remote CI remains unexecuted until GitHub workflow access is restored. No authorization for later versions is inferred.

GitHub authorization restored (`workflow`), source branch/tag pushed and PR #24 created. First hosted run 42815277135 failed before tests because AIDOS is private. CI-only correction separates app regression/build from optional private-tooling checkout: no new secret installed, explicit skip/warning for hosted AIDOS without a narrowly scoped read token. Local governance passed. Release app source/accepted Debug and signed artifacts are unchanged; tag 14dacf3 retains the original workflow. Draft asset verification in progress.

## 0.6.2 published — 2026-11-10

After Debug delivery/focused checklist, maintainer instructed «публикуй». 0.6.2 (28) stable/latest published from tag/source `14dacf3`, PR #24. Clean Release/DMG and signed local/downloaded draft/public assets passed; anonymous latest feed/archive matched, native isolated build-27 discovery found the update. No installation/TCC continuity claim or key export. Workflow access restored. First hosted CI failed on private AIDOS checkout; CI-only fix allows app checks/build independently and explicitly skips hosted governance without a narrow read-only secret. Local governance passed, hosted regressions and Debug compilation passed (run `42815581126`, commit `0e69d52`). Next: separate 0.7.0 UI/UX/logo options/discussion before replacement; later releases retain their own Debug/publication gate.

## 0.7.0 D1/D2 exploration — 2026-11-10

User requested next stage after 0.6.2. New branch `design/uiux-and-brand-0.7` from merged main `a68123a`. Confirmed references: https://openbot.run/ and https://x.ai/bot (Grok Bot, correcting earlier GrogBot spelling). Preliminary evidence-labelled code/resource audit at `docs/2026-11-10-uiux-audit.md`; comparable HTML directions and original editable SVG logo concepts at `docs/design/0.7.0/`. Native GUI acquisition timed out, no full native/VoiceOver/cold model walkthrough claimed. Recommendation: native interface A, logo A/B small-size comparison; not a selected decision. Discuss directions/scope before D3, as explicitly requested by user. Preserve all useful functions; no runtime/assets/version change, Debug or publication at this design-review point.

## 0.7.0 A/A selection and implementation — 2026-11-10

Maintainer explicitly selected interface A + logo A. New main-based `feat/native-ui-brand-0.7` retains exploration. Native headings/sidebar/style, same five destinations, shared General formatting source, accessible language/navigation/motion/contrast, deletion/stat confirmations and original vector/PNG/template logo implemented. No useful feature/runtime/trust/identity change; old icon archived/history kept. Local Debug/regressions and actual offscreen SwiftUI RU/EN/light/dark/minimum fixture rendering pass; full native/VoiceOver/device/dialog walkthrough remains unverified. Final signed Debug 0.7.0 (29) delivery/manual/publication gate pending; no permission to publish inferred from design acceptance. Details: `docs/debug-review-v0.7.0.md`, selected decision and `macos/Brand/README.md`.

0.7.0 Debug delivery: final arm64 build and production regressions passed; signed real-identity Debug in `dist/CarrotType-0.7.0-Debug/CarrotType.app`, deep/resource/metadata checks passed. Native template verified 18×18pt/isTemplate, deterministic exports and archived old master verified. Offscreen RU/EN/light/dark/minimum screenshots retained under `dist/CarrotType-0.7.0-Native-Review`; not interactive/VoiceOver/device/TCC QA. Hosted CI follows source push; separate manual acceptance and publication authorization still required.

0.7.0 hosted app verification passed: https://github.com/kestgalax/carrottype/actions/runs/42824162527, source `122afdb` (production regressions, brand assets, Debug arm64). Hosted AIDOS explicitly skipped; local governance passed. Final signed Debug delivered; manual approval/publication remain pending. Follow-up closeout edits are documentation only.

## 0.7.0 final logo and release authorization

Maintainer selected original carrot-microphone A (second comparison, not the earlier plain carrot) and explicitly said «оставляем изначальный / согласен / публикуй тогда версию». Final icon assets/notes are rebuilt in Debug before clean Release. User approval/publication gate satisfied for 0.7.0; preserve all prior UI and useful functions. No new runtime/trust decision.

## 0.7.0 published — 2026-11-10

Maintainer accepted Debug UI and explicitly selected the original carrot-microphone A from the second comparison, then authorized publication: «оставляем изначальный / согласен / публикуй тогда версию». Stable/latest **0.7.0 (29)** published from tag/source `v0.7.0` / `2bb5555`, PR #25. Final signed Debug and fresh clean Release/DMG pass; signed ZIP/feed and downloaded draft/public assets pass signatures, metadata, lengths, URLs and exact local byte hashes. Anonymous stable feed/archive match. Native Sparkle probe using isolated build-28 host found the live update without installation. Isolated candidate-code A28→B29 installer and negative scenarios passed; not independent historical-binary/TCC proof. Final-source hosted app CI passed (runs `42828743848` and `42828835461`); private hosted AIDOS explicitly skipped, local validate/trace/review passed. No user installation/data replacement, key export, new engine/dependency/trust or feature removal. Full independent device/VoiceOver/TCC/network checks remain unverified. Artifact hashes: `docs/github-release-notes-v0.7.0.md`; acceptance/limits: `docs/debug-review-v0.7.0.md`. Next: collect feedback; no further implementation stage selected. Later releases retain their own Debug/manual/publication gate.

## Post-dictation audit and proposed 0.8.0 — 2026-11-10

User confirmed «Да, Qwen3 0.6B + Gemma» instead of offered Smart+ and requested prompt analysis/user-rule proposal. Audit/plan: `docs/2026-11-10-post-dictation-formatting-audit.md` on new main-based `plan/post-dictation-formatting-0.8`. No app/weights/settings changes. Generic helper instructions replace the literal prompt for transforms: do not wire dictation preferences into that replacement slot. Preserve all unrelated functions and installed Smart+/bindings via explicit compatibility design. Light context-loss confirmed on real source; output-length/empty/wrapper issues identified, no model eval claim. HF pinned Gemma metadata says license gemma, unlike current catalog Apache; investigate/correct metadata without silently changing model revision. Detailed UI/migration proposal not yet chosen; future per-version signed Debug/manual/release gate persists.

Local build hygiene: on user request old generated dist artifacts moved reversibly to Trash; latest Debug preserved as `dist/CarrotType-0.7.0-29-Debug.zip`, production DMG/ZIP/feed retained. Do not recreate many indexed .app copies indefinitely: remove/archive test bundles after evidence capture. Installed /Applications app and user model/settings roots were untouched.

0.8.0 plan addition: maintainer explicitly requested System/Light/Dark theme selection, System default, like language. Added to P3/P4 in the audit/plan and roadmap. Theme is independent of language, locally persisted, immediate and system-reactive; cover native windows/sheets and fixed-color Capsule, system menu template contrast, no Settings remount/active-operation interruption. Planning only; no app/theme implementation or new Debug claimed.

## Separate alternative STT stage — 2026-11-10

Maintainer requested current alternatives to Parakeet Ultra and possible extra choice as a separate version after 0.8.0. New main-based `plan/stt-alternative-0.9` retains prior 0.8 planning commits; research/plan at `docs/2026-11-10-dictation-alternatives.md`. Target 0.9.0 S1 benchmark feasibility → S2 same-WAV Ultra/Qwen3-ASR 0.6/1.7/Turbo comparison and user decision → S3 Accepted ADR/native integration of at most one demonstrated useful alternative → S4 signed Debug/manual/separate release permission. No new runtime/default selected, no weights downloaded/model run. Qwen3-ASR is separate from cleanup Qwen3; latest model/runtime docs do not prove app integration or Mac latency. Preserve Ultra default/current features; ADR-016 only changes via new decision. User's existing untracked GigaAM HTML untouched, historical not rerun evidence. Old post-v1 private/notarization gates explicitly marked historical.

0.9.0 scope correction: after the overview maintainer explicitly chose **GigaAM v3 only** («Я бы тогда только этот посмотрел вариант»). Active comparison is Ultra vs GigaAM v3, native feasibility/CTC-RNNT variant and RU quality/latency first, EN/mixed as limitation checks. Do not benchmark/integrate Qwen ASR, Whisper, Redux, Voxtral or GigaAM Multilingual for this stage; old overview remains history only. Ultra default and useful functions retained; no checkpoint/runtime selection, download, model run or release yet.

GigaAM architecture follow-up requested: main loop fits STTEngine/Coordinator boundaries, but current pipeline/model policy hardcode Ultra. Inspected current upstream `95bd42a4b9a65450a24e1898c7d84b85e0e88509`; all 29 SDK Swift sources typecheck PASS against existing app Debug MLX modules (0.31.6), no weights/inference/app dependency changes. SDK batch recognizer lacks cooperative cancellation/session preview, chunkDuration is declared but unused. Prefer existing helper process pattern to preserve idle-memory goal and enforce stop; exact helper role/target in ADR. Static/API feasibility is not full resolve/link/runtime proof. Report: `docs/2026-11-10-gigaam-architecture-fit.md`.

GigaAM safety question: distinguished original ai-sage/salute GigaAM from Kruatech Swift port + converted weights. Model snapshot `2478743c1c449a468ee163bc3030170d1a2e81fb`, manifest source_revision named e2e_rnnt resolves today to official `7655ad717f8122257385bb4b2f373db3697e8680`; this does not prove conversion ancestry. No weights downloaded/equivalence checked. Foundation-only SDK fixture accepts `weights_file: ../outside.bin` in own temp files: path confinement needed; parser bounds/alloc review also needed. No RCE finding/dynamic full audit claimed. Existing helper unsandboxed; typecheck is API compatibility only. Add reproducible official-source conversion/pinning and loader/network verification to S1. Report `docs/2026-11-10-gigaam-provenance-safety.md`.

## GigaAM deferred by maintainer — 2026-11-10

User explicitly instructed «модельку отложим на какой-то другой этап реализации, потом к ней вернемся». GigaAM v3/additional STT is now deferred without version/date, not automatically next after 0.8.0. Preserve research/architecture/security evidence, do not continue downloads, benchmarks or integration until a new request. Earlier 0.9.0 is a historical proposed number, available for future planning. Current near-term work remains 0.8.0 postprocessing/rules and System/Light/Dark theme. Ultra remains the only shipping/default STT.

## 0.8.0 implementation — 2026-11-10

User authorized nearest stage, GigaAM deferred without date/version. Fresh main-based branch `feat/formatting-rules-theme-0.8` retains planning history. ADR-018: offer Qwen3 0.6B/Gemma, preserve existing active ready Smart+/bindings/files/Storage without new recommendation/download. Shared captured DictationRules and helper v3 purpose separate from transforms; token/context/completion and protected-literal checks; safer Light/newlines/empty delivery. General rules/summary/reset/text-only gated trial; System(default)/Light/Dark independent persistence/live native/Capsule appearance. No new runtime/network/trust/default STT or user data deletion. Local production checks, actual isolated AppState/ModelManager/trial/theme integration, offscreen native RU/EN/light/dark layouts and installed-Gemma synthetic cases run. Qwen not installed; no implicit download or full comparative quality/RAM claim. Gemma self-corrections/paragraph compliance remains imperfect; detected numeric/quote/code/language losses fall back visibly. Signed Debug 0.8.0 (30) and focused manual checks: `docs/debug-review-v0.8.0.md`. Manual acceptance and separate publication authorization pending; stable 0.7.0. Build copies under `dist/.builds.noindex`, avoid indexed app proliferation.

0.8.0 Debug closeout: signed final app at `dist/.builds.noindex/CarrotType-0.8.0-Debug/CarrotType.app`, archive `dist/CarrotType-0.8.0-30-Debug.zip` SHA-256 `114c9ef3ccd498e94a572313a9af1f5c3bbd26eb3ad6a89e28e22dcf28687a73`. Final source includes sign/percent numeric protection, local build/native/rules/signatures passed. [Draft PR #26](https://github.com/kestgalax/carrottype/pull/26); hosted CI pending, check final-source result before release. No source tag/DMG/feed/release or user installation change. Manual acceptance and publication authorization remain pending.

0.8 System-theme Debug feedback: user reported return to System stuck. Reproduced real native SwiftUI environment sticking Light after NSApp/window reset to inherited Dark when preferredColorScheme was also used. Removed duplicate modifier/unused mapping, sole NSApp appearance authority. Native Settings-host environment/inheritance/no-remount transitions added; rebuilt signed Debug at `dist/.builds.noindex/CarrotType-0.8.0-Theme-Fix/CarrotType.app` (previous possibly running Debug untouched). Initial source CI 42868789703 passed for 6eae745; fix-source CI/manual recheck pending. No release authorization.

Theme-fix current Debug ZIP SHA-256: `db4142199b408891ad1f64176c012373557b18031b3fdddecd9877181c8e5f6c`; earlier hash above is superseded. Local native Settings-host and trial checks passed; app/archive deep-strict signature verification passed.

0.8 scrollbar feedback: maintainer requested hiding the outer Settings scrollbar. Seven outer Forms now use native SwiftUI `.scrollIndicators(.never)`; `.hidden` was empirically insufficient. My Rules/trial/Custom editors explicitly keep automatic indicators (nested native probe confirms outer false/inner true). Debug/native RU/EN/light/dark images and programmatic offset check pass; no new persistent tests for reversible style-only change. Current signed app: `dist/.builds.noindex/CarrotType-0.8.0-UI-Review/CarrotType.app`; ZIP SHA-256 `49b82825887b284adfabb6ab75cc245ec5d41dea92a56b451ade8dae8eb1f5f9`, superseding earlier archives. Theme-fix hosted checks passed for 7d5f84b (42874592078); scrollbar-source CI/manual check pending, no publication authorization. Prior potentially running Debug copies remain untouched/noindex.

0.8 Gemma custom-rule diagnostic: user tested remove-ну/no-last-stop/lowercase/business tone and supplied a message for actual trial evaluation. Actual AppState→pipeline→helper receives rules; short constraints partially work but punctuation/style/combinations are unreliable. Final message run: lowercase/no-last-stop and both questions retained, business tone not achieved. Explicit numeric combination can use Light fallback. Prompt priority clarified (explicit style only, content guards), no-custom framing retained; few-shot variants that contaminated unrelated rules discarded. Added existing-question-mark-loss rejection; result shows actual mode and prominent fallback. No four-rule/business acceptance claim. Source/unit/native/setup checks and signed Debug pass, current app `dist/.builds.noindex/CarrotType-0.8.0-Formatting-Review/CarrotType.app`; ZIP SHA-256 `e9e90e28ed358e09e4ff650dc4dcfc23f2518bb6068ae298200b5934409506ef`, supersedes older archive. User message stays temporary/local, not in committed fixtures. Evidence docs/2026-11-10-formatting-quality-0.8.0.md; CI/manual/release gates remain. Potential structured-controls follow-up is unselected, no NL regex rule parser/new engine/download.


## 0.8 exact-control rework — 2026-11-10

After R1–R4 plan, maintainer authorized continuation. Created `feat/deterministic-formatting-0.8` from fetched origin/main 6bc31ec, fast-forward merged old 0.8 including planning 808f0eb; no lost unpublished work. R1/R2 implemented: legacy decode defaults preserve all old fields/custom text; exact whole-word list (500 chars/32 validated words), lowercase prose, final full stop are opt-ins even under Off. Explicit words filtered before model/base cleanup and final exact stage always runs after success/fallback. Code/URL/email/identifiable technical tokens protected, empty deletion does not generate/paste, decimal internal points/ellipses/abbreviations/?/! preserved. Trial and real dictation use same path. Separate business prompt, generated vs unchanged wording and typed failure UI; old transform localised-error contract retained.

Two actual AppState/Gemma prompt candidates tested; retained English instruction improved held-out RU professional wording, but five-case corpus still includes unchanged wording and two rejections. Supplied private message invented a third question; new tone-only exact question-count guard rejects that result (~15.13s) while final exact controls apply to Light. Ordinary literal cleanup still may add question punctuation. R3 quality **not accepted**; control experimental/off by default, no four-rule-ready claim. No new model/runtime/download/network/trust; Qwen absent, GigaAM deferred. Private local input/output fixtures/logs removed; public fixtures synthetic only. Opt-in repeatable model tool: `verify-formatting-app.py --model-quality` (actual trial, installed Gemma, isolated preferences/stat identity, no microphone/clipboard writes).

Signed Debug 0.8.0(30) `dist/.builds.noindex/CarrotType-0.8.0-Rules-Fix/CarrotType.app`, ZIP `dist/CarrotType-0.8.0-30-Rules-Debug.zip`, SHA256 dd2abeccc9993fa91c0b82a66dde9178cdbbbd8f0ab5c2bec706639c4f85a31b. Debug compile/rules/setup/reliability/lifecycle, actual native AppState/theme/legacy/exact/error contracts, RU/EN light/dark offscreen layouts, deep strict signing and local governance passed. Hosted CI/manual review pending; no release authorization, stable0.7.0. R4 is review delivery, not full quality completion. User's existing unrelated untracked research/cache files and installed app preserved. Next: focused exact-controls manual review and business-style product/quality decision before full 0.8 acceptance.


0.8 first-letter addition: maintainer requested a separate exact switch to start only the first sentence lowercase. Implemented `lowercaseFirstLetter` default false with backward-compatible decoder/persistence and final shared exact path after Light/model/fallback. Skip leading punctuation/digits/emoji, preserve remaining case; a protected leading token stays unchanged. Full lowercase wins, disabling redundant UI without clearing preference. RU/EN/quotes/newlines/protected/empty/idempotence/combined rules and Off/Light/fallback tests passed; Debug compiled. New signed app `dist/.builds.noindex/CarrotType-0.8.0-First-Lowercase/CarrotType.app`, no new ZIP or running-app replacement. Prior d02c1e4 hosted CI passed (42888614542, 42888536100); addition-source separate/manual pending. Tone acceptance still open; user did not authorize publication by suggesting this rule.


0.8 release authorization: after first-letter signed Debug delivery and known tone limits, maintainer said «ок, пока остановимся, хорошо получилось, давай релизить». Current Debug accepted and publication authorized for 0.8.0(30), app source0edde77. Stop feature iteration, keep business tone experimental/off by default; no claim that R3 quality passes. Freeze app; clean Release and local/draft/public signature/digest/CI checks next. No later-release authorization inferred, no installed app/data replacement.


## 0.8.0 published — 2026-11-11

Maintainer accepted the signed first-sentence Debug and authorized release: «ок, пока остановимся, хорошо получилось, давай релизить». Stable/latest **0.8.0 (30)** published on 2026-11-11 from tag/source `v0.8.0` / `819286a` (application code `0edde77`), PR #27. Known business-tone failures remain disclosed/experimental/off by default; release acceptance is not a semantic quality pass. Fresh clean Release arm64, signed host/helper/Sparkle, mounted DMG/layout/background, no bundled weights and real installed-Gemma Release helper smoke passed. Local governance passed; hosted regressions/Debug/actual native checks passed ([42891053801](https://github.com/kestgalax/carrottype/actions/runs/42891053801), [42891040649](https://github.com/kestgalax/carrottype/actions/runs/42891040649)); private hosted AIDOS explicitly skipped. Signed ZIP/feed and downloaded draft/public artifacts passed digests, signatures, lengths, identity/URLs; anonymous latest feed/archive match. Isolated A29→B30 install and negative cases passed; public native Sparkle probe found 0.8.0 from isolated build-29 metadata without installation. No user app/profile/model replacement or private-key export. Full independent device/TCC/VoiceOver/network and Qwen comparison remain unverified. Hashes: `docs/github-release-notes-v0.8.0.md`. Stop feature iteration per maintainer; collect feedback, no next stage selected; GigaAM stays deferred.


## 0.8.1 startup patch — 2026-11-11

User requested optional startup after restart/power-on. New branch `feat/launch-at-login-0.8.1` from fetched main d05027a. ADR-019 native SMAppService.mainApp, opt-in only; system status authoritative, no second Boolean. General enabled/pending/error/settings action, refresh on appear/reactivation. Require installed Applications path for registration, allow removal after moving a registered copy. No automatic registration/recording, helper/daemon/LaunchAgent, install replacement, model/runtime/third-party/network/trust changes. Tests inject fake adapter and never modify real startup; actual self-signed installed-app/relogin/reboot remains manual. Debug 0.8.1(31) built, latest app `dist/.builds.noindex/CarrotType-0.8.1-Debug/CarrotType.app`. No publication acceptance/authorization for 0.8.1; stable remains 0.8.0. User's unrelated untracked research/cache files untouched. Apple docs and local SDK contract checked; sources in ADR-019.


0.8.1 UI feedback: maintainer asked to move startup to the bottom of settings and remove hints. Last section in General now contains the toggle without routine explanatory paragraphs; installation restriction remains in contextual help, approval/errors stay conditional. Service/policy unchanged. Refreshed signed Debug `dist/.builds.noindex/CarrotType-0.8.1-UI-Review/CarrotType.app`; previous potentially running copy untouched. Debug/deep-strict signature and local governance passed; initial-source hosted checks passed (42977909726, 42977969226). Actual startup/manual acceptance and publication remain pending; stable 0.8.0.


0.8.1 release authorization: following the startup-at-bottom/no-hints signed Debug delivery, maintainer said «публикуй». Publication authorized for 0.8.1(31), app source fe2e9bc; individual manual startup results not enumerated. Freeze app, clean Release and signed draft/public checks before stable publication; do not modify actual user installation/login items. Later releases retain separate acceptance.


## 0.8.1 published — 2026-11-11

Maintainer accepted the revised signed Debug and instructed «публикуй». Stable/latest **0.8.1 (31)** published on 2026-11-11, tag/source `v0.8.1` / `d8e166b` (application code `fe2e9bc`), PR #28. Opt-in native launch at macOS sign-in lives at the bottom of General without persistent hints. Clean Release arm64, signed host/helper/Sparkle, final mounted DMG/resources/metadata/no weights and ZIP/feed signatures passed. Initial DMG creation returned Resource busy; checksum-verified 0.8.0 filesystem template reused with unchanged layout/background. Local governance and hosted final-app regressions/Debug/native checks passed (42983616038, 42983623123); private hosted AIDOS explicitly skipped. Isolated candidate-code A30→B31 install and negative checks passed, not historical-binary or TCC proof. Downloaded draft/public files matched digests/signatures/length/identity/URLs; anonymous latest feed/archive matched. Native isolated build-30 Sparkle probe found the live update without installation. No user installation/profile/model/login-item replacement or private-key export. Individual actual reboot/system-approval results were not enumerated; independent device/TCC/VoiceOver/network checks remain unverified. Hashes: `docs/github-release-notes-v0.8.1.md`; evidence: `docs/debug-review-v0.8.1.md`. Next: collect startup feedback, no further stage selected; GigaAM remains deferred. Later releases retain their own Debug/manual/publication gate.


## 0.8.2 cumulative notes — 2026-11-11

Maintainer requested the cumulative-notes improvement as a small patch. Fresh main-based branch feat/cumulative-release-notes-0.8.2 from d4136d4. Current 0.8.2(32), immutable original tagged structured history 0.6.1–0.8.1; Swift observed-installed baseline persists through relaunch/read, all missed releases shown offline. Native Sparkle's documented CFBundleVersion marker + CSS filters signed inline HTML, content JS remains disabled; no new driver/server/dependency/trust. Unknown markers show available history/from-version, unknown local baseline current only; pre-0.6.1 coverage explicitly limited. Tests/range/escaping/Debug/actual AppState passed; native pinned WK 31/27/26/unknown visibility and RU/EN light/dark SwiftUI snapshots verified. Signed Debug noindex path and evidence in docs/debug-review-v0.8.2.md. Staging installer/governance/source CI closeout follows. No publication approval; user must review this version. Stable0.8.1 untouched, GigaAM deferred. Archive previous notes on every future version bump; do not rewrite history or published assets.

0.8.2 Debug closeout: final Debug, deep-strict signature/metadata/packaged history, original-tag archive equality, local governance and isolated signed A31→B32 installer/negative checks passed. App directly runnable at dist/.builds.noindex/CarrotType-0.8.2-Debug/CarrotType.app; no ZIP/DMG required for review. Hosted source CI follows push; no publication authorization. User app/profile/login items untouched. Offscreen native layout evidence is not interactive/VoiceOver/TCC acceptance.


0.8.2 publication authorized: after signed Debug delivery, maintainer said «можно опубликовать». Accepted app source 4f85180; individual manual results not enumerated. Clean Release and signed local/draft/public gates before stable publication. No feature iteration/user installation/preferences/login-item edits; subsequent versions retain independent approval.


## 0.8.2 published — 2026-11-11

Maintainer accepted the signed Debug and instructed «можно опубликовать». Stable/latest **0.8.2 (32)** published on 2026-11-11, tag/source `v0.8.2` / `62082f6` (application code `4f85180`), PR #29. All skipped structured release notes (history since 0.6.1) are grouped by release offline and in signed inline Sparkle HTML, using its native installed-build CSS marker; unknown/incomplete coverage is explicit. Clean Release arm64, inside-out signed host/helper/Sparkle, final read-only mounted DMG/resources/current+history/no weights and signed ZIP/feed passed. Finder layout automation denied (-1743); checksum-verified 0.8.1 installer filesystem reused with unchanged layout/background. Signed archive and both feed locales contain the same six release records; actual native pinned WK on signed-feed HTML filters builds 31/27/26/unknown with content JS disabled. Local governance and hosted final-app regressions/Debug/native checks passed (42995366888, 42995404697); private hosted AIDOS explicitly skipped. Isolated candidate-code A31→B32 install and negative checks passed, not historical-binary or TCC proof. Downloaded draft/public assets match local digests/signatures/length/identity/URLs; anonymous latest feed/archive match. Native isolated build-31 Sparkle probe finds the live update without installation. No user installation/profile/model/login-item edits or private-key export. Temporary indexed packaging copies removed after verification; retained app is noindex. Individual manual results not enumerated; full independent interactive/device/TCC/VoiceOver/network verification remains limited. Hashes: `docs/github-release-notes-v0.8.2.md`; evidence: `docs/debug-review-v0.8.2.md`. Collect feedback; no next stage selected, GigaAM deferred. Later releases retain separate Debug/manual/publication acceptance.


## Dynamic Island settings implementation — 2026-11-11

Maintainer approved the Codex design («согласовываю, давай делать мне нравится»); OpenCode implemented D1–D3 in a fresh Orca worktree/branch `kestgalax/dynamic-island-implementation` from main `d0a4058`, cherry-picking authoritative spec commit `0b3e27c` (old OpenCode planning branch not used). New Settings pane after General, `carrottype.dynamicIslandMode` (full default for absent/invalid, minimal, menuOnly), moved live-draft switch with exact key/value, visible-but-disabled outside full and restored on return. Session captures mode and effective preview (`full && saved && streaming`); minimal/menu invoke zero previews and produce no Escape draft Copy, while normal stop keeps WAV→STT→formatting→paste. Shared `DynamicIslandPolicy` guards attach/sync/show/position/screen/theme/locale and delayed sequences; transform status/results and paste-failure recovery stay full in every mode; `.understanding` tracks its operation owner. Suppressed fallback appears in the menu from RAM `lastFormattingOutcome`; Details remains. Settings preview is synthetic shared components only. Production policy/defaults tests and actual AppState/coordinator fake-adapter tests passed (mid-session changes, empty/nonempty draft, transform/recovery, stale sequence, screen changes, fallback). Existing lifecycle/setup/reliability/catalog checks and signed arm64 Debug under `dist/.builds.noindex/Dynamic-Island-Debug` are delivered for Codex review. No version/publication, user app/preferences/models, engine/network/catalog/storage or release history changed. Offscreen RU/EN light/dark/minimum snapshots are not interactive/notch-device/fullscreen/VoiceOver acceptance.


## Dynamic Island R1–R3 review fixes — 2026-11-11

Codex requested three fixes without redesigning core policy. R1: Settings preview now follows the selected mode and shares production views — full `StatusCapsuleView` with synthetic live-draft text when saved/support allow, shared minimal indicator, or shared `MenuBarStatusAppearance` glyphs; still no capture/model/WAV/clipboard/statistics/panel. R2: replaced the horizontal radio group with a vertical RU/EN selector; added fixture-only `CarrotTypeSettingsView(initialPane:)` (nil default preserved) and native evidence now renders the actual whole 720×520 Settings shell with Dynamic Island selected in RU/EN light/dark and all modes, including a programmatic bottom-scroll render proving content stays reachable without enlarging the window. R3: approved **Dynamic Island** name used in RU and EN sidebar/title (no wrapping). Code at `0908750`; signed arm64 Debug at `dist/.builds.noindex/Dynamic-Island-Debug-R1R3-2026-11-11/CarrotType.app` (SHA-256 executable `5118fb744c9004f10fb6be982effae373302471902e7358cda399bb08646079e`); snapshots under `dist/.builds.noindex/Dynamic-Island-Native-Review-R1R3/native`. Dynamic-island policy/AppState/native checks, lifecycle/setup plus previously passing suites, clean Debug and governance pass. Prior Debug copies untouched; no publication/merge/user data changes.


## 0.9.0 Dynamic Island release prep — 2026-11-11

Maintainer accepted the delivered signed Debug and authorized publication: «можно публиковать»; individual manual outcomes were not enumerated. Application behavior/source frozen at `0908750`; version metadata commit `c6f801e` sets 0.9.0 (33), archives the published 0.8.2 ReleaseNotes.json unchanged into immutable history (32→27), and authors RU/EN notes for Full/Minimal/Menu-bar-only, the untranslated Dynamic Island pane, preserved live-draft value and result/recovery exceptions. Clean arm64 Release/`dist/CarrotType-0.9.0.dmg` (SHA-256 `2c51717d4294f41671a554f5e754f2bf76e0ec07166aac2b5671fe5882e2a595`), signed `dist/updates-0.9.0/CarrotType-0.9.0-33.zip` (`4c1a0f7945d3e87fc11312d12fa68ab7d9e8fcc3e3c2d34074cde672cdec757a`) and signed appcast (`bd382832fe95d601fde9015325522009384f00bde708e56d9522e13de95c588a`) prepared. Finder automation failed with documented `-1743`; verified 0.8.2 DMG template preserved layout/background and the app was replaced. Mounted app/helper/MLX/identity/no-weights checks passed. Isolated candidate-code staging A32→B33 plus offline/tampered-feed/corrupt-archive negatives passed; not historical/TCC proof. Draft release ID `441884470` (tag `v0.9.0` at final source `d97f6c2`) uploaded DMG/ZIP/feed and passed `verify-update-release.py --tag v0.9.0 --previous-build 32`; downloaded draft bytes matched local. PR #30 and hosted macOS checks `43048767504`/final `43050922068` passed. Still draft only: stable/latest remains 0.8.2 (32), publication is the coordinator final gate. GigaAM is not included. No private-key export, installed app/user data change, or published-artifact rewrite.


## 0.9.0 publication closeout — 2026-11-11

Maintainer accepted signed Debug and instructed «можно публиковать». Stable/latest **0.9.0 (33)** published after Codex final gate. Tag `v0.9.0` / `d97f6c2`, accepted app behavior `0908750`, version/notes metadata `c6f801e`; PR #30 merged as `8dccb00`, final-source CI `43052628002` passed (`4f37b5e`). Clean arm64 Release, checksum-verified 0.8.2 installer-template fallback (Finder -1743), mounted DMG/helper/MLX/no weights, signed ZIP/feed, immutable notes archive, isolated A32→B33 plus negatives, downloaded draft and anonymous public byte/signature/length/identity/URL checks passed. Native isolated build32 Sparkle found the live update without installation. Python public verification used the system CA bundle after its default environment lacked a chain; no TLS bypass. GitHub connector merge403 was handled through authorized gh CLI. No user app/profile/model/login-item replacement or key export. Real-device/TCC/VoiceOver/fullscreen/network limits remain; individual manual results not enumerated. Notes/hashes: `docs/github-release-notes-v0.9.0.md`, evidence `docs/debug-review-v0.9.0.md`. Collect feedback; GigaAM deferred. Separate typing-speed calibration is a Codex proposal pending agreement, not included or implementation-authorized.


## Typing-test levels and variation — 2026-11-11

Maintainer asked for Easy/Medium/Advanced and new text per attempt; clarified this is a playful optional test, not authoritative speed certification (WPM stays manually editable). Codex revised `docs/specs/tasks/typing-speed-test.md`: Medium default, easy frequent words, medium everyday sentences, advanced longer vocabulary/punctuation/moderate numbers; original small RU/EN corpora with local PRNG sentence/word assembly, fresh attempt seed, no LLM/network, no immediate whole-prompt repeat within sheet, corpus budget ~100KB. Results include level; baseline remains one explicit Use. Remove proposed 95% hard acceptance gate, accuracy informational. Entire implementation remains pending agreement. Planning branch rebased onto published0.9.0 main58bdca2 with both memory histories preserved.

## Typing-speed calibration implementation — 2026-11-11

Maintainer approved the revised three-level/local-prompt design
(«отлично, мне нравится, давай реализовывать»); T1–T4 implemented on a fresh main-based Orca
worktree `kestgalax/typing-speed-test` from 58bdca2 after cherry-picking planning commits
129ae80, 8b35759, 53e7890. ADR-013 amended for RAM-only attempts and explicit Apply; Dynamic
Island 0.9.0 behavior is preserved. New production `TypingTestCorpus`/`TypingSpeedTest` model,
`TypingSpeedTestCoordinator`, native `NSTextView` input adapter/TextKit prompt display and
Statistics sheet. 30 s starts on the first committed printable grapheme; fixed deadline; exact
credited-character formula; Accuracy is informational; only Use writes the existing global WPM.
Gate is held only while Running; only app hotkeys are token-suspended while input owns focus;
deactivation/sleep/Settings close/quit/install release both exactly once. No stats/model/mic/
clipboard/network writes or persisted attempt data.

Evidence: `bash scripts/verify-typing-speed-test.sh` PASS (3×2 prompts, metric/deadline/NFC/IME
fixtures, refill, range, 20 builds); `python3 scripts/verify-typing-speed-app.py` PASS (actual
AppState/gate/hotkey/fakes, native text input, IME marked-only-on-commit, 20-cycle cleanup);
existing setup/dynamic-island/formatting-rules/launch/session/reliability/Ultra/updates/notes/
catalog/brand suites PASS; local AIDOS validate/trace/review PASS. Corpus measured 15,359 UTF-8
bytes; model event processing 13.88–19.22 ms per 650 committed graphemes (0.021–0.030 ms/event), 20 prompt
builds 3.89–4.61 ms. Native whole-Settings+sheet snapshots under
`dist/.builds.noindex/Typing-Speed-Native-Review/native` (36 states plus out-of-range/low
accuracy); signed arm64 Debug under `dist/.builds.noindex/Typing-Speed-Debug-2026-11-11`
(executable SHA-256 `e328029d84f7cf2685a7f93b00e9e6e4cb74f57d61b12e01432610d24da95747`).
Implementation commit `af39ec2`; full evidence/limits in `docs/debug-review-typing-speed-test.md`.
Manual real typing/focus/IME/VoiceOver/device/performance acceptance remains for Codex/maintainer;
no merge/push/version/publication authorization.

## Typing-speed R1/R2 review fixes — 2026-11-11

Codex requested changes on the typing-speed Debug. R1: `start()` no longer synchronously calls
focus before `TypingTestInputView` mounts; a published focus token plus `viewDidMoveToWindow`
and one deterministic main-loop hop focus the real field after attachment, with stale-token
cancellation. Focus failure returns to Ready with gate/hotkey release; failed `beginRun` now
rebuilds a fresh engine/prompt so retry works. R2: `TypingPromptDisplayView` exposes the full
reference prompt as accessible value and keeps typed/prompt progress in accessibility help.
New actual `NSHostingView`/`NSWindow` regression hosts the real sheet in Ready, invokes
production Start without injected focus, asserts native first responder, commits a grapheme,
verifies Running/gate/timer, and checks Repeat/Cancel restoration. Targeted typing-speed model/app
checks pass; signed Debug at `dist/.builds.noindex/Typing-Speed-Debug-R1R2-2026-11-11/CarrotType.app`
(CDHash `911541c5…`, executable SHA-256 `83760a13…`), prior app preserved. Findings/validation:
`docs/specs/reviews/typing-speed-test.md`, `docs/debug-review-typing-speed-test.md`. Codex
re-review and manual live typing/IME/VoiceOver/device checks remain; no merge/push/version/
publication or user installation/preferences/models changes.

Typing-speed Codex re-review closeout (2026-11-11): inspected `1736262` and the actual
NSHostingView/window regression, approved R1/R2 for Debug delivery. Native mounted-field
focus, failed-start fresh-engine retry and readable reference prompt resolve the findings.
Coordinator diff/signature checks pass; targeted model/app/build evidence accepted without
unnecessary repetition. Maintainer interactive/IME/VoiceOver/device acceptance remains open;
no merge/push/release or user installation change. After typing-test integration, implement
the already approved settings reorganization through direct Orca ZCode with configured
GLM-5.3 (not OpenCode); Codex retains planning/review. Close the completed worker session
while preserving worktree, commits, evidence and both Debug copies.

## 0.10.0 typing-speed release prep — 2026-11-11

Maintainer accepted the delivered signed Debug and authorized publication:
«мне нравится, можем публиковать»; individual device/IME/VoiceOver/TCC outcomes were not
enumerated. Application behavior is frozen at `1736262` (accepted R1/R2), based on fetched main
`58bdca2`; latest stable is 0.9.0 (33). Metadata commit `7c1dfdc` sets 0.10.0 (34), archives the
published 0.9.0 `ReleaseNotes.json` unchanged into immutable history (33→27), and authors RU/EN
notes for the Statistics Measure sheet: 30 seconds, RU/EN, three levels, varied original local
prompts, explicit Use only, manual WPM preserved, RAM-only attempts, no network/model/
microphone. Dynamic Island stays untranslated; GigaAM and settings reorganization are excluded.

Clean arm64 Release/`dist/CarrotType-0.10.0.dmg` (SHA-256
`0313202e7a523095ced62143698e776c1c297f341e6a78967874221aae3d0313`, 23,834,939 bytes), signed
`dist/updates-0.10.0/CarrotType-0.10.0-34.zip`
(`70191cdc5370d0bcecae188026bd044571a9a9a5bc11c41e2bcf45082d323e7`, 23,879,143 bytes) and
signed appcast (`d295a82beb2cc971c1dbe2c87c2bfe9a97e4eb176155344017907905ae4bfd63`, 30,611
bytes) prepared. Finder automation hit documented `-1743`; checksum-verified published 0.9.0
DMG template preserved layout/background/.DS_Store/Applications link. Mounted app/helper/MLX/
identity/no-weights checks passed. Isolated candidate-code staging A33→B34 plus offline/
tampered-feed/corrupt-archive/no-new-version passed on fresh identity; not historical/TCC proof.
Typing-speed/notes/regressions and local AIDOS validate/trace/review passed. PR #31 targets
main; tag `v0.10.0` is `3b14844`; draft release ID `442184838` holds byte-verified DMG/ZIP/
appcast and `verify-update-release.py --tag v0.10.0 --previous-build 33` passed. Hosted CI run
43096217758 stayed queued with zero jobs during the external GitHub Actions major outage
(incident `dvy0t3mvh1lg`); no green CI is claimed and no duplicate run was created. Stable
remains 0.9.0. No installed app/profile/model/login-item change or key export.


## 0.10.0 publication closeout — 2026-11-12 (Moscow)

Maintainer accepted the delivered Debug and explicitly authorized publication: «мне нравится, можем публиковать». Stable/latest **0.10.0 (34)** published at 2026-11-11T21:09:29Z (00:09 Moscow, November 12). Accepted application code `1736262`, metadata `7c1dfdc`, immutable tag/source `v0.10.0` / `3b14844`; final premerge head `99a7bbc` differs from the tag only in documentation. PR #31 merged as `bd387d8`. Final-head hosted macOS checks **43099456972 passed** (5m46s); private hosted AIDOS explicitly skipped, local validate/trace/review passed.

Correction to preparation-era statements: the docs-only `99a7bbc` push automatically created a second CI run; earlier run 43096217758 was superseded. Thus the prior “no duplicate run” statement is incorrect. GitHub Actions major outage delayed scheduling; final-head CI subsequently succeeded. No workflow/runner bypass or unverified CI success was used.

Coordinator independently checked PR/head/tag/application-source freeze and successful final-head CI, reran authenticated draft signature/identity/version/length/URL gate, merged the exact checked head, and published the already verified draft. Post-publication `verify-update-release.py --published` passed public latest/archive signatures, metadata, URLs and asset digests. Native resolved Sparkle CLI with isolated manual-A build33 identity and production public key probed the live HTTPS latest feed: exit0, update available; probe only, no installation (log `dist/public-native-0.10.0.log`). DMG/ZIP/feed hashes remain those recorded above. Self-signed/unnotarized posture, candidate-code fixture and independent device/IME/VoiceOver/TCC limitations remain. No installed app, user preferences/models/login items or private keys were changed/exported.

Next authorized work: settings reorganization (General, Dictation including formatting, Text actions) on a new branch/worktree from updated main, via **OpenCode 2** under the maintainer’s latest instruction «давай тогда через opencode продолжим». Codex retains design/review. Direct ZCode readiness did not work; do not claim it is executing. No publication authorization for that future version is inferred.

## Settings organization implementation — 2026-11-12

Maintainer approval «ок, мне нравится, тогда после интеграции теста печати, переходим к этому
изменению» is no longer blocked: typing-speed is integrated and 0.10.0 (34) is published from
main `22536e7` (PR #31 merge `bd387d8`). Implemented the approved S1–S4 extraction on a fresh
main-based Orca worktree/branch `kestgalax/settings-organization`, copying the authoritative
`design/settings-organization` spec commits (`5443d07`, `93b76cd`, `d4583d4`) without applying the
old roadmap/memory over published release docs. Latest agent choice «давай тогда через opencode
продолжим» means OpenCode 2; direct ZCode readiness failed and is not claimed.

Sidebar: General / Dictation / Text actions / Dynamic Island / Setup / Models / Storage /
Statistics. General is app-only (language, theme, updates, launch-at-login last); Dictation owns
the existing shortcut/PTT/clipboard plus the existing shared Ready-only formatting selector,
exact rules, model preferences/My Rules and text trial; Text actions owns the unchanged
Translate/Custom binding editor. No ninth pane, no second preference/model source, no automatic
download, no engine/prompt/helper/trust/network/default/history change. Sidebar 200 pt, 720×520
minimum, General-if-ready/Setup-if-not-ready and first-run-to-Setup preserved; only the nav list
scrolls while Details/version/What's New are pinned. Pane departure cancels chord capture and
restores registration; leaving Dictation cancels a running trial and waits for the existing
gate/teardown; theme/language changes do not cancel/remount it.

Verification: before/after control inventory, new actual AppState/pane unmount/hotkey/trial checks,
native whole-Settings 8 panes × RU/EN × light/dark at 720×520 with Dictation bottom scroll,
existing setup/formatting/lifecycle/Dynamic Island/typing-speed/launch/catalog regressions, and a
signed arm64 Debug under `dist/.builds.noindex/Settings-Organization-Debug-2026-11-12`. Evidence:
`docs/debug-review-settings-organization.md`. Version remains 0.10.0 (34); no merge/push/DMG/
release/publication or user preferences/models/installed app/login-item changes. Codex review is
the next gate.

## Settings organization release — 0.11.0 (2026-11-12)

Maintainer accepted the Settings organization Debug and authorized publication («все ок, можно
публиковать»), correcting the version to 0.11.0 (35): stable/latest was already 0.10.0 (34).
Application behavior is frozen at `6cb6212`; release work is version/build, RU/EN
`ReleaseNotes.json`, the published 0.10.0 notes archived unchanged at the top of
`ReleaseNotesHistory.json` (34→27), project metadata and documentation.

Sidebar: General (language, theme, updates, launch-at-login last) / Dictation (existing shortcut,
PTT, clipboard plus the existing Ready-only formatting selector, exact rules, My Rules and trial)
/ Text actions (unchanged Translate/Custom bindings) / Dynamic Island / Setup / Models / Storage /
Statistics. Window size, 720×520 minimum, saved values/defaults, Ready-based starting pane and
pinned footer are preserved; only the navigation list scrolls. No runtime/model/prompt/helper/
dictation/transform/statistics/updater/trust/network/dependency/history change; GigaAM excluded.

Clean arm64 Release; Finder `-1743`, checksum-verified published 0.10.0 DMG template
(`0313202e…`, 23,834,939 bytes) preserved `.DS_Store`, background, layout and Applications link.
Final DMG `dist/CarrotType-0.11.0.dmg` (23,830,560 bytes, `f231d29d…`), signed ZIP
`CarrotType-0.11.0-35.zip` (23,890,373, `4b9d8a1d…`) and appcast (36,309, `93ae4893…`). Isolated
candidate-code staging A34→B35 and negative cases passed; not historical/TCC proof. Notes,
settings-organization/typing-speed/formatting/Dynamic Island actual checks, production regressions
and local AIDOS validate/trace/review passed. PR #32 (head `791603e`) merged as `b1ba27e`; hosted
`macOS checks` 43112615078 passed on `3b561d9`; draft release 442261291 published stable/latest at
2026-11-11T22:41:15Z, tag `v0.11.0` = `791603e`. Post-publication `verify-update-release.py
--published` and an isolated native Sparkle probe from build 34 passed (probe only). The closeout
docs commit used `[skip ci]` and changed no code/assets. No installed app, user preferences/models/
login items or private keys were changed.

Post-0.11.0 bugfix (`kestgalax/update-locale-quit-fix-2`, main `7c004cd`): the maintainer reported
that changelog/version descriptions ignored the selected language and that “download and install on
quit” looked broken. `AppLanguageCode` now normalizes `ru*`/EN for both `L10n` and
`ReleaseNotes.content`; an explicit in-app language is mirrored into app-domain `AppleLanguages`
(only while CarrotType owns it) so Sparkle's next-launch labels and `xml:lang` description follow the
app, not just the system. The download toggle is disabled with a visible checks→download explanation
while opt-in checks are off; this is Sparkle's `allowsAutomaticUpdates` rule, not self-signing.
Quit now always drains through `AppState.prepareForQuit` (`.terminateLater`) instead of returning
`.terminateCancel` when an install-on-quit is staged; the gate tracks the pending state and aborts
clear it. `willInstallUpdateOnQuit` keeps Sparkle's documented `false` path so the installer completes
after exit without forcing a relaunch (ADR-017). Debug/evidence only; no publication or version bump.

## Opt-in spoken numbers as digits (2026-12-01)

Branch `kestgalax/feat/numbers-as-digits` from `main` `28dba81`. New `DictationRules.numbersAsDigits`
defaults false and decodes a missing key as false. Exact conversion runs after word removal and
replacement tokenization, before Off/Light/model cleanup, and again on final exact text. v1 scope:
cardinals plus explicit `точка`/`dot`/`point` chains; adjacent number words are converted separately,
never glued (`два три` → `2 3`). One conservative parser handles RU and EN multi-scale cardinals;
FluidAudio ITN is deliberately not used (it rewrote times, currency, ordinals and adjacent numbers).
A dotted component joins adjacent digit words (`ноль пять` → `05`), without a dot they stay separate.
Frozen separators: intra-cardinal only space/hyphen; dot-marker bridge also soft `,;:` and absorbs it
(`four, point five` → `4.5`); newlines/tabs/NBSP/punctuation/em/en dashes are boundaries.
`SpokenNumbersToDigits.swift` is app-only and excluded from `CarrotTypeCleanupHelper`; the shared
`ExactDictationRules.apply` does not reference it. Settings exact controls gain a toggle and RU/EN
hint. ADR-018 and roadmap updated.

## 0.14.0 release closeout (2026-12-01)

Released stable/latest **0.14.0 (39)** from `main` `4cb4723`, annotated tag `v0.14.0`, PR #45
(release metadata `6e3cf15`; feature PR #44). Main user-facing change: opt-in exact
“Числа цифрами” / Numbers as digits. Clean arm64 Release; Finder layout again `-1743`, so the
published 0.13.0 DMG filesystem template was reused with unchanged `.DS_Store`/background.
DMG `e12a5800…8fd4c` (26,161,967 B), ZIP `1b2fc3a6…cb4f` (25,750,102 B), appcast `e26f09b5…cda6`
(57,663 B). Draft and published `verify-update-release.py` gates passed; anonymous public bytes,
signatures, DMG validity and deep/strict codesign match. Release-PR CI `46721460853` and merge-head
CI `46724513726` passed. Evidence `docs/release-evidence-v0.14.0.md`, hashes
`docs/github-release-notes-v0.14.0.md`. No user data, installed app or key was changed/exported.
