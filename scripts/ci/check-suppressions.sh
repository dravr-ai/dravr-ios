#!/bin/bash
# SPDX-License-Identifier: MIT OR Apache-2.0
# Copyright (c) 2026 dravr.ai
# ABOUTME: Fails when a Swift file switches a lint or format rule off inline (SwiftLint or swift-format directives).
# ABOUTME: A script and not a SwiftLint rule, because a lint rule can be disabled by the directive it bans.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/ci/lib.sh
. "$SCRIPT_DIR/lib.sh"
ROOT="${1:-$(git -C "$SCRIPT_DIR" rev-parse --show-toplevel)}"

# Every SwiftLint directive (disable, enable, and their :this/:next/:previous forms) and both
# swift-format forms (swift-format-ignore, swift-format-ignore-file).
DIRECTIVES='swiftlint:[a-z]|swift-format-ignore'

FILES=$(swift_files "$ROOT")

CHECKED=0
FAILED=0
while IFS= read -r file; do
    CHECKED=$((CHECKED + 1))
    status=0
    matches=$(grep -nE "$DIRECTIVES" "$ROOT/$file") || status=$?
    case "$status" in
        0)
            printf '%s\n' "$matches" | sed "s|^|FAIL $file:|"
            FAILED=$((FAILED + 1))
            ;;
        1) ;;
        *)
            echo "ERROR: could not read $file"
            exit 1
            ;;
    esac
done <<< "$FILES"

if [ "$CHECKED" -eq 0 ]; then
    echo "ERROR: the suppression check looked at no file"
    exit 1
fi
if [ "$FAILED" -gt 0 ]; then
    echo "Suppressions: $FAILED of $CHECKED Swift files switch a lint or format rule off inline. Fix the code instead (AGENTS.md, Lint and format suppressions)."
    exit 1
fi
echo "Suppressions OK: $CHECKED Swift files, no inline lint or format directive"
