#!/bin/sh
# Regression tests for the Dolet 8 MusicXML exporter.
#
# Each case is a folder tests/corpus/<case>/ holding <case>.sib and
# expected.musicxml (normalized golden output, see normalize.py).
#
#   run-tests.sh                 export every case via Sibelius Connect, then compare
#   run-tests.sh --compare       only compare what is already in tests/out/
#   run-tests.sh --prepare       copy .sib files into tests/out/ for a manual export
#                                (Sibelius: Plug-ins > MusicXML > Translate Folder of
#                                Scores to MusicXML, choose tests/out), then --compare
#   run-tests.sh --update [case] accept current tests/out/ output as the new golden
#   run-tests.sh --install       copy the four Dolet8 plug-ins plus the harness plug-in
#                                into the user plug-ins folder (restart Sibelius after)
# Any mode accepts case names as extra arguments to restrict the run.
set -u
here=$(cd "$(dirname "$0")" && pwd)
corpus="$here/corpus"; out="$here/out"; mkdir -p "$out"
mode=export
case "${1:-}" in --compare|--prepare|--update|--install) mode=${1#--}; shift;; esac

cases() {
  if [ $# -gt 0 ]; then for c in "$@"; do echo "$c"; done
  else ls "$corpus"; fi
}

# Extra normalize.py flags for a case: an empty marker file tests/corpus/<case>/mask-layout
# turns on --mask-layout (drop <defaults>, <print>, <system-layout>, <staff-layout>).
normflags() {
  if [ -f "$corpus/$1/mask-layout" ]; then echo "--mask-layout"; fi
}

if [ "$mode" = install ]; then
  plugins="$HOME/Library/Application Support/Avid/Sibelius/Plugins"
  # Reuse the folder that already holds Dolet8.plg so Sibelius never sees two copies.
  existing=$(find "$plugins" -maxdepth 2 -name Dolet8.plg 2>/dev/null | head -1)
  if [ -n "$existing" ]; then dest=$(dirname "$existing"); else dest="$plugins/MusicXML"; fi
  mkdir -p "$dest"
  cp "$here"/../*.plg "$here"/harness/Dolet8Test.plg "$dest"/
  echo "installed to $dest:"; ls "$dest"
  echo "Restart Sibelius (or File > Plug-ins > Edit Plug-ins > Unload / Reload) to pick them up."
  exit 0
fi

if [ "$mode" = prepare ]; then
  for c in $(cases "$@"); do cp "$corpus/$c/$c.sib" "$out/"; done
  echo "Copied .sib files to $out. In Sibelius run Plug-ins > MusicXML >"
  echo "'Translate Folder of Scores to MusicXML' on that folder, then: $0 --compare"
  exit 0
fi

selected=$(cases "$@")

if [ "$mode" = export ]; then
  sibs=""
  for c in $selected; do sibs="$sibs $corpus/$c/$c.sib"; done
  # shellcheck disable=SC2086
  node "$here/harness/sibelius-export.mjs" "$out" $sibs || echo "export step reported failures; comparing what was produced"
fi

if [ "$mode" = update ]; then
  for c in $selected; do
    if [ -f "$out/$c.musicxml" ]; then
      # shellcheck disable=SC2046
      python3 "$here/normalize.py" $(normflags "$c") "$out/$c.musicxml" "$corpus/$c/expected.musicxml" && echo "updated $c"
    else echo "no output for $c in $out"; fi
  done
  exit 0
fi

pass=0; fail=0
for c in $selected; do
  actual_raw="$out/$c.musicxml"; expected="$corpus/$c/expected.musicxml"
  if [ ! -f "$actual_raw" ]; then echo "MISSING  $c (no $actual_raw)"; fail=$((fail+1)); continue; fi
  actual="$out/$c.normalized.musicxml"
  # shellcheck disable=SC2046
  python3 "$here/normalize.py" $(normflags "$c") "$actual_raw" "$actual"
  if command -v xmllint >/dev/null && ! xmllint --noout "$actual" 2>"$out/$c.xmllint.txt"; then
    echo "MALFORMED $c (see $out/$c.xmllint.txt)"; fail=$((fail+1)); continue
  fi
  if cmp -s "$expected" "$actual"; then
    echo "PASS     $c"; pass=$((pass+1))
  else
    diff -u "$expected" "$actual" > "$out/$c.diff"
    n=$(grep -c '^[-+][^-+]' "$out/$c.diff")
    pis_e=$(grep -c '<?DoletSibelius' "$expected"); pis_a=$(grep -c '<?DoletSibelius' "$actual")
    echo "FAIL     $c: $n changed lines, DoletSibelius PIs $pis_e -> $pis_a (see $out/$c.diff)"
    fail=$((fail+1))
  fi
done
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
