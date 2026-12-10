#!/bin/bash
# ABOUTME: Delivers the push payloads the UI tests write into a directory to the simulator, with `xcrun simctl push`.
# ABOUTME: Started by pre-push-validate.sh beside the UI tests; XCTest has no API of its own that pushes.
#
# SPDX-License-Identifier: MIT OR Apache-2.0
# Copyright (c) 2026 dravr.ai
#
# Usage: push-relay.sh <simulator udid> <directory> <bundle id> <gate pid>
#
# The runner writes <id>.apns (UITests/PushRelay.swift); this pushes it and renames it <id>.sent,
# or writes <id>.failed with simctl's output. It runs until killed, until the directory is gone, or
# until the gate that started it has exited, so a gate killed outright leaves no relay behind.
set -uo pipefail

SIMULATOR=${1:?simulator udid}
DIRECTORY=${2:?relay directory}
BUNDLE=${3:?bundle id}
GATE_PID=${4:?gate pid}

while [ -d "$DIRECTORY" ] && kill -0 "$GATE_PID" 2> /dev/null; do
    for payload in "$DIRECTORY"/*.apns; do
        [ -f "$payload" ] || continue
        id=${payload%.apns}
        if output=$(xcrun simctl push "$SIMULATOR" "$BUNDLE" "$payload" 2>&1); then
            mv "$payload" "$id.sent"
        else
            printf '%s\n' "$output" > "$id.failed"
            rm -f "$payload"
        fi
    done
    sleep 0.2
done
