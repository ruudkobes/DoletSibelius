# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

Dolet 8 for Sibelius: a MusicXML 4.0 exporter written in **ManuScript**, the plug-in language embedded in Sibelius Ultimate. Open-sourced by MakeMusic under MIT (v8.3, Jan 2023) and no longer maintained upstream. Requires Sibelius Ultimate 2019.5+. Four plug-ins ship together and install as the "MusicXML" submenu:

| File | Menu item | Role |
|---|---|---|
| `Dolet8.plg` (26.5k lines) | Export MusicXML | The exporter. All logic lives here. |
| `Dolet8Parts.plg` | Export Parts to MusicXML | Loops `DynamicParts`, calls `Dolet8.SetXMLFileNameForPart` + `Dolet8.ExportXML` |
| `Dolet8BatchExport.plg` | Translate Folder of Scores to MusicXML | Opens each `.sib` in a folder, calls `Dolet8.SetXMLFileName` + `Dolet8.ExportXML` |
| `AboutDolet8.plg` | About Dolet 8 for Sibelius | Calls `Dolet8.ShowAbout()` |

Cross-plug-in calls use the plug-in's file name as an object: `Dolet8.ExportXML()`. The satellites are thin; treat `Dolet8.plg` as the codebase.

## Backlog

[TODO.md](TODO.md) is the work backlog and documents its own conventions at the top. Read its `Now` and `Next` sections before starting work, move an item to `Now` when picking it up, and add new items there rather than leaving loose notes in chat or code.

## No toolchain: how to build, run, test

There is no compiler, linter, or test runner. ManuScript is interpreted inside Sibelius; syntax errors surface only when the plug-in runs (Sibelius opens its plug-in editor at the failing line).

- **Install/run**: copy the `.plg` files into the per-user plug-in folder and restart Sibelius (or File > Plug-ins > Edit Plug-ins > Unload/Reload):
  ```sh
  mkdir -p ~/Library/Application\ Support/Avid/Sibelius/Plugins/MusicXML
  cp *.plg ~/Library/Application\ Support/Avid/Sibelius/Plugins/MusicXML/
  ```
  Windows equivalent: `%APPDATA%\Avid\Sibelius\Plugins\MusicXML\`.
- **Test**: golden-file regression suite in `tests/` (see [tests/README.md](tests/README.md)). `tests/run-tests.sh --restart` is the command to use after every edit to a `.plg`: it installs the working-tree plug-ins, restarts Sibelius (which only reads `.plg` files at startup), auto-approves the Sibelius Connect prompt, exports every `tests/corpus/<case>/<case>.sib` through the `Dolet8Test.plg` harness, normalizes, and diffs against `expected.musicxml`. About 30 s plus export time, no human step; it stops rather than force-quitting if Sibelius asks to save a score. The corpus (scores **and** goldens) is **gitignored and local-only**; the scores are personal arrangements and must never be committed. Plain `tests/run-tests.sh` skips the restart (plug-ins already loaded), `--prepare`/`--compare` is the manual fallback, `--update <case>` accepts a reviewed diff as the new golden, `--install` only deploys the plug-ins. Run the suite before and after every change to `Dolet8.plg`. Search output for `<?DoletSibelius` — the exporter logs everything it could not translate as XML processing instructions (`LogError`), so new PIs mean new gaps.
- **Debug**: set the `ShowTrace` Data entry in `Dolet8.plg` to `"1"` (it is `"0"` in the repo; `InitializeData` no longer assigns it). Output goes to Plug-ins > Plug-in Trace Window via `trace(...)`. Sparse arrays and dictionaries need `.WriteToString()` to be traceable. The value must be `"0"`/`"1"`, not `"false"`/`"true"`: in a boolean context a non-numeric string is 0. Reset to `"0"` before committing.
- **Reloading after an edit**: Sibelius only reads `.plg` files at startup, so after editing use `tests/run-tests.sh --restart` (scripted quit and relaunch via `tests/harness/sibelius-ui.sh`, macOS, needs Accessibility permission for the host app). Without it, unload and reload in File > Plug-ins > Edit Plug-ins (the exporter is listed by its menu name, "Export MusicXML") or restart Sibelius, otherwise tests run the old code. ManuScript and Sibelius Connect cannot trigger a reload themselves.
- **Raw `"` in a method body breaks the whole plug-in** (Sibelius reports `Parse error near ""` at that method). This includes comments. Use single quotes or `Chr(34)`.
- **Syntax sanity without Sibelius**: braces are compulsory, every statement ends in `;`, and each method body must be a valid double-quoted string (see encoding rules). A quick balance check after editing:
  ```sh
  iconv -f UTF-16LE -t UTF-8 Dolet8.plg | tr -d '\r' | awk '{o+=gsub(/\{/,"");c+=gsub(/\}/,"")} END{print o, c}'
  ```

