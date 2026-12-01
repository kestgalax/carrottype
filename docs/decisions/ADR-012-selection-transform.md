# ADR-012: Selection Transform (Bindings + Bidirectional Translate)

## Status

Accepted

## Context

CarrotType’s primary loop is dictation: hotkey → mic → on-device STT → optional literal cleanup → caret paste (ADR-003 / ADR-009). Users also want to transform **already selected text** in any app (translate, summarize, restyle) via global hotkeys, without leaving the keyboard flow and without cloud APIs.

The out-of-process MLX helper (`CarrotTypeCleanupHelper`, ADR-009) already runs Smart / Smart+ / Gemma on arbitrary text. Dictation cleanup uses a hardened **literal** prompt that forbids translation and paraphrase (ADR-003). Selection transform needs **different instructions** and must work even when post-dictation formatting is Off/Light.

Auto-replacing the selection is wrong for read-only contexts (browser pages, PDFs). Results must be shown without destroying the source selection.

Users need **multiple** shortcuts (e.g. translate on one chord, summarize on another), each with its own action kind and model — not a single shared instruction field.

## Decision

1. **Secondary product loop** (does not replace dictation):
   ```text
   binding hotkey → read selection → on-device LLM → Status Capsule result (Copy / Close)
   ```
2. **Reuse** `CarrotTypeCleanupHelper` and existing cleanup packages (`smart` / `smartPlus` / `gemma`). No new runtime, no Translate-only models, no cloud path.
3. **Transform bindings** (max 5), persisted as `carrottype.transformBindings`:
   - Each binding: hotkey (`KeyChord`) + kind (`translate` | `custom`) + MLX `cleanupMode` + optional `customInstruction` + language pair (`languageA` / `languageB`) for Translate
   - Fresh default: one Translate binding, chord **⌥'**, pair **ru ↔ en**, preferred Ready mode (Smart+ if Ready, else first Ready MLX, else Smart)
   - Legacy single keys (`transformHotkeyChord` / `transformInstruction` / `transformCleanupMode`) migrate to one binding
4. **Translate kind:** detect source with `NLLanguageRecognizer` against the user-configured pair; target = the other side. When unsure (low confidence / outside pair / short text), preferred target = UI locale if it matches a pair side, else `languageB`. Curated codes: `en`, `ru`, `de`, `fr`, `es`, `it`, `pt`, `zh-Hans`, `ja`, `ko`. Capsule may show direction (`EN → RU`).
5. **Custom kind:** uses `customInstruction` as helper instructions (empty → error). No language detect.
6. **Helper protocol:** optional `instructions` on `CleanupHelperRequest`. Nil/empty → literal cleanup; non-empty → custom instructions. Max tokens **2048** for custom-instruction runs; literal cleanup keeps **1024**.
7. **Read path:** Accessibility `AXSelectedText`; fallback ⌘C with pasteboard restore.
8. **Output path:** expanded Status Capsule — **Copy** / **Close** / **Escape**. Does **not** auto-replace. Dictation phases stay click-through.
9. **Hotkeys:** dictation Carbon id `1`, Escape `2`, transform bindings `3…`. Chords must not collide with dictation or each other.
10. **Out of scope:** Replace button; per-binding paste mode; new models (TranslateGemma / Hy-MT); arbitrary BCP-47 outside curated list; cloud LLM.

## Consequences

- Product intent / architecture document a secondary loop; Ready state still does **not** require a transform model.
- `HotkeyService` registers N transform chords; Settings → Text actions shows a bindings list (moved from General by the approved settings-organization extraction; behavior unchanged).
- Transform fails clearly when Custom instruction empty, no selection, Accessibility denied, or no Ready MLX package for the binding.
- Dictation path passes `instructions: nil` so literal cleanup behavior is unchanged.

## Alternatives considered

- **Single shared instruction + one hotkey:** rejected; users need multiple actions.
- **Dedicated Translate-only models:** deferred; reuse Smart / Smart+ / Gemma.
- **Hard-coded RU↔EN only:** rejected; pair is user-configurable (default still ru↔en).
- **Reuse dictation cleanup mode for transform:** rejected; Off/Light would block transform.
- **Default ⌥⌘T:** rejected; conflicts with browser Reopen Closed Tab.
- **Auto-replace selection:** rejected for v1; breaks translate-while-reading.

## 0.8.0 clarification

[ADR-018](ADR-018-dictation-rules-and-cleanup-catalog.md) narrows new cleanup offerings to Qwen3 0.6B/Gemma while retaining installed Smart+ compatibility, and specifies bounded dictation preferences/v3 helper purpose independent of Translate/Custom. Existing engine/runtime/process/trust decisions remain; historical rationale above is retained.

## 2026-11-25 amendment — optional Translate-only package (Hy-MT3)

Maintainer asked for a separate test build that can translate a selection with Hy-MT3. This narrows the two statements above without replacing them: ADR-012's “no Translate-only models” and ADR-018's “offer Qwen3 0.6B + Gemma” become “no Translate-only model is offered implicitly, and one optional Translate-only package may be selected explicitly for a Translate binding”.

Decision, bounded to this experiment:

