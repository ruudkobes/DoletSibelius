# TODO

The work backlog for this repo. One file, plain markdown, no tooling.

## How this file works

- **Sections**: `Now` (at most three items, what is actually being worked on), `Next` (ready to pick up, ordered by value), `Later` (worth doing, not yet shaped), `Done` (kept for a while as a changelog, then pruned).
- **Item format**: a `### T-nnn Title` heading followed by these fields. IDs are never reused; take the next free number.
  - `Priority` P1 (blocks other work or fixes wrong output) · P2 (clear value) · P3 (nice to have)
  - `Area` `tests` · `exporter` · `harness` · `docs` · `release`
  - `Why` one or two sentences of motivation
  - `Done when` observable acceptance criteria, testable without the author present
  - `Where` functions or files to start from (optional)
  - `Notes` anything learned while working on it (optional)
- **Picking up work**: move the item to `Now`, add `Owner: <name>, started <date>`. If you stop before finishing, write what you found under `Notes` and move it back.
- **Finishing**: move to `Done`, replace `Owner` with `Done: <date>, <commit or PR>`. Every exporter change must ship with its golden-file update in the same commit, and `tests/run-tests.sh` must be green.
- **Adding items**: anything concrete enough to have a `Done when`. Vague ideas go under `Later` as a one-liner until they are shaped. `@todo` comments in `Dolet8.plg` are the upstream author's backlog; when one is picked up, reference it by function name here and delete the comment when done.
- **For Claude Code**: read `Now` and `Next` before starting; propose new items here rather than in chat when you notice gaps.

## Now

(empty)

## Next

## Later

### T-001 Fixture builder plug-in (deferred)
- Priority: P2 · Area: harness · A `Dolet8Fixtures.plg` with `Build(spec, sibPath)` that generates small feature-isolated `.sib` files from a JSON spec over Sibelius Connect, so each exporter change can ship with a tiny test. Dolet reads the same ManuScript model the builder writes. Shape when the corpus becomes the bottleneck.

### T-002 Fixture spec for notations and text (deferred)
- Priority: P3 · Area: harness · Tuplets, lyrics, text styles, lines, articulations, grace notes in the spec. After T-001.

### T-004 Chord-symbol regression case (deferred)
- Priority: P2 · Area: tests · A score with 40+ distinct chord symbols and a human-reviewed golden, to pin `ParseChordText*`/`ParseSuffixElement*` before T-010/T-011.

### T-010 Chord symbol international roots (Do, Re, H)
- Priority: P3 · Area: exporter · `@todo` in `WriteChordSymbolText` and `GetSuffix`. Pin current behaviour with T-004 first.

### T-011 Refactor chord parsing by responsibility
- Priority: P3 · Area: exporter · Only after T-004 pins behaviour. The length-based split is deliberate; any restructuring must keep goldens identical.

### T-013 Beams over barlines
- Priority: P3 · Area: exporter · `@todo` in `WriteMeasure` ~line 1547; needs lookahead into the next bar.

### T-015 Figured bass: changes under a note and extensions
- Priority: P3 · Area: exporter · Listed as not yet exported in `Dolet8Readme.html`.

### T-017 Staff-spacing gaps for system objects and vocal staves
- Priority: P3 · Area: exporter · `@todo` in `InitializeMeasure` ~line 834 and `InitializeStaffLayout` (vertical justification). Currently logged as `ExtraSpacesAbove/Below` PIs.

### T-018 MusicXML round-trip cases
- Priority: P3 · Area: tests · Open third-party `.musicxml` in Sibelius, export with Dolet, compare selected elements. Free fixtures at the cost of depending on Sibelius's importer.

### T-019 Windows path corruption workaround
- Priority: P3 · Area: exporter · `@todo` in `Run`: `SelectFileToSave` returns corrupted data when saving to a parent folder with a shorter name. Verify whether current Sibelius still has the bug before working around it.

### T-020 Performance profile of a large export
- Priority: P3 · Area: exporter · The corpus case takes ~7.6 s. Use `Sibelius.ResetStopWatch`/`GetElapsedSeconds` around `WriteMeasure` phases to find hotspots before optimising anything.

