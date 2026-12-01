# ADR-018: Two offered cleanup models and bounded dictation rules

## Status

Accepted for implementation in 0.8.0 — maintainer explicitly chose Qwen3 0.6B + Gemma, added independent System/Light/Dark theme, then instructed implementation of the current stage. Publication requires its own Debug/manual gate.

## Context

The maintainer wants fewer offered cleanup models, control over dictation formatting and independent theme selection. Existing prompts use a single fixed editor instruction; transform instructions replace it. Reusing that replacement slot for dictation preferences would erase baseline constraints and risk changing selection transforms. Existing Smart+ users must retain their useful settings/weights. Synthetic evaluation also exposes literal losses despite a preservation prompt.

## Decision

Offer Qwen3 0.6B and Gemma 4 E2B for new cleanup/transform choices. Keep Off/Light. Retain the Smart+ catalog record, runtime and installed weights for existing active selections/bindings and Storage, marked legacy/non-downloadable; never suggest it for new choices or fallback. Existing selections continue until explicitly changed. Correct Gemma license metadata to Gemma (the pinned upstream card), retaining model revisions. This narrows ADR-003/005/010 offerings, not their history.

Persist bounded local DictationRules (three cleanup switches, preserve/paragraph layout, at most 1000 characters of additional preferences). Snapshot them when dictation starts. A shared prompt builder always keeps literal-cleanup constraints; these preferences do not use the transform instruction-replacement slot. Versioned helper v3 carries explicit purpose and rules; rejects incompatible requests. Translate/Custom retain their independent instructions/framing and model selection.

Light removes only unambiguous hesitation tokens, preserves line breaks and meaningful words such as 'like'/'ну'. Empty LLM output remains a visible fallback rather than silent loss of speech. Deterministically empty Light results deliver no insertion/history/statistics. LLM generation uses token-based input/output budgeting, context preflight and completion stop reason; a length-limited/invalid result is rejected instead of inserted. Conservative protected number/negation/URL/code/outer-quote/language checks reject observed losses to visible Light fallback, with possible false rejections of valid edits. This is not a guarantee of semantic fidelity; evaluate real model output separately. Do not strip meaningful quotes/code from dictation results.

Text-only trial reserves the existing installation/operation gate and uses the same formatting path with a captured configuration; no microphone, pasteboard, recovery history or statistics. Cancellation/quit join helper teardown before releasing the gate. No transcript persistence.

System/Light/Dark is a separate local preference, System default; apply live to app windows/sheets/Capsule without remounting Settings or changing the system. Keep semantic menu template behavior and accessibility preferences.

No new STT/runtime/network/trust/dependency is introduced; ADR-009 process-per-request and signing, ADR-012 transforms and ADR-016 Ultra-only STT remain. GigaAM is deferred. User model deletion/download remains explicit. Future releases retain signed Debug/manual and separate publication authorization.

## Accepted rework — explicit rules and separate tone (2026-11-10)

Maintainer approved the R1–R4 completion plan by instructing «продолжаем тогда?». Extend the existing value contract, preserving saved fields/custom text with defaults for absent new keys. Add opt-in exact whole-word removal (comma/newline-separated words, bounded), lowercase prose, omit final sentence full stop, and separate opt-in business tone. No natural-language rule parser. Off continues to mean no baseline cleanup/model; explicit exact controls apply independently even with Off, clearly labelled in UI. New exact controls default off/empty; business tone remains saved but inactive without a model.

Order: remove explicitly listed whole words before model/base processing, then model or safe Light fallback, then exact controls again. Lowercase prose, including names, but preserve fenced/inline code, URL/email and identifiable technical tokens. Final full-stop removal preserves ?/!, ellipses, decimal/version numbers and recognised abbreviations, and operates inside closing quotation marks. Ambiguous abbreviations may conservatively retain the point; disclose examples. Empty final text never inserts/counts. Exact operations are idempotent. Validation compares model output with the explicitly word-filtered input, so permitted word removal is not rejected as loss.

Business tone uses its own dictation prompt, retaining fact/intent/question/negative/numeric/code constraints and independent transform instructions. No guarantee of semantic fidelity; fixed plus held-out real-model evaluation gates readiness. Report exact-controls completion separately from model generation, unchanged output and model failure. Tone rewriting rejects both removed and invented question marks; ordinary literal cleanup retains its prior ability to punctuate an unpunctuated spoken question. Use typed non-sensitive failure categories (missing, budget, timeout, incomplete, rejected, other); fallback retains exact controls. No transcript logging, engine/weights/runtime/network/trust changes. Signed Debug and manual/publication gates remain.