1. **One optional package, existing runtime.** `cleanup.hy-mt3-1.8b-4bit` (Apache-2.0, pinned snapshot `netprojects/Hy-MT3-1.8B-MLX-4bit` @ `b8458d180fbf10ecc0af2152e037709fb46ada06`, Tencent base `tencent/Hy-MT3-1.8B` @ `57bf8ed7fc31768b33da091fdfe0bd018d94567e`) runs through the existing `CarrotTypeCleanupHelper` and `mlx-swift-lm`. No second runtime, package manager, in-process MLX, network sink or distribution channel. `mlx-swift-lm` is pinned to 3.32.3 for the `hunyuan_v1_dense` loader; macOS deployment target stays 14.0.
2. **Explicit Translate-only choice.** The package appears in Models with size, license, download and delete controls and a RU/EN note that it is used only by the Translate-selection action; there is no recommendation badge or quality claim. A Translate binding may select it explicitly. It is never a `CleanupMode`, never the dictation/formatting/Smart mode, never offered for Custom, and never part of automatic fallback — not even when it is the only installed package. Installing it changes no binding, mode or default.
3. **Preserved defaults and bindings.** `TransformBinding.cleanupMode` keeps its previous meaning and value; a new optional `specializedModelID` field carries the explicit Translate-only choice. Absent key means the previous behavior, so older decoders ignore the added field and older saved bindings decode unchanged. Selecting a general model clears the override; switching Translate → Custom clears it and restores the binding's general model. Deleting the package removes only that reference and remaps to a Ready general model.
4. **Separated availability and fallback policy.** `TransformModelSelection` receives the binding kind, the requested model (general or specialized) and Ready packages. Explicit availability for a Translate picker is independent of the fallback order, which considers only Ready general Smart/Gemma models. A saved general selection that is missing falls back exactly as before; a saved specialized selection that is missing reports the configuration instead of silently substituting.
5. **Structured request, same helper contract.** Helper protocol v4 replaces the free-form `purpose` with `operation` (`dictation` | `custom` | `translate`) and adds optional `targetCode` and `specializedModelID`. `translate` with a specialized package requires: the known Hy package ID, a curated target code, no instructions and no dictation rules, the exact package directory inside the Application Support path jail, and the pinned revision marker. Dictation, custom and unknown combinations are rejected before model loading.
6. **Hy prompt and bounds.** Hy uses Tencent's default English instruction with the full target-language name and the source text after a blank line; no Qwen thinking, dictation rules, “Текст:” framing or markdown/quote stripping. Generation is constrained (greedy for reproducible smoke; card sampling evaluated separately), bounded by source length and the 8K context, and only a completed stop with non-empty output reaches the capsule. Length, cancellation, timeout (120 s), tool-call or empty results are reported as a visible failure with no partial translation.
7. **Test build only.** The deliverable is a local signed Debug build. No public release, tag, merge, push, appcast, stable-app replacement or user preference/model-storage migration.

This is not a general Translate-only catalog policy: any further package or language pair outside the curated target list needs a new decision. ADR-003/009/015/016 remain in force (catalog, out-of-process helper, pinned Hub revision + path jail, Ultra-only STT).

### 2026-11-25 review follow-up (R2)

Independent review of the first Debug requested changes. The narrow rules above are unchanged; these are corrections within them:

- A missing/unread explicit Hy choice resolves to the binding's saved companion general mode first (Gemma stays Gemma), then the previous Smart/Gemma order. A temporary fallback never rewrites `cleanupMode` while `specializedModelID` remains saved; only a general requested mode may adopt and persist a general fallback.
- The pinned package requires `LICENSE.txt` and `NOTICE` at install and relaunch, asserts `quantization.mode == "affine"` in addition to 4-bit/group 64, and rejects required/shard files that are symlinks or resolve outside the package directory (file-level confinement on top of the directory jail).
- Download cancellation is forwarded to the Hub task and normalized to cancellation, so Cancel reports “not downloaded” without publishing readiness; a partial snapshot remains resumable by explicit Retry, and Delete removes only that package directory.
- The “Рекомендуется для перевода” wording was retained in R2 because the maintainer explicitly requested it at that stage; after the owner's manual quality comparison it was removed in R6 (2026-11-25). Hy remains an optional explicit Translate-only choice with no quality claim. Quality defects remain documented.

### 2026-11-25 R3 — single Ready commit (cancel/SHA race)

The R2 re-check approved the Debug but recorded a narrow Low race: a Cancel that arrives after the transfer while the ~1 GB SHA-256 is running could still write `.ready`/`.hub-revision` even though the UI reported “not downloaded”. R3 makes readiness publication a single host commit:

- The background downloader no longer writes markers. `ModelManager` writes `.ready` + pinned `.hub-revision` in one synchronous commit on the main actor, serialized with `cancelDownload`, and only for the current per-package download generation.
- SHA-256 and validation check cancellation cooperatively per chunk; a canceled or superseded task cannot publish readiness or clear a newer operation. Cancel acts only on an active download; canceling an already committed/installed package is a no-op and never removes markers or files.
- A partial package remains on disk for explicit Retry (Hub resume); weights are never deleted by Cancel.
- `.ready` + `.hub-revision` are both required for a Ready Translate-only package, so either marker alone is not treated as installed.

### 2026-12-01 amendment — Test-only lifted for stable 0.13.0

The owner directly ordered the combined product set, including Hy-MT3, to be prepared and published
as stable CarrotType **0.13.0 (38)**. This amendment supersedes only point 7 of the 2026-11-25
Hy-MT3 amendment, and only for that release: the optional Translate-only package is approved for
the production Release, public tag, signed appcast and stable update feed.

Every other rule of the 2026-11-25 amendment remains in force: explicit Translate-only choice,
no recommendation badge or quality claim, never a `CleanupMode`, dictation/formatting/Smart/Custom
mode or automatic fallback, helper protocol v4, pinned revision/artifact checks and the helper path
jail, and unchanged saved bindings and storage semantics. The original experiment and its
Debug-only evidence are not rewritten: “test build only” was a stage gate, and this section records
the owner-authorized removal of that gate for 0.13.0.

No further package, target language or later release is authorized by this amendment.
