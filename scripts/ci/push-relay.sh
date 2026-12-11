#!/bin/bash
# ABOUTME: Delivers the push payloads the UI tests write into a directory to the simulator, with `xcrun simctl push`.
# ABOUTME: Started by pre-push-validate.sh beside the UI tests; XCTest has no API of its own that pushes.
#
# SPDX-License-Identifier: MIT OR Apache-2.0
# Copyright (c) 2026 dravr.ai
#
# Usage: push-relay.sh <simulator udid> <directory> <bundle id> <gate pid> <log> <limit seconds>
#
# The runner writes <id>.apns (UITests/PushRelay.swift); this pushes it and renames it <id>.sent,
# or writes <id>.failed with simctl's output. A push simctl refuses is sent again every second until
# <limit> seconds have passed, and not in the last ninth of them, where a send would be killed as a
# hang it is not: a refused push was not delivered, so sending it again cannot show it twice, and
# simctl refuses (exit 211, UNErrorDomain 2003) every push to an install whose notifications are
# not allowed yet. A push simctl has not finished after <limit> seconds is killed, written .failed
# saying so, and not sent again: on the hosted runner a push simctl hung on hung on each of three
# later sends in its test, while the next test's pushes went in seconds (run 48749455092). The kill
# is also printed as a CI warning. Each attempt is logged to <log>, emptied at start, with its outcome, its duration and,
# refused, simctl's first line. It runs until killed, until the directory is gone, or until the gate
# that started it has exited, so a gate killed outright leaves no relay behind.
set -uo pipefail

SIMULATOR=${1:?simulator udid}
DIRECTORY=${2:?relay directory}
BUNDLE=${3:?bundle id}
GATE_PID=${4:?gate pid}
LOG=${5:?log file}
LIMIT=${6:?limit in seconds}
# The seconds that must be left for a refused push to be sent again: 5 of 45.
RESEND_FLOOR=$((LIMIT / 9))

# simctl itself rather than xcrun, so the pid a hung push is killed by is simctl's own.
SIMCTL=$(xcrun --find simctl) || exit 1
: > "$LOG"

# deliver <payload> <output file> <deadline>: runs simctl push with its output in <output file>;
# returns its status, or 124 once $SECONDS reaches <deadline>, after killing it (KILL when TERM is
# not enough).
deliver() {
    local pid deadline="$3" status=0
    "$SIMCTL" push "$SIMULATOR" "$BUNDLE" "$1" > "$2" 2>&1 &
    pid=$!
    while kill -0 "$pid" 2> /dev/null; do
        if [ "$SECONDS" -ge "$deadline" ]; then
            kill "$pid" 2> /dev/null
            sleep 1
            kill -0 "$pid" 2> /dev/null && kill -KILL "$pid" 2> /dev/null
            # Braced, so the shell's own "Terminated" notice for the killed job goes too.
            { wait "$pid"; } 2> /dev/null
            return 124
        fi
        sleep 0.1
    done
    wait "$pid" || status=$?
    return "$status"
}

while [ -d "$DIRECTORY" ] && kill -0 "$GATE_PID" 2> /dev/null; do
    for payload in "$DIRECTORY"/*.apns; do
        [ -f "$payload" ] || continue
        id=${payload%.apns}
        started=$SECONDS
        deadline=$((SECONDS + LIMIT))
        while true; do
            status=0
            deliver "$payload" "$id.output" "$deadline" || status=$?
            [ "$status" -ne 0 ] && [ "$status" -ne 124 ] || break
            sleep 1
            [ "$SECONDS" -lt $((deadline - RESEND_FLOOR)) ] || break
            echo "$(date -u +%H:%M:%SZ) ${id##*/}: refused (exit $status), sending again: $(head -n 1 "$id.output")" >> "$LOG"
        done
        took=$((SECONDS - started))
        # .failed appears whole, by a rename: the runner polls for it and must never read it half written.
        if [ "$status" -eq 0 ]; then
            mv "$payload" "$id.sent"
            outcome=sent
        elif [ "$status" -eq 124 ]; then
            echo "xcrun simctl push did not return within $LIMIT s: $(cat "$id.output")" > "$id.reason"
            mv "$id.reason" "$id.failed"
            rm -f "$payload"
            outcome="killed after $LIMIT s"
            # On the gate's own output too: an annotation on the CI run.
            echo "::warning::push relay: simctl hung on push ${id##*/}, killed after $LIMIT s"
        else
            outcome="refused (exit $status) until $LIMIT s: $(head -n 1 "$id.output")"
            mv "$id.output" "$id.failed"
            rm -f "$payload"
        fi
        rm -f "$id.output"
        echo "$(date -u +%H:%M:%SZ) ${id##*/}: $outcome in ${took}s" >> "$LOG"
    done
    sleep 0.2
done