### T-023 Note under a percussion clef tied into a pitched note
- Priority: P3 · Area: exporter · A note written while a temporary percussion clef is in force and tied to a note after the pitched clef exports as `<unpitched>` with a tie to a `<pitch>` note; readers may drop the tie. Needs a look-ahead along the tie in `WriteNote`; only for `PercussionClefOnPitched` staves.

## Done

### T-022 Pitched clef at the end of a bar does not end the percussion clef state
- Priority: P1 · Area: exporter
- Done: 2026-12-11, ffaec89, released in 8.4.1. Confirmed by the user who reported it: the synth part exports pitched notes after the treble clef.
- Why: after T-021 one part of the reporter's score (a synth, single staff) still exports everything after the treble clef as `<unpitched>`. Its export shows the `<clef>` written as the last item of the bar, so `WriteClefStyle` ran, yet the state stayed. The T-021 reset depended on `GetInstrumentTypeAt` at the position of the pitched clef returning a pitched instrument; that is the only condition that can have failed.
- Done when: the reporter's synth part exports `<pitch>` after the treble clef, the other parts are unchanged, and `tests/run-tests.sh --restart` is green.
- Where: `WriteClefStyle`, global `PercussionClefOnPitched`.
- Notes: the suite is green with the fix loaded; the corpus has no case for it, so that only shows no regression. No reproduction was built. The fix no longer asks for the instrument at the pitched clef; `PercussionClefOnPitched` records, when the percussion clef starts, that the clef and not an unpitched instrument made the staff unpitched. Not established: what `GetInstrumentTypeAt` returns there (null or something else) and why only this part is affected; a clef stored at position = bar length is the suspect. `PercussionClef` is one global holding one staff number, so percussion clefs on both staves of a grand staff at once are still not tracked.

### T-021 Pitched clef after a percussion clef leaves the staff unpitched
- Priority: P1 · Area: exporter
- Done: 2026-12-11, 7f03840, released in 8.4. Confirmed by the user who reported it, on their own score. Reviewed by reading the code; the corpus has no case for it (its only percussion clef is a real unpitched part) and the suite was not run for this change. `TabClef` has the same shape (a tab clef on a non-tab instrument is never cleared by a later clef) and was left alone.
- Why: `WriteClefStyle` sets `PercussionClef` when it writes a percussion clef on a normal notation staff, and nothing cleared it when a later G/F/C clef arrived. Every following note in the staff was written as `<unpitched>`, and the part lost its key signatures (`InitializeMeasure` skips keys while `PercussionClef >= 0`).
- Done when: a pitched staff with a percussion clef change followed by a treble clef exports `<pitch>` again after the treble clef, and `tests/run-tests.sh --restart` is green.
- Where: `WriteClefStyle`.

### T-009 Mid-bar instrument changes
- Priority: P2
- Area: exporter
- Why: `InitializeMeasure` has `@todo !!! This does not handle mid-bar instrument changes`; an instrument change not at position 0 exports with the wrong sound or transposition for part of the bar.
- Done when: a hand-made case with an instrument change mid-bar exports an `<instrument>`/`<transpose>` change at the correct `<direction>` offset, MusicXML validates, and the golden is reviewed.
- Where: `InitializeMeasure`, `WriteInstrumentChange`
- Done: 2026-09-06. No exporter behaviour change was needed: `WriteInstrumentChange` already writes the transposition (`<transpose>`, or `<for-part>` for a concert-pitch score) in an `<attributes>` element at the change position when notes follow, postpones it to the next bar start otherwise, and `AssignCurrentPartInstrument` switches the `<instrument>` id from the change onwards. `InitializeMeasure` only decides the bar-start state and compares against the `LastTranspose*` values that `WriteInstrumentChange` updates, so nothing is quantized to bar boundaries. Verified with a throwaway plug-in that added a Trumpet in Bb change at position 512 of bar 1 of the corpus score over Sibelius Connect: `<for-part>` with diatonic -1 / chromatic -2 appears before the note at 512, notes from there use `P1-I2`, measure 2 repeats nothing, concert pitches unchanged. The stale `@todo` and an unused `oLastInstrumentType` were removed. Corpus unchanged.
- Notes: with that instrument change added to the open, unsaved score, Sibelius exported at roughly 5 bars per second at full CPU instead of the usual 8 s for the whole score; the run was cancelled and Sibelius restarted. Not investigated; the saved corpus has no instrument changes.

