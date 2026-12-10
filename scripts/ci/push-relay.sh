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
# or writes <id>.failed with simctl's output. A push simctl has not finished after <limit> seconds
# is killed and written .failed too, saying so, and is not sent again: one push that hangs never
# holds every later one. Each push is logged to <log>, emptied at start, with its outcome and
# duration. It runs until killed, until the directory is gone, or until the gate that started it
# has exited, so a gate killed outright leaves no relay behind.
set -uo pipefail

SIMULATOR=${1:?simulator udid}
DIRECTORY=${2:?relay directory}
BUNDLE=${3:?bundle id}
GATE_PID=${4:?gate pid}
LOG=${5:?log file}
LIMIT=${6:?limit in seconds}

# simctl itself rather than xcrun, so the pid a hung push is killed by is simctl's own.
SIMCTL=$(xcrun --find simctl) || exit 1
: > "$LOG"

# deliver <payload> <output file>: runs simctl push with its output in <output file>; returns its
# status, or 124 once it has run <limit> seconds, after killing it (KILL when TERM is not enough).
deliver() {
    local pid deadline=$((SECONDS + LIMIT)) status=0
    "$SIMCTL" push "$SIMULATOR" "$BUNDLE" "$1" > "$2" 2>&1 &
    pid=$!
    while kill -0 "$pid" 2> /dev/null; do
        if [ "$SECONDS" -ge "$deadline" ]; then
            kill "$pid" 2> /dev/null
            sleep 1
            kill -0 "$pid" 2> /dev/null && kill -KILL "$pid" 2> /dev/null
            wait "$pid" 2> /dev/null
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
        status=0
        deliver "$payload" "$id.output" || status=$?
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
        else
            mv "$id.output" "$id.failed"
            rm -f "$payload"
            outcome="refused (exit $status)"
        fi
        rm -f "$id.output"
        echo "$(date -u +%H:%M:%SZ) ${id##*/}: $outcome in ${took}s" >> "$LOG"
    done
    sleep 0.2
done
