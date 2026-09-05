#!/bin/sh
# macOS-only automation of the parts of a test run that otherwise need a human:
# restarting Sibelius so it reloads plug-ins, and clicking the Sibelius Connect
# approval prompt. Uses AppleScript / System Events, so the process running the
# tests (Terminal, VS Code, ...) must be allowed under System Settings >
# Privacy & Security > Accessibility.
#
#   sibelius-ui.sh restart            quit Sibelius if running, relaunch, wait for Connect port
#   sibelius-ui.sh approve <client>   wait up to 120 s for the "<client> is trying to connect"
#                                     prompt and click Yes; prints "approved" or "no prompt"
#   sibelius-ui.sh windows            list Sibelius windows (diagnostics)
#   sibelius-ui.sh check              exit 0 when System Events may drive Sibelius
set -u
port=${SIBELIUS_CONNECT_PORT:-1898}

need_mac() { [ "$(uname)" = Darwin ] || { echo "sibelius-ui.sh: macOS only" >&2; exit 2; }; }

accessibility_hint() {
  echo "sibelius-ui.sh: System Events may not drive Sibelius. Allow the app running these tests" >&2
  echo "(Terminal, VS Code, ...) under System Settings > Privacy & Security > Accessibility." >&2
}

check() {
  need_mac
  err=$(osascript -e 'tell application "System Events" to tell process "Finder" to get name of every window' 2>&1 >/dev/null)
  case "$err" in
    ""|*"kan niet worden opgevraagd"*|*"Can’t get"*|*"can't get"*) return 0;;
    *) accessibility_hint; echo "$err" >&2; return 1;;
  esac
}

windows() {
  need_mac
  osascript -e 'tell application "System Events" to tell process "Sibelius" to get name of every window'
}

port_open() { lsof -nP -iTCP:"$port" -sTCP:LISTEN >/dev/null 2>&1; }

restart() {
  need_mac
  if pgrep -x Sibelius >/dev/null; then
    echo "quitting Sibelius ..." >&2
    # Sibelius takes ~20 s to quit and AppleScript often reports -128 meanwhile; the
    # process check below is what counts.
    osascript -e 'with timeout of 5 seconds
      tell application "Sibelius" to quit
    end timeout' >/dev/null 2>&1
    i=0
    while pgrep -x Sibelius >/dev/null; do
      i=$((i+1))
      if [ $i -gt 90 ]; then
        echo "Sibelius did not quit within 90 s. It is probably asking whether to save a score;" >&2
        echo "answer that by hand, then rerun. Windows: $(windows 2>&1)" >&2
        exit 1
      fi
      sleep 1
    done
    echo "Sibelius quit after ${i}s" >&2
  fi
  open -a Sibelius || exit 1
  i=0
  until port_open; do
    i=$((i+1))
    [ $i -gt 120 ] && { echo "Sibelius Connect port $port not listening after 120 s" >&2; exit 1; }
    sleep 1
  done
  echo "Sibelius Connect listening after ${i}s; letting it settle" >&2
  sleep 5
}

approve() {
  need_mac
  client=${1:?client name}
  out=$(osascript - "$client" <<'APPLESCRIPT' 2>&1
on run argv
  set clientName to item 1 of argv
  repeat 240 times
    tell application "System Events"
      if exists process "Sibelius" then
        tell process "Sibelius"
          repeat with w in windows
            try
              if (value of static text 1 of w) contains clientName then
                click button "Yes" of group 1 of w
                return "approved"
              end if
            end try
          end repeat
        end tell
      end if
    end tell
    delay 0.5
  end repeat
  return "no prompt"
end run
APPLESCRIPT
  )
  case "$out" in
    approved|"no prompt") echo "$out";;
    *) accessibility_hint; echo "$out" >&2; exit 2;;
  esac
}

case "${1:-}" in
  restart) restart;;
  approve) shift; approve "$@";;
  windows) windows;;
  check) check;;
  *) sed -n '2,13p' "$0" >&2; exit 2;;
esac