## File encoding and git (critical)

- All `.plg` files are **UTF-16LE with BOM and CRLF** line endings. This is what Sibelius writes and reads. Keep them that way — do not convert to UTF-8 in the repo.
- Read/grep via a UTF-8 shadow copy in the scratchpad: `iconv -f UTF-16LE -t UTF-8 Dolet8.plg | tr -d '\r' > /path/scratch/Dolet8.txt`. Edit by converting the changed content back: `iconv -f UTF-8 -t UTF-16LE` and re-add CRLF (`sed 's/$/\r/'`); verify with `file Dolet8.plg` (expect "UTF-16, little-endian, with CRLF"). Or edit the UTF-16 file directly with a tool that preserves BOM/CRLF.
- `.gitattributes` marks `*.plg diff=utf16`, but the textconv is not configured locally, so `git diff` shows binary. Enable once:
  ```sh
  git config diff.utf16.textconv "iconv -f utf-16le -t utf-8"
  ```
- `reference/` is **gitignored** (local-only copy of the ManuScript manual as markdown). It will not travel with the repo.

## ManuScript language rules (derived from the manual and this codebase)

Get these right; there is no compiler to catch you.

**Plug-in file format**
- A `.plg` is one `{ ... }` block of tab-indented entries: `Name "(params) { code }"` for methods, `Name "value"` for Data (string-only globals persisted across runs), a bare `Name` for a Data variable with no initial value, and `Name "Dialog" { ... }` for dialogs.
- **Method bodies are double-quoted strings.** Inside code use single quotes for string literals (`'<note>'`), escape a literal apostrophe as `\'`, and never write a raw `"` in code — use `Chr(34)` if you need one. Backslash is `\\`.
- Every plug-in needs `Initialize()` (calls `AddToPluginsMenu(_PluginMenuName, 'Run')`, once only) and `Run()`.

**Syntax**
- `=` is both assignment and equality. `!=` for not-equal. No `==`.
- `and`, `or`, `not` are words. Booleans are `True`/`False`. `null` is the null object.
- **`&` concatenates strings; `+` adds numbers.** `'2' + '2'` is 4. Force string conversion with `'' & x`; force numeric with `0 + x` (both idioms are used throughout).
- **No operator precedence**: strictly left-to-right. `2+3*4` is 20. Parenthesise every mixed expression.
- Integer division: `3/2` is 1.5 only if a float is involved; use `RoundDown/Round/RoundUp` to get integers.
- **`for i = a to b` stops *before* `b`** (exclusive). To include the last index write `to n + 1`. `step` is optional.
- `for each x in obj` iterates children; typed form `for each NoteRest n in staff` filters by type.
- `switch (x) { case (v) { } default { } }` — parentheses on `case`, braces mandatory, no fall-through.
- Braces are compulsory on every block, blocks may not be empty, `;` after every statement. `if/else` has no `else if` — nest a new `if` inside `else` (the codebase does this everywhere).
- Variables are untyped and undeclared. Locals are method-scoped; anything not a local is a Data global or a `Self` user property. A method with no `return` returns null/0/''.
- Strings are indexed via `Substring(s, start[, len])`, `CharAt(s, i)`, `Length(s)`, `Asc`, `Chr`, `SplitString`, `JoinStrings`. Zero-based.

**Data structures**
- `CreateSparseArray()` — the default array (JavaScript-like, zero-based, `.Length`, `.Push()`, `.Pop()`, negative indices from the end, unset elements are null and safe to read). Used ~260 times here. `CreateArray()`/`CreateHash()` are legacy; avoid.
- `CreateDictionary('k', v, ...)` — struct/hash; access `d['k']` or `d.k`. Used to return multiple values from a method (`oTypeData`, `oPitch`, `oDictClefData`).
- **Global arrays**: Data variables hold only strings, so `Dolet8` stores arrays/dictionaries as user properties of the plug-in object: `Self._property:HiddenStaff = CreateSparseArray();` in `InitializeData`/`InitializeSystemStaff`, then accessed as plain `HiddenStaff[i]` from any method. Follow this pattern for any new global collection, and initialise it in `InitializeData` (user properties persist between runs and reading a non-existent one is a run-time error).
- Arrays and dictionaries are reference types; do not build cycles (crashes Sibelius).

