# Selection Transform

## Metadata

- Feature ID: F-002
- Title: Selection Transform (bindings + bidirectional Translate)

## Traceability

- Product Intent Link: docs/product-intent.md
- Roadmap Item: Selection Transform (ADR-012)
- Related ADRs: docs/decisions/ADR-009-out-of-process-smart-cleanup.md, docs/decisions/ADR-012-selection-transform.md
- UX Spec: docs/specs/ux-setup-status.md

## Problem

Users need a fast, private way to run instructions (translate, summarize, restyle) on text they already selected in another app, without cloud upload and without opening a chat UI — including cases where replacing the selection is impossible or undesirable (browser, PDF). Multiple shortcuts should map to different actions and models.

## Proposed Behavior

1. User selects text in the frontmost app.
2. User presses a transform **binding** hotkey (fresh default: one Translate binding on **⌥'**, pair **ru ↔ en**).
3. CarrotType reads the selection (Accessibility, with ⌘C fallback).
4. **Translate** bindings: detect language against the configured pair → flip to the other side → dynamic translate prompt. **Custom** bindings: use the binding’s instruction text.
5. On-device MLX helper runs with the resolved instruction and the binding’s Smart/Smart+/Gemma package.
6. Result appears in an expanded Status Capsule: optional direction (`EN → RU`), **Copy** / **Close**; Escape dismisses. Selection is not replaced.
7. Settings → General: bindings list (hotkey, kind, model; pair pickers for Translate; TextEditor for Custom); max 5.
8. **Optional Translate-only package (2026-11-25).** A Translate binding may explicitly select the optional `cleanup.hy-mt3-1.8b-4bit` (Hy-MT3 1.8B 4-bit, Apache-2.0) shown in Models with a RU/EN note that it is used only by “Translate selection” (no recommendation badge or quality claim). It is not a `CleanupMode`: it is absent from dictation formatting, Smart, Custom pickers and automatic fallback, and installing it changes no saved selection. The binding keeps its general `cleanupMode` plus an optional `specializedModelID`; selecting a general model or switching to Custom clears the specialized choice. With Hy the helper receives a structured v4 translate request (target code, no instructions/rules) and uses Tencent’s default instruction frame with a bounded, EOS-checked generation.

## Acceptance Criteria

- Translate binding flips both ways for the user-configured pair (default ru↔en).
- Custom binding on another chord does not run language detect.
- Works when post-dictation formatting is Off/Light if the binding’s MLX package is Ready.
- Result shows in Capsule without changing the source selection; Copy / Close / Escape as specified.
- Empty Custom instruction / no selection / missing model surface a clear local error.
- Chord conflicts with dictation or another binding are rejected in capture UI.
- Dictation hotkey and literal cleanup behavior are unchanged.
- Hy-MT3 is offered only in the Translate model picker and only when its package is Ready; it is never the default, never a fallback and never available to Custom, dictation or Smart.
- A saved binding with Hy still loads when the package is missing/not Ready; the picker explains the selection and no silent substitute result is shown.
- Old saved bindings (no `specializedModelID`) decode and behave exactly as before; deleting Hy clears only its references.
- The helper rejects Hy requests from dictation/custom operations, with instructions/rules, with an arbitrary target code, with a non-Hy or escaping directory, or without the pinned revision.

## Verification Plan

- Manual: fresh install → Translate ⌥', pair RU↔EN; select EN → Capsule RU; select RU → Capsule EN.
- Manual: change pair to EN↔DE; verify flip.
- Manual: short “OK” → preferred target (UI locale if in pair, else languageB).
- Manual: Custom summary on a second hotkey.
- Manual: conflict — cannot duplicate chord / match dictation.
- Manual: formatting Off + Smart Ready → transform still runs.
- Manual: dictation ⌥/ still pastes at caret.

## Documentation Impact

- ADR-012; architecture, roadmap, ux-setup-status, constraints.
