#!/bin/bash
# SPDX-License-Identifier: MIT OR Apache-2.0
# Copyright (c) 2026 dravr.ai
# ABOUTME: Fails when a Swift file, tests included, is longer than the 500-line cap.
# ABOUTME: Usage: check-file-size.sh [repo root]. Fails closed on an empty or unreadable file list.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/ci/lib.sh
. "$SCRIPT_DIR/lib.sh"
ROOT="${1:-$(git -C "$SCRIPT_DIR" rev-parse --show-toplevel)}"

# The cap from AGENTS.md. Past EXTRACT_AT lines a file is reported so the extraction happens
# before the cap is hit, not after.
MAX_LINES=500
EXTRACT_AT=400

FILES=$(swift_files "$ROOT")

CHECKED=0
FAILED=0
while IFS= read -r file; do
    CHECKED=$((CHECKED + 1))
    # awk counts a last line that has no trailing newline; wc -l does not.
    lines=$(awk 'END { print NR }' "$ROOT/$file")
    if [ "$lines" -gt "$MAX_LINES" ]; then
        echo "FAIL $file: $lines lines (cap $MAX_LINES) — extract a focused type"
        FAILED=$((FAILED + 1))
    elif [ "$lines" -gt "$EXTRACT_AT" ]; then
        echo "NOTE $file: $lines lines — past $EXTRACT_AT, extract before it reaches $MAX_LINES"
    fi
done <<< "$FILES"

if [ "$CHECKED" -eq 0 ]; then
    echo "ERROR: the size check looked at no file"
    exit 1
fi
if [ "$FAILED" -gt 0 ]; then
    echo "File size: $FAILED of $CHECKED Swift files exceed $MAX_LINES lines"
    exit 1
fi
echo "File size OK: $CHECKED Swift files, none over $MAX_LINES lines"