**Runtime**
- `Sibelius.ProgramVersion` is an integer: `19500` = 2019.5, and from 2020 onward `YYYYMMRR` (`20200100` = 2020.1, `20221200` = 2022.12). Feature availability is gated by `AtLeastSib*` flags, each an independent comparison in `InitializeData` (`AtLeastSib20201` TiedInto, `20203` LvTie, `20209` misc additions, `202012` CloseAllWindowsForScore, `20212` command access, `20219` cross-staff, `202212` new barlines and engraving rules). To add one: one comparison line in `InitializeData` plus a bare Data entry next to the existing `AtLeastSib*` entries. Never sprinkle version checks elsewhere.
- Score objects can become invalid; check with `IsValid(obj)`. Do not add/delete bar items while iterating a bar.
- `StopPlugin(msg)` aborts into the editor; `ExitPlugin()` exits cleanly.
- Interpreter options (`SetInterpreterOption(TreatSingleCharacterAsString)`) change semantics and are **not** enabled in this plug-in; single characters behave as numbers in some contexts.

**Style conventions in this codebase**
- Local variable prefixes: `o` object, `s` string, `n` number, `f` boolean flag, `i`/`bi`/`si` loop indices. Globals are PascalCase with no prefix (`FileName`, `XmlText`, `MeasureCounter`). User-visible string constants are `_PascalCase` Data entries (`_PluginMenuName`, `_Overwrite`).
- Every method begins with the two-line MakeMusic header comment.
- All dialog `Sibelius.MessageBox` text and menu names must be localisable: add the English default as a `_Name` Data entry and set translations in `LocalizeData` (German, French, Italian, Spanish, Japanese; other languages fall back to English).

## Architecture of Dolet8.plg

The exporter is a single-pass, streaming writer: it walks the score staff by staff, bar by bar, and emits partwise MusicXML text as it goes. Because output is sequential, a lot of the complexity is *lookahead/lookbehind state* held in globals.

**Top-level flow** (`Run` → `ExportXML`):
1. `Run` checks version ≥ 2019.5, asks for a save location (`Sibelius.SelectFileToSave`), sets global `FileName`.
2. `ExportXML` turns off `Redraw`, creates the file, shows a progress dialog (cancel sets `UserContinue = False`), then:
   `InitializeData` (reset all globals, version flags, per-score arrays) → `InitializeSystemStaff` (title/composer/credits, measure numbers, system-object counts per bar) → `InitializeXML` (header, `<defaults>`, `<credit>`, `<part-list>`) → `InitializeParts` → for each staff that starts an instrument: `WriteStaff` → `FinalizeXML`.
3. `WriteStaff(score, staff, staffNumber, partNumber)` handles a whole instrument (`NumStavesInSameInstrument` staves = one MusicXML `<part>`). Resets per-part state (clefs, transposition, key, per-staff and per-voice arrays), then for each bar: `InitializeMeasure` (opens `<measure>`, `<print>`, `<attributes>`) → `WriteMeasure` per staff → `FinalizeMeasure` (barlines, `</measure>`).
4. `WriteMeasure` first sorts a bar's objects so non-note objects precede the nearest following note (positive offsets, no lost notations), tracks `MeasureCounter`/`SibMeasureCounter` for `<backup>`/`<forward>`, and dispatches each `BarObject` by `.Type` to a `Write*` method (`WriteNoteRest` → `WriteNote`/`WriteRest`, `WriteText`, `WriteAnyLine`, `WriteSymbolItem`, `WriteLyricItem`, `WriteChordSymbolText`, `WriteFiguredBassText`, `WriteBarRest`, `WriteClef`, `WriteTuplet`, ...).

**Output layer**: `WriteXML(text, tabs)` is the only way to emit. It buffers into `XmlText` and flushes with `Sibelius.AppendTextFile` every ~32 KB (`XmlTextBufferSize`), incrementing `XmlLineNumber`. `tabs` is the indentation depth (part=1, measure=2, note=3, children=4...). `ToXmlText` escapes text for XML. Durations are in divisions where `Bar.Length * 3` = bar length (Sibelius 256 per quarter × 3 → divisions of 768 per quarter; see `GetDuration`).