### T-012 Cross-bar double tremolos
- Priority: P3
- Area: exporter
- Why: `HasDoubleTremolo` used `NextItem`, which only searches the current bar, so a double tremolo from the last note of a bar to the first note of the next was dropped entirely.
- Done when: such a tremolo exports `<tremolo type='start'>` on the last note and `<tremolo type='stop'>` on the first note of the next bar, with the same duration check as within a bar; corpus unchanged.
- Where: `HasDoubleTremolo`
- Done: 2026-09-06. Corpus unchanged (no double tremolos). Verified with a throwaway plug-in that set `DoubleTremolos = 3` on the last quaver of bar 1 of the corpus score over Sibelius Connect: start in measure 1, stop in measure 2, well-formed. The tremolo state was already per part, so the stop needed no change.

### T-016 Fingering substitutions and alternates
- Priority: P3
- Area: exporter
- Why: `WriteText` only accepted single digits 0-5 as fingerings; `2-1` and `(5)` fell through to `<words>`, losing the MusicXML `substitution` and `alternate` attributes.
- Done when: fingering text `2-1` (spaces allowed) exports `<fingering>2</fingering>` followed by `<fingering substitution='yes'>1</fingering>`, `(5)` exports `<fingering alternate='yes'>5</fingering>`, single digits are unchanged, anything else still becomes `<words>`.
- Where: `WriteText`, `GetFingeringParts`, `IsFingerDigit`, `WriteFingering`
- Done: 2026-09-06. Corpus unchanged (it has no fingerings). Verified with a throwaway plug-in that added `2-1`, `(5)`, `2 - 1`, `3` and `2-x` to the corpus score over Sibelius Connect and exported without saving: all five came out as specified and the file is well-formed. Multi-line fingerings (`\n\`) keep their per-line offset handling.

### T-014 Lyric elisions write the separator the reader sees
- Priority: P3
- Area: exporter
- Why: `WriteLyricContent` wrote an empty `<elision/>` unless every elision in a lyric used the same character, and never for regular spaces. Importers render an empty elision as an undertie or nothing, so "1. 'k Ben" came out as "1.‿'k‿Ben".
- Done when: each `<elision>` carries the character(s) that separated the syllables in Sibelius: space and hard space as themselves, underscore as an undertie, soft hyphen as a hyphen; mixed lyrics handled per boundary.
- Done: 2026-09-06. Corpus: 36 empty elisions became `<elision> </elision>`; no other change. The two `@todo` comments in `WriteLyricContent` are gone.

### T-008 Fix untranslated localisation strings
- Priority: P3
- Area: exporter
- Why: French, Italian, Spanish and Japanese cases in `Dolet8Parts.plg` and `Dolet8BatchExport.plg` contain English text, and `WriteXML`'s error trace is English-only (`@todo Internationalize` in `WriteXML`).
- Done when: every `case` in every `LocalizeData` has all keys translated (machine translation reviewed by a speaker is acceptable); the `WriteXML` trace uses a `_WriteError` Data entry with translations.
- Done: 2026-09-06. Machine translations, not yet reviewed by a speaker. Also fixed the French batch text that said "fichiers Finale" and a stray "L" in the Japanese progress title. Corpus unchanged.

### T-005 Single source of truth for the version string
- Priority: P2
- Area: release
- Why: "8.3" is hard-coded in ~14 places (six dialogs, seven `LocalizeData` cases, `InitializeXML`). Drift is guaranteed on the next bump.
- Done when: a `_DoletVersion "8.3"` Data entry exists; `InitializeXML` writes `'Dolet ' & _DoletVersion & ' for Sibelius'`; `LocalizeData` builds `_AboutVersion` from it; About dialog Text controls read `_AboutDolet`/`_AboutVersion`/`_AboutCopyright` through their `Value` binding (verify in Sibelius that a Text control shows a bound Data variable); the CLAUDE.md release checklist shrinks to two places (Data entry and readme). Golden files unchanged except the `<software>` line if the version is bumped.
- Where: `InitializeXML` line ~146, `LocalizeData`, `AboutBox*` dialogs, `ShowAbout`
- Done: 2026-09-06. `_DoletVersion "8.3"` is the only occurrence left in the code; the six dialogs stay for their translated title bars, their Text controls are bound. Verified live: About dialog shows the bound texts, `<software>` line unchanged, corpus green.
- Notes: calling `Dolet8.ShowAbout` over Sibelius Connect while the Quick Start window is open hangs the Connect host (the dialog never appears and later handshakes get no reply); close Quick Start first. Sibelius reopens the last score on relaunch, which skips Quick Start.

### T-018 Hands-free test cycle
- Priority: P1
- Area: harness
- Why: every test run needed a human to reload the plug-in in Sibelius and approve the Sibelius Connect session, so work on the exporter could only proceed at the pace of someone sitting next to it.
- Done when: one command installs the working-tree plug-ins, restarts Sibelius, approves the Connect prompt and runs the suite with nobody present.
- Done: 2026-09-06. `tests/run-tests.sh --restart` via `tests/harness/sibelius-ui.sh` (AppleScript/System Events; the host app needs Accessibility permission). Full cycle on the one-case corpus: 26 s. Sibelius refuses nothing on quit when Dolet8Test has closed its scores; the runner stops instead of force-quitting if a save prompt appears.

### T-007 Version-gate flags for Sibelius 2023 and later
- Priority: P2
- Area: exporter
- Why: `AtLeastSib202212` is the newest flag. Sibelius 2023.x to 2026.x added ManuScript features (check the current manual's change list) that Dolet cannot use until gated. Also the current nested-`if` ladder makes adding a flag error-prone.
- Done when: flags are independent comparisons; one new flag per relevant Sibelius release that added ManuScript API; CLAUDE.md lists them; corpus unchanged.
- Where: `InitializeData` lines ~6490-6530
- Done: 2026-09-06. Flags are now independent comparisons; corpus unchanged.
- Notes: the local manual copy has no per-version change list (its only dated note is the 2024.3 `DynamicParts` behaviour change, which Dolet does not depend on), so no new flags were added. Add `AtLeastSib2023xx`/`2024xx` flags when a concrete API need appears.

### T-006 Make ShowTrace a Data setting
- Priority: P3
- Area: exporter
- Why: Debugging requires editing `InitializeData` and risks committing trace-on builds.
- Done when: `InitializeData` no longer assigns `ShowTrace`; the `ShowTrace` Data entry holds `"0"`; every `if (ShowTrace)` still behaves (note: in a boolean context a non-numeric string is 0, so the value must be `"0"`/`"1"`, not `"false"`/`"true"`); documented in CLAUDE.md.
- Done: 2026-09-06. Corpus unchanged.

### T-003 Mask layout blocks in the normaliser
- Priority: P2
- Area: tests
- Why: `<defaults>`, `<print>` and staff/system distances depend on the Sibelius version and house style, not on Dolet. A Sibelius upgrade would fail every case at once and hide real regressions. The existing corpus case already emits 9 `<?DoletSibelius ExtraSpaces...?>` layout PIs.
- Done when: `tests/normalize.py --mask-layout` strips `<defaults>`, `<print>` and `<staff-layout>`/`<system-layout>` blocks; `run-tests.sh` enables it when `tests/corpus/<case>/mask-layout` exists; default remains exact comparison.
- Where: `tests/normalize.py`, `tests/run-tests.sh`
- Done: 2026-09-06, a1c317b. Masking is line-based (Dolet writes one element per line); no corpus case opts in yet.

### T-000 Regression harness
- Done: 2026-09-06, 330d568
- Golden-file suite in `tests/` driven over Sibelius Connect; documented in `tests/README.md` and CLAUDE.md. The corpus itself (`tests/corpus/`) is gitignored and local-only: the scores are personal arrangements.
