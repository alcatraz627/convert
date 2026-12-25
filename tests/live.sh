#!/bin/bash
# The built app run for real, out of sight: it opens with a file, takes another
# the way Finder sends it, and leaves no process when its window closes.
#
# Usage: tests/live.sh [path/to/mac-convert.app]     default: ~/Applications/mac-convert.app
# It never shows a window: the app is told to keep it under the desktop picture.

set -uo pipefail
APP="${1:-$HOME/Applications/mac-convert.app}"
BIN="$APP/Contents/MacOS/mac-convert"
[ -x "$BIN" ] || { echo "live: no app at $APP (./build.sh --install)"; exit 1; }
if pgrep -f "$BIN" >/dev/null; then echo "live: mac-convert is running; quit it first"; exit 1; fi

work="$(mktemp -d)"
printf 'a\n1\n' > "$work/first.csv"
printf 'b\n2\n' > "$work/second.csv"
fail=0
say() { echo "  $1 $2"; [ "$1" = PASS ] || fail=1; }

MAC_CONVERT_UNSEEN=12 "$BIN" "$work/first.csv" > "$work/log" 2>&1 &
pid=$!
for _ in $(seq 100); do grep -q '^window ' "$work/log" && break; sleep 0.1; done
if grep -q '^window ' "$work/log"; then say PASS "opens its window"; else say FAIL "no window"; fi
if [ -z "$(defaults read dev.mac-convert.window appSwitcher 2>/dev/null)" ]; then
    if grep -q '^dock: true$' "$work/log"; then say PASS "in the Dock unless switched off"; else say FAIL "$(grep '^dock' "$work/log")"; fi
fi
sleep 3
# -g keeps it in the background; the running copy is the one that is asked.
open -g -a "$APP" "$work/second.csv"
wait "$pid"
status=$?
if grep -q '^files: first.csv, second.csv$' "$work/log"; then say PASS "takes a file sent by Finder"; else say FAIL "files: $(grep '^files' "$work/log")"; fi
if [ "$status" = 0 ]; then say PASS "exits when the window closes"; else say FAIL "exit $status"; fi
sleep 1
if pgrep -f "$BIN" >/dev/null; then say FAIL "a process is left"; else say PASS "leaves no process"; fi
if [ "$(find "$work" -type f -name '*.csv' | wc -l | tr -d ' ')" = 2 ] && [ -z "$(find "$work" -type f -name '*.json')" ]; then say PASS "wrote nothing unasked"; else say FAIL "new files in $work"; fi
# The Finder line itself, with the app not running: it starts with the files in it.
# -g and -j keep it in the background and hidden.
open -W -g -j --env MAC_CONVERT_UNSEEN=5 --stdout "$work/finder" -b dev.mac-convert.window "$work/first.csv" "$work/second.csv"
if grep -q '^files: first.csv, second.csv$' "$work/finder"; then say PASS "started by Finder's line, with the files"; else say FAIL "Finder start: $(cat "$work/finder")"; fi
sleep 1
if pgrep -f "$BIN" >/dev/null; then say FAIL "a process is left"; else say PASS "leaves no process"; fi
[ "$fail" = 0 ] && echo "ALL PASS" || { echo "FAILED"; cat "$work/log"; }
exit "$fail"