**Lookahead state pattern**: spanners (slurs, glissandos, trills, wedges, pedals, octaves, endings, ties) are found by `Check*`/`Initialize*` pre-passes that record start/stop positions in sparse arrays (`SlurCounts`, `TrillCounts`, `*Stops`, `PedalStop*`), then consumed by `CheckDirectionStops` and the `Write*` methods when the writer reaches that position. When adding a spanner type, add both the pre-pass and the stop handling.

**Functional groups** (roughly in file order; sizes in lines):
- Header/parts/layout: `InitializeXML`, `InitializeParts`, `InitializeDefaults`, `InitializeAppearance`, `InitializeGroups`, `InitializeStaffLayout`, `InitializeScoreInstruments`, `WriteScoreInstrument`, `WriteMidiInstrument`, `WritePartNameAndAbbr`, `GetCreditPosition`/`InitializeCredits`, `GetWildcard` (Sibelius `\$Title\` style wildcards).
- Notes: `WriteNote` (370), `WriteNotehead`, `WriteAccidental`, `WriteBeams`, `GetType`/`GetDuration`/`WriteTimeModification` (tuplets), `WriteNotations` (827), `WriteSlurs`, `WriteGlissandos`, `WriteTrills`, `WriteLyrics`/`AddUnnumberedLyric`, `GetLiveMode` (Live Playback → `<play>`).
- Text → directions: `WriteText`, `WriteTextDirectionContent` (870), `IsDynamic`/`IsMaestroDynamic`, `WriteMetronomeMark` (573), `WriteSystemTextItem`, `WriteRehearsalMark`, `ConvertFormattedText` (Sibelius `\B\`/`\fFont\` styling → MusicXML attributes), `IsMusicTextFont`/`IsSymbol`.
- Lines: `WriteAnyLine` (716) dispatches on line style id to `Write*Line` (crescendo, diminuendo, octava, pedal, glissando, arpeggio, ritard, repeat-time, box, bend).
- Symbols: `WriteSymbolItem` → `WriteSymbolNotation` (944) / `WriteSymbolDirection` (707) / `WriteSymbolPercussion` (505) keyed by Sibelius symbol index; unknown indices go to `LogSymbolError`.
- Chord symbols: `WriteChordSymbolText`/`WriteChordSymbolFrame` → `NormalizeChordFontText` → `ParseChordText1..11` / `ParseSuffixElement1..7` (a hand-written lookup parser of chord-symbol text into `<harmony>`; the number is the **character length** of the text being parsed, dispatched by `switch (Length(...))`, and the stages communicate via the `StackDegrees`/`EmptyKindText`/`KindText` globals).
- Barlines/repeats/endings: `InitializeBarlines`, `WriteSystemBarline`, `WriteSpecialBarline`, `SetTextAndRepeatGlobals`, `GetRepeatType`/`GetRepeatPlayback`.
- Instrument sounds: `WriteSoundId` → `GetInstrumentSound` → `Get{Brass,Guitar,Wind,Synth,Keyboard,Voice,Strings,PitchedPercussion,Unpitched,Drum,Wood,Exotic,Metal,Rattle}Sound` map Sibelius sound IDs to MusicXML standard sound ids.
- Transposition/keys: `WriteTranspose`, `CheckTranspose`, `TransposeSharps`, `CheckKey`, `ParseClefStyleId`/`WriteClefStyle`.
- Dialogs: `AboutBox` plus `_de/_fr/_it/_es/_ja` variants (identical layout, translated titles), shown by `ShowAbout`.

**Known limits** (from the readme; don't try to "fix" these, ManuScript cannot see the data): custom articulations, user-defined lines/symbols, stem lengths, most house-style/text-style definitions, regular page numbers, magnetic-layout positions (user must freeze them first). Guitar bends export as slurs.

## Making a release

The version lives in one place in the code: the `_DoletVersion` Data entry in `Dolet8.plg` (`"8.4.1"`). `InitializeXML` builds the `<software>` string from it, `LocalizeData` builds `_AboutVersion` from it, and the six `AboutBox*` dialogs show `_AboutDolet`/`_AboutVersion`/`_AboutCopyright` through their `Value` bindings (only the dialog window titles are still literal, translated text). To release: bump `_DoletVersion`, then update `Dolet8Readme.html` (release notes and installer name). Grep for the old version afterwards.
