#!/bin/bash
# SPDX-License-Identifier: MIT OR Apache-2.0
# Copyright (c) 2026 dravr.ai
# ABOUTME: Fails when DravrStrings' String Catalog or L10n accessors differ from what design/strings generates.
# ABOUTME: Usage: check-generated-strings.sh [repo root]. Regenerates into a temporary directory and compares; fails closed.
#
# Steps, each judged on its own exit status before its output is read:
#   1  the generator runs over <root>/design/strings (it verifies every vendored file against
#      strings.lock.json first, so a vendored file edited by hand stops here)
#   2  the output is not empty: a catalog with entries, every entry in all five locales, the
#      accessor root and the test samples
#   3  the output is byte-identical to what <root>/Packages/DravrStrings has committed
#
# The generator is always built from this checkout; the optional argument only moves the
# design directory and the package it is compared with, which is how the check is made to fire.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(git -C "$SCRIPT_DIR" rev-parse --show-toplevel)"
ROOT="${1:-$PROJECT_ROOT}"

TOOL="$PROJECT_ROOT/Tools/StringsGenerator"
SCRATCH="$PROJECT_ROOT/.derived/spm/StringsGenerator"
DESIGN="$ROOT/design/strings"
PACKAGE="$ROOT/Packages/DravrStrings"
CATALOG=Sources/DravrStrings/Resources/Localizable.xcstrings
ACCESSORS=Sources/DravrStrings/Generated
SAMPLES=Tests/DravrStringsTests/Generated
EXPECTED_LOCALES=5

fail() {
    echo "Generated strings: $1"
    exit 1
}

for tool in swift jq diff; do
    command -v "$tool" > /dev/null || fail "$tool is not installed."
done
[ -d "$DESIGN" ] || fail "$DESIGN does not exist."
[ -d "$PACKAGE" ] || fail "$PACKAGE does not exist."

LOGS="$PROJECT_ROOT/.derived/logs"
mkdir -p "$LOGS"
WORK="$(mktemp -d "$PROJECT_ROOT/.derived/strings-check.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
# How much of a failed step's log is replayed. The full log stays in .derived/logs/.
LOG_TAIL_LINES=20
# How much of a drift diff is printed.
DIFF_LINES=80

# replay <log>: the diagnostics of a failed step, without the compiler command lines around them.
replay() {
    local found
    found=$(grep -E '(error|warning|issue)[: ]' "$1" | grep -v 'swift-frontend' | cut -c1-300 | sort -u | head -n "$LOG_TAIL_LINES" || true)
    if [ -n "$found" ]; then
        printf '%s\n' "$found"
    else
        tail -n "$LOG_TAIL_LINES" "$1" | cut -c1-300
    fi
    echo "Full log: $1"
}

# 1. Regenerate into an empty package directory.
if ! swift run --package-path "$TOOL" --scratch-path "$SCRATCH" strings-generator generate \
    --design "$DESIGN" --package "$WORK/package" > "$LOGS/strings-generator-run.log" 2>&1; then
    replay "$LOGS/strings-generator-run.log"
    fail "the generator failed."
fi
grep -q '^Generated strings OK: ' "$LOGS/strings-generator-run.log" || {
    replay "$LOGS/strings-generator-run.log"
    fail "the generator did not report a completed run."
}

# 2. A run that wrote nothing has generated nothing.
[ -s "$WORK/package/$CATALOG" ] || fail "the generator wrote no String Catalog."
ENTRIES=$(jq '.strings | length' "$WORK/package/$CATALOG") || fail "the generated String Catalog is not JSON."
[ "$ENTRIES" -gt 0 ] || fail "the generated String Catalog has no entry."
SHORT=$(jq --argjson expected "$EXPECTED_LOCALES" \
    '[.strings | to_entries[] | select((.value.localizations | length) != $expected) | .key] | length' \
    "$WORK/package/$CATALOG") || fail "the generated String Catalog could not be read."
[ "$SHORT" -eq 0 ] || fail "$SHORT generated entries do not carry all $EXPECTED_LOCALES locales."
[ -s "$WORK/package/$ACCESSORS/L10n.swift" ] || fail "the generator wrote no L10n.swift."
[ -s "$WORK/package/$SAMPLES/L10nSamples.swift" ] || fail "the generator wrote no test samples."

# 3. Compare with what is committed.
DRIFT=0
diff -u "$PACKAGE/$CATALOG" "$WORK/package/$CATALOG" > "$WORK/catalog.diff" 2>&1 || DRIFT=1
diff -ru "$PACKAGE/$ACCESSORS" "$WORK/package/$ACCESSORS" > "$WORK/accessors.diff" 2>&1 || DRIFT=1
diff -ru "$PACKAGE/$SAMPLES" "$WORK/package/$SAMPLES" > "$WORK/samples.diff" 2>&1 || DRIFT=1
if [ "$DRIFT" -ne 0 ]; then
    # One file read by head alone: a pipe into head dies on SIGPIPE under pipefail once the diff
    # is longer than the bound, and the script would stop before saying what to do.
    cat "$WORK/catalog.diff" "$WORK/accessors.diff" "$WORK/samples.diff" > "$WORK/all.diff"
    head -n "$DIFF_LINES" "$WORK/all.diff"
    TOTAL=$(wc -l < "$WORK/all.diff" | tr -d ' ')
    [ "$TOTAL" -le "$DIFF_LINES" ] || echo "... $((TOTAL - DIFF_LINES)) more diff lines not shown"
    echo ""
    echo "Regenerate and commit the result:"
    echo "  swift run --package-path Tools/StringsGenerator --scratch-path .derived/spm/StringsGenerator \\"
    echo "      strings-generator generate --design design/strings --package Packages/DravrStrings"
    fail "the committed files differ from what design/strings generates."
fi

echo "Generated strings OK: $ENTRIES entries in $EXPECTED_LOCALES locales match design/strings"