### Personal exact replacements (2026-11-25)

Add an ordered, bounded local list of literal pairs to the same `DictationRules` value and
`carrottype.dictationRules.v1` payload. Absence means an empty list; a malformed new field or a
single invalid row must not reset the legacy flags, removed words or custom text. Decoding is
per-element, the first valid pair for a canonical trigger wins, ids are made unique in memory, and
loading never rewrites the profile. Bounds are 64 pairs, 128 trigger graphemes and 256 replacement
graphemes; the UI explains overflow instead of truncating input. Edge horizontal whitespace is
trimmed, empty/multiline/control input is rejected (Tab is allowed inside the trigger), the trigger
must start and end with a letter or digit, and an exactly identical pair is useless. A case-only
difference is allowed.

Matching compares NFC + Unicode case folding with a fixed locale by grapheme, without
transliteration, diacritic stripping, alphabet-confusable mapping or е/ё equivalence. Runs of Tab or
Unicode Zs (including NBSP) are interchangeable inside a trigger; line breaks are not separators.
Punctuation is literal. Adjacent boundaries follow the existing exact-word boundary class (letters,
marks, numbers, underscore, U+0027/U+2019 and U+002D/U+2010/U+2011), while em dashes and outer
quotes are boundaries. Code and recognized URL/email ranges keep the existing `mapProse` protection.
A technical identifier span may match only when it is exactly the explicit trigger or is contained
inside a longer explicit trigger; a longer technical identifier still blocks a shorter trigger
(`fox` must not alter `foo.fox`). A trigger containing a recognized URL, email or backtick is
rejected in validation with a clear UI error instead of being saved as a silent no-op.
Selection is deterministic: earliest start, longest range at that start, used ranges skipped,
duplicates resolved by the first valid pair, and restored values are never rescanned.

Explicit removed words run first. Personal triggers are then located in the remaining prose and
represented by session-only technical tokens before Light/model work; the literal replacement value
never enters that work. Exact case/final-period controls run on the tokenized text, then a one-pass
slice assembly restores the literal right-hand side. The cleanup helper receives no pair list and
rejects a request that still carries one. The host verifies the exact token set, order, count,
boundaries and standalone prose placement; a dropped, duplicated, reordered, case-changed or
code/URL-moved token discards the whole model result and uses visible Light fallback with the
`rejected` reason. Markers and user pairs never enter logs, UI, pasteboard, history or statistics.
A literal occurrence of the same phrase is replaced as well; the UI explains that the pair must be
removed or edited to keep it.

Off, Light and model paths share this final insertion, so the right-hand side is byte-literal while
surrounding prose still receives exact controls. A phrase formed after word deletion can match; a
deleted trigger is not restored. Live draft, Escape draft Copy, Translate/Custom transforms and the
generic text insertion handler remain on their existing paths. No new engine, package, network sink,
permission or learning is introduced.

### Spoken numbers as digits (2026-12-01)

Add an independent `numbersAsDigits` opt-in to the same `DictationRules` payload (missing key means
false, so old profiles stay byte-identical). This is an exact, deterministic rule, not a prompt and
not a new engine. It runs after explicit word removal and personal replacement tokenization, before
Off/Light/model work, and again with the other exact controls on the final text. Scope v1 is
cardinals plus an explicit spoken dot marker (`точка`, `dot`, `point`) between parts: `двадцать один`
→ `21`, `четыре точка двадцать` → `4.20`. Adjacent number words without a marker are converted
separately, never joined into a guessed version (`два три` → `2 3`, not `2.3`/`23`). Protected
code/URL/email/technical ranges and session replacement tokens keep the existing `mapProse`
boundaries, including leading/trailing spaces around protected spans, and already numeric literals
are unchanged. One deterministic parser handles RU and EN multi-scale cardinals; FluidAudio's NeMo
ITN is deliberately not used because it also rewrites times, currency, ordinals and adjacent
cardinals outside v1 scope. A dotted component may join adjacent digit words (`ноль пять` → `05`),
while the same words without a dot stay separate.

