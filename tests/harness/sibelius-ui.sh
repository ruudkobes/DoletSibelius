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

# Finder is always running, so counting its windows succeeds exactly when System
# Events is allowed to drive other processes (the error text is localised; only the
# exit status is used).
check() {
  need_mac
  if osascript -e 'tell application "System Events" to count windows of process "Finder"' >/dev/null 2>&1; then return 0; fi
  accessibility_hint; return 1
}

windows() {
  need_mac
  osascript -e 'tell application "System Events" to tell process "Sibelius" to get name of every window' 2>/dev/null
}

window_count() {
  osascript -e 'tell application "System Events" to count windows of process "Sibelius"' 2>/dev/null || echo unknown
}

port_open() { lsof -nP -iTCP:"$port" -sTCP:LISTEN >/dev/null 2>&1; }

restart() {
  need_mac
  if pgrep -x Sibelius >/dev/null; then
    echo "quitting Sibelius ..." >&2
    # Sibelius can take ~20 s to quit and AppleScript often reports an error meanwhile;
    # the process check below is what counts. Quit is sent from the background so a
    # hung Sibelius (seen once: no windows, quit ignored) cannot stall this script.
    osascript -e 'tell application "Sibelius" to quit' >/dev/null 2>&1 &
    i=0
    while pgrep -x Sibelius >/dev/null; do
      i=$((i+1))
      if [ $i -gt 45 ]; then
        n=$(window_count)
        if [ "$n" = 0 ]; then
          # No windows means no dialog and nothing unsaved: it is safe to kill.
          echo "Sibelius ignored quit for 45 s with no windows open; terminating it" >&2
          pkill -TERM -x Sibelius; sleep 10
          pgrep -x Sibelius >/dev/null && { pkill -KILL -x Sibelius; sleep 3; }
          pgrep -x Sibelius >/dev/null && { echo "Sibelius would not die" >&2; exit 1; }
          break
        fi
        echo "Sibelius did not quit within 45 s and has $n window(s) open; it is probably asking" >&2
        echo "whether to save a score. Answer that by hand, then rerun. Windows: $(windows)" >&2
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
                -- Button labels follow the Sibelius UI language; Yes comes first.
                if exists button "Yes" of group 1 of w then
                  click button "Yes" of group 1 of w
                else
                  click button 1 of group 1 of w
                end if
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
