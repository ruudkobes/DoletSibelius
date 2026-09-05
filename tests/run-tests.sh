#!/bin/sh
# Regression tests for the Dolet 8 MusicXML exporter.
#
# Each case is a folder tests/corpus/<case>/ holding <case>.sib and
# expected.musicxml (normalized golden output, see normalize.py).
#
#   run-tests.sh                 export every case via Sibelius Connect, then compare
#   run-tests.sh --restart       install the working-tree plug-ins, restart Sibelius so it
#                                loads them, export, compare (macOS; needs Accessibility)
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
root=$(cd "$here/.." && pwd)
corpus="$here/corpus"; out="$here/out"; mkdir -p "$out"
ui="$here/harness/sibelius-ui.sh"
mode=export
case "${1:-}" in --compare|--prepare|--update|--install|--restart) mode=${1#--}; shift;; esac

cases() {
  if [ $# -gt 0 ]; then for c in "$@"; do echo "$c"; done
  else ls "$corpus"; fi
}

# Extra normalize.py flags for a case: an empty marker file tests/corpus/<case>/mask-layout
# turns on --mask-layout (drop <defaults>, <print>, <system-layout>, <staff-layout>).
normflags() {
  if [ -f "$corpus/$1/mask-layout" ]; then echo "--mask-layout"; fi
}

# The folder Sibelius loads Dolet8 from: reuse the one that already holds Dolet8.plg so
# Sibelius never sees two copies.
plugin_dest() {
  plugins="$HOME/Library/Application Support/Avid/Sibelius/Plugins"
  existing=$(find "$plugins" -maxdepth 2 -name Dolet8.plg 2>/dev/null | head -1)
  if [ -n "$existing" ]; then dirname "$existing"; else echo "$plugins/MusicXML"; fi
}

# install_plugins <dir>: copy every .plg in <dir> into the Sibelius plug-ins folder.
install_plugins() {
  dest=$(plugin_dest); mkdir -p "$dest"
  cp "$1"/*.plg "$dest"/
  echo "installed to $dest: $(cd "$1" && ls *.plg | tr '\n' ' ')"
}

# install_worktree: the four Dolet8 plug-ins plus the harness plug-in from the working tree.
install_worktree() {
  stage=$(mktemp -d); cp "$root"/*.plg "$here"/harness/Dolet8Test.plg "$stage"/
  install_plugins "$stage"; rm -rf "$stage"
}

# Make Sibelius load the installed plug-ins: scripted restart on macOS, otherwise ask.
reload_sibelius() {
  rm -f "$out/.sibelius-session-token"
  if [ "$(uname)" = Darwin ] && "$ui" check; then "$ui" restart
  else
    printf 'Reload the plug-ins in Sibelius (File > Plug-ins > Edit Plug-ins) or restart it, then press Enter: '
    read -r _ </dev/tty
  fi
}

do_export() {
  sibs=""
  for c in $selected; do sibs="$sibs $corpus/$c/$c.sib"; done
  # shellcheck disable=SC2086
  node "$here/harness/sibelius-export.mjs" "$out" $sibs || echo "export step reported failures; comparing what was produced"
}

# do_compare: PASS/FAIL/MALFORMED/MISSING per case; sets pass/fail counts.
do_compare() {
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
      echo "PASS     $c"; pass=$((pass+1)); rm -f "$out/$c.diff"
    else
      diff -u "$expected" "$actual" > "$out/$c.diff"
      n=$(grep -c '^[-+][^-+]' "$out/$c.diff")
      pis_e=$(grep -c '<?DoletSibelius' "$expected"); pis_a=$(grep -c '<?DoletSibelius' "$actual")
      echo "FAIL     $c: $n changed lines, DoletSibelius PIs $pis_e -> $pis_a (see $out/$c.diff)"
      fail=$((fail+1))
    fi
  done
  echo "$pass passed, $fail failed"
}

if [ "$mode" = install ]; then
  install_worktree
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

if [ "$mode" = update ]; then
  for c in $selected; do
    if [ -f "$out/$c.musicxml" ]; then
      # shellcheck disable=SC2046
      python3 "$here/normalize.py" $(normflags "$c") "$out/$c.musicxml" "$corpus/$c/expected.musicxml" && echo "updated $c"
    else echo "no output for $c in $out"; fi
  done
  exit 0
fi

if [ "$mode" = restart ]; then
  install_worktree
  reload_sibelius || exit 1
  mode=export
fi

if [ "$mode" = export ]; then do_export; fi
do_compare
[ "$fail" -eq 0 ]