Separator policy is frozen. An intra-cardinal continuation accepts only an ordinary space or a
hyphen (U+002D/U+2010/U+2011); newlines, CR, tab, NBSP, other whitespace, `,;:.!?…`, em/en dashes
and other punctuation end the value. The bridge around a whole-word dot marker (`точка`/`dot`/
`point`) accepts those compound separators plus the soft separators `,;:`, which are absorbed when
the chain succeeds (`four, point five` → `4.5`; `four point, five` → `4.5`). Newlines, tabs, NBSP,
sentence punctuation and em/en dashes are never bridges (`four — point five` → `4 — point 5`).
Tests cover defaults/reset, RU/EN cardinals, multi-scale and punctuation boundaries, no-marker
separation, soft versus hard marker bridges, protected prose, pipeline/late/idempotence and the
absence of ITN side effects (currency/time/ordinals). Phones, currency/dates, STT weights, GigaAM,
transform bindings and marker-free version guessing remain out of scope. Existing snapshots, helper
protocol, integrity guards and delivery paths are unchanged.

## Alternatives

- Delete Smart+ record/runtime/files: rejected, breaks existing active selections/bindings and user preservation requirements. Retain a compatibility-only record instead.
- Use generic transform instructions for preferences: rejected, replaces baseline dictation policy and couples the two workflows.
- Rely only on a preservation prompt/fixed word-count generation cap: rejected after observed model loss and token/output-length concerns.
- Replace the MLX runtime or STT/model weights: outside authorized scope; keep existing pinned packages.

## Consequences

New users see fewer models; legacy packages still require explicit deletion. Dictation preferences and theme add small local versioned preferences, without transcript storage. Conservative validation can fall back on otherwise valid edits, and model compliance/semantic fidelity remains imperfect. Qwen comparative quality/latency/RAM and full interactive/system-theme/device checks remain unverified. The per-version signed Debug/manual/publication gate is unchanged.

## Debug feedback: custom rule priority and intent preservation

Maintainer tested Gemma with explicit word removal, final punctuation, lowercase and business tone, and supplied a local evaluation text. Custom presentation/word rules override the generic filler/capitalization defaults; meaning/language/facts/values/code protection stays higher priority. An explicitly requested tone may change wording while retaining facts, questions, intentions and certainty; default/no-custom formatting stays literal. No generic transform instruction replacement or new engine.

Actual AppState text-trial evaluation confirmed delivery of rules but inconsistent model compliance. Broad few-shot style examples contaminated unrelated casing/removal requests and were rejected. Losing an existing question mark is now conservatively rejected to visible Light fallback, to avoid presenting a question as an asserted decision (valid edits can also be rejected). Result UI always names the actual applied mode and makes fallback prominent. These controls do not prove semantic fidelity or make combined/business rules dependable; further quality acceptance is open. User text remains local evaluation input and is not committed as a fixture.


### First-sentence initial case (maintainer addition)

Add an independent `lowercaseFirstLetter` opt-in (missing saved key defaults false). After model/base/fallback and word removal, lowercase only the first letter, skipping leading punctuation/space/digits/emoji; preserve all remaining case, including names and later sentences. If a protected code/URL/email/technical token leads the text, leave the start unchanged rather than editing data or advancing to a later sentence. Full prose lowercase takes precedence, with the redundant first-letter toggle disabled but its saved value retained. No prompt, model/runtime, transform or default change.

## Settings location (2026-11-12)

The approved settings-organization extraction moves the dictation shortcut and the existing
formatting selector, exact rules, model preferences/My Rules and text trial into Settings →
Dictation; General now holds application preferences only. The Ready-only cleanup selection still
uses the same `ModelManager` path as Models. This is a location/UI change, not a change to the
decisions above: rules, prompt purpose, persistence keys, models, helper protocol and validation
are unchanged.

## 2026-11-25 cross-reference — optional Translate-only package

[ADR-012](ADR-012-selection-transform.md) gained a narrow amendment allowing one optional
Translate-only package (Hy-MT3 1.8B 4-bit) to be selected explicitly for a Translate binding. It
does **not** enter the offered dictation/formatting catalog or `CleanupMode`: it is never Smart,
never a dictation fallback, and it is not listed in the dictation/formatting model picker. The
dictation rationale above — two offered cleanup models, bounded rules, literal-cleanup fidelity —
is unchanged.
