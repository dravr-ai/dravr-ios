#!/bin/bash
# SPDX-License-Identifier: MIT OR Apache-2.0
# Copyright (c) 2026 dravr.ai
# ABOUTME: Fails unless every Swift file opens with the two ABOUTME lines and the Dravr licence lines.
# ABOUTME: Usage: check-file-headers.sh [repo root]. Fails closed on an empty or unreadable file list.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/ci/lib.sh
. "$SCRIPT_DIR/lib.sh"
ROOT="${1:-$(git -C "$SCRIPT_DIR" rev-parse --show-toplevel)}"

ABOUTME_RE='^// ABOUTME: [^[:space:]].*$'
SPDX_LINE='// SPDX-License-Identifier: MIT OR Apache-2.0'
COPYRIGHT_RE='^// Copyright \(c\) 20[0-9]{2} dravr\.ai$'
TOOLS_VERSION_RE='^// swift-tools-version: ?[0-9]+\.[0-9]+'

FILES=$(swift_files "$ROOT")

CHECKED=0
FAILED=0
while IFS= read -r file; do
    CHECKED=$((CHECKED + 1))
    path="$ROOT/$file"
    # SwiftPM requires the tools version on line 1 of a manifest, so its header starts on line 2.
    first=1
    if [ "$(basename "$file")" = "Package.swift" ]; then
        if ! sed -n '1p' "$path" | grep -qE "$TOOLS_VERSION_RE"; then
            echo "FAIL $file: line 1 must be the swift-tools-version comment"
            FAILED=$((FAILED + 1))
            continue
        fi
        first=2
    fi
    line() { sed -n "$((first + $1))p" "$path"; }
    problem=""
    if ! line 0 | grep -qE "$ABOUTME_RE"; then
        problem="line $first must be '// ABOUTME: <what the file does>'"
    elif ! line 1 | grep -qE "$ABOUTME_RE"; then
        problem="line $((first + 1)) must be a second '// ABOUTME: ' line"
    elif [ "$(line 2)" != "//" ]; then
        problem="line $((first + 2)) must be '//'"
    elif [ "$(line 3)" != "$SPDX_LINE" ]; then
        problem="line $((first + 3)) must be '$SPDX_LINE'"
    elif ! line 4 | grep -qE "$COPYRIGHT_RE"; then
        problem="line $((first + 4)) must be '// Copyright (c) <year> dravr.ai'"
    fi
    if [ -n "$problem" ]; then
        echo "FAIL $file: $problem"
        FAILED=$((FAILED + 1))
    fi
done <<< "$FILES"

if [ "$CHECKED" -eq 0 ]; then
    echo "ERROR: the header check looked at no file"
    exit 1
fi
if [ "$FAILED" -gt 0 ]; then
    echo "File headers: $FAILED of $CHECKED Swift files are wrong (see AGENTS.md, File conventions)"
    exit 1
fi
echo "File headers OK: $CHECKED Swift files"
