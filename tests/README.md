# Dolet 8 regression tests

Golden-file tests: each Sibelius score in the corpus is exported with the current
plug-in and the MusicXML is compared, after normalization, with a checked-in
expected file. No unit-test framework exists for ManuScript, so this is the
safety net for every change to `Dolet8.plg`.

## Layout

```
tests/
  corpus/<case>/<case>.sib          input score (local only, gitignored)
  corpus/<case>/expected.musicxml   golden output, normalized (UTF-8, LF, no dates)
  corpus/<case>/notes.md            optional: what the case covers, known PIs
  harness/Dolet8Test.plg            dialog-free export entry point (install with the plug-in)
  harness/sibelius-export.mjs       drives Sibelius over Sibelius Connect (Node >= 22)
  harness/sibelius-ui.sh            macOS: restart Sibelius, click the Connect approval prompt
  normalize.py                      export -> comparable text
  run-tests.sh                      the runner
  out/                              scratch output, gitignored
```

The corpus is **not committed**: `tests/corpus/` is gitignored because the scores
are personal arrangements that must not be published. Keep your own corpus
locally (and back it up outside git); the runner and harness are what the repo
ships.

## One-time setup

1. `tests/run-tests.sh --install` copies the four Dolet8 plug-ins and
   `Dolet8Test.plg` into the user plug-ins folder (`~/Library/Application
   Support/Avid/Sibelius/Plugins/`), reusing whichever subfolder already holds
   `Dolet8.plg` so Sibelius never loads two copies.
   Restart Sibelius, or unload/reload in File > Plug-ins > Edit Plug-ins.
2. For the automated path, enable Sibelius Connect in Sibelius:
   Preferences > Input Devices > Sibelius Connect (default port 1898).
3. For the hands-free path (`--restart`, macOS only), allow the app that runs the
   tests (Terminal, VS Code, ...) under System Settings > Privacy & Security >
   Accessibility. `tests/harness/sibelius-ui.sh` uses System Events to restart
   Sibelius and to click the Sibelius Connect approval prompt.

## Running

**Hands-free** (macOS; installs the working-tree plug-ins, restarts Sibelius so it
loads them, exports, compares; about 30 s plus export time, no human step):

```sh
tests/run-tests.sh --restart          # all cases
tests/run-tests.sh --restart <case>   # one case
```

Sibelius only reads `.plg` files at startup, so this is the mode to use after every
edit to a plug-in. It refuses to force-quit: if Sibelius is asking whether to save
a score, the runner stops and tells you.

**Automated, plug-ins already loaded** (Sibelius must be running, no scores need to
be open):

```sh
tests/run-tests.sh            # all cases
tests/run-tests.sh <case>     # one case
```

The runner asks Sibelius to open each score, export it via `Dolet8Test.ExportFile`,
and close it. The first connection in a Sibelius session pops an approval prompt in
Sibelius; on macOS it is clicked for you (set `SIBELIUS_AUTO_APPROVE=0` to click it
yourself), and the session token is cached in `tests/out/` so later runs are silent.

**Manual** (no Sibelius Connect):

```sh
tests/run-tests.sh --prepare  # copies the .sib files to tests/out/
# In Sibelius: Plug-ins > MusicXML > Translate Folder of Scores to MusicXML, pick tests/out
tests/run-tests.sh --compare
```

## Reading results

- `PASS`: normalized output is byte-identical to the golden file.
- `FAIL`: see `tests/out/<case>.diff`. The summary also shows the count of
  `<?DoletSibelius ...?>` processing instructions before and after; these are the
  exporter's own log of things it could not translate, so a rising count means a
  new gap and a falling count means a real improvement.
- `MALFORMED`: the output is not well-formed XML (`xmllint`), which importers reject.

## Accepting a change

When a diff is the intended result of your change, review it, then:

```sh
tests/run-tests.sh --update <case>
```

Commit the updated `expected.musicxml` together with the plug-in change so the
diff documents the behaviour change.

## Adding a case

Create `tests/corpus/<name>/`, put `<name>.sib` in it, run the export, review the
output by hand (it is the *specification*), then `--update <name>`. Prefer small
scores that isolate one feature (a chord-symbol page, a percussion staff, tuplets
with ties) over full arrangements; large scores are slow and their diffs are noisy.

## What normalization removes

By default only the two volatile identification lines (`<software>Sibelius
x.y</software>` and `<encoding-date>`), plus encoding and line-ending
differences. Everything else, including whitespace, is compared exactly.

A case can opt in to layout masking by holding an empty marker file
`tests/corpus/<case>/mask-layout`. The runner then passes `--mask-layout` to
`normalize.py`, which also drops whole `<defaults>`, `<print>`, `<system-layout>`
and `<staff-layout>` elements. Their values come from the Sibelius version and
the score's house style rather than from Dolet, so masking keeps a Sibelius
upgrade from failing every case at once. Use it for cases that test notation,
not layout; run `--update <case>` once after adding the marker so the golden is
masked the same way.
