#!/bin/bash
# ABOUTME: Delivers the push payloads the UI tests write into a directory to the simulator, with `xcrun simctl push`.
# ABOUTME: Started by pre-push-validate.sh beside the UI tests; XCTest has no API of its own that pushes.
#
# SPDX-License-Identifier: MIT OR Apache-2.0
# Copyright (c) 2026 dravr.ai
#
# Usage: push-relay.sh <simulator udid> <directory> <bundle id> <gate pid> <log> <limit seconds> <tries>
#
# The runner writes <id>.apns (UITests/PushRelay.swift); this pushes it and renames it <id>.sent,
# or writes <id>.failed with simctl's output. Each of up to <tries> tries lasts at most <limit>
# seconds. Within a try, a push simctl refuses is sent again every second, until the try has less
# than a ninth of <limit> left (a send then would be killed as a hang): a refused push was not
# delivered, so sending it again cannot show it twice, and a CI simulator has refused the first push
# of a run (exit 211). A push simctl has not finished at the end of a try is killed and sent again in
# the next try: a hosted runner's simctl has hung on one push of a run while the pushes before and
# after it went in seconds (run 48721080921). A push that hung may still arrive, so it can show
# twice. A push refused until the end of its try is written .failed and not tried again, and so is
# one killed on every try, each saying so. Each attempt is logged to <log>, emptied at start, with
# its outcome, its duration and, refused, simctl's first line; a killed try is also printed as a CI
# warning. It runs until killed, until the directory is gone, or until the gate that started it has
# exited, so a gate killed outright leaves no relay behind.
set -uo pipefail

SIMULATOR=${1:?simulator udid}
DIRECTORY=${2:?relay directory}
BUNDLE=${3:?bundle id}
GATE_PID=${4:?gate pid}
LOG=${5:?log file}
LIMIT=${6:?limit in seconds}
TRIES=${7:?tries}
# The seconds a try must have left for a refused push to be sent again within it: 5 of 45.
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
        try=1
        while true; do
            deadline=$((SECONDS + LIMIT))
            while true; do
                status=0
                deliver "$payload" "$id.output" "$deadline" || status=$?
                [ "$status" -ne 0 ] && [ "$status" -ne 124 ] || break
                sleep 1
                # A send that starts at the end of a try would be killed as a hang it is not.
                [ "$SECONDS" -lt $((deadline - RESEND_FLOOR)) ] || break
                echo "$(date -u +%H:%M:%SZ) ${id##*/}: refused (exit $status), sending again: $(head -n 1 "$id.output")" >> "$LOG"
            done
            [ "$status" -eq 124 ] && [ "$try" -lt "$TRIES" ] || break
            echo "$(date -u +%H:%M:%SZ) ${id##*/}: killed after $LIMIT s on try $try of $TRIES, sending again" >> "$LOG"
            # On the gate's own output too, an annotation in CI, so a hang a later try recovered
            # shows in a run that passed, which uploads no log.
            echo "::warning::push relay: simctl hung on push ${id##*/}, killed after $LIMIT s on try $try of $TRIES, sending again"
            try=$((try + 1))
        done
        took=$((SECONDS - started))
        # .failed appears whole, by a rename: the runner polls for it and must never read it half written.
        if [ "$status" -eq 0 ]; then
            mv "$payload" "$id.sent"
            outcome="sent on try $try"
        elif [ "$status" -eq 124 ]; then
            echo "xcrun simctl push did not return within $LIMIT s on any of $TRIES tries: $(cat "$id.output")" \
                > "$id.reason"
            mv "$id.reason" "$id.failed"
            rm -f "$payload"
            outcome="killed after $LIMIT s on every one of $TRIES tries"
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
