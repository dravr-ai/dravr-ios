#!/bin/bash
# SPDX-License-Identifier: MIT OR Apache-2.0
# Copyright (c) 2026 dravr.ai
# ABOUTME: Fails when DravrDesign's committed catalog or BorealTokens.swift is not what the token generator writes.
# ABOUTME: Usage: check-generated-tokens.sh [repo root] | --self-test. Fails closed on a generator error and on empty output.
#
# Packages/DravrDesign holds two generated things: Resources/Boreal.xcassets and
# Generated/BorealTokens.swift. Both come from design/tokens/boreal-tokens.json, a file vendored
# from dravr-platform and pinned by design/tokens/tokens.lock.json. A committed generated file goes
# stale the moment its input moves and nobody regenerates, and a hand edit of either side reads
# exactly like a token. So this regenerates into a temporary directory and compares:
#   1. the generator runs, and its exit status is judged before anything it wrote is read (it
#      refuses a lockfile that names another repository, path or something that is not a commit,
#      and a vendored file whose SHA-256 is not the one the lockfile records);
#   2. the fresh output is not empty: at least one colour set, every colour set with a dark
#      appearance, a Swift source with one accessor per colour set;
#   3. the committed catalog and Swift source are byte for byte the fresh ones, with no file on
#      either side that the other lacks.
#
# --self-test plants each defect this check exists for in a scratch copy and fails unless the
# check fires on every one, for the stated reason. The gate runs it before trusting the check:
#   bash scripts/ci/check-generated-tokens.sh --self-test && bash scripts/ci/check-generated-tokens.sh
#
# The generator is always the one beside this script, built into this repository's .derived/, so a
# scratch copy needs only design/tokens and the committed output.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOL_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
CATALOG="Resources/Boreal.xcassets"
SWIFT_SOURCE="Generated/BorealTokens.swift"
TOKENS_DIR="design/tokens"
OUTPUT_DIR="Packages/DravrDesign/Sources/DravrDesign"
REGENERATE="swift run --package-path Tools/TokenGenerator --scratch-path .derived/spm/TokenGenerator token-generator generate --tokens $TOKENS_DIR --output $OUTPUT_DIR"

# generator <arguments...>: runs the token generator of this repository.
generator() {
    swift run --package-path "$TOOL_ROOT/Tools/TokenGenerator" --scratch-path "$TOOL_ROOT/.derived/spm/TokenGenerator" \
        token-generator "$@"
}

# self_test: one clean copy must pass, and every planted defect must fail with its own message.
self_test() {
    local cases=0 failures=0
    # Not a local: the EXIT trap reads it after this function has returned.
    SELF_TEST_WORK="$(mktemp -d)"
    trap 'rm -rf "$SELF_TEST_WORK"' EXIT
    local work="$SELF_TEST_WORK"

    # plant <name>: a fresh copy of the inputs and the committed output; prints its root.
    plant() {
        local root="$work/$1"
        mkdir -p "$root/$TOKENS_DIR" "$root/$OUTPUT_DIR/Resources" "$root/$OUTPUT_DIR/Generated"
        cp "$TOOL_ROOT/$TOKENS_DIR/boreal-tokens.json" "$TOOL_ROOT/$TOKENS_DIR/tokens.lock.json" "$root/$TOKENS_DIR/"
        cp -R "$TOOL_ROOT/$OUTPUT_DIR/$CATALOG" "$root/$OUTPUT_DIR/Resources/"
        cp "$TOOL_ROOT/$OUTPUT_DIR/$SWIFT_SOURCE" "$root/$OUTPUT_DIR/Generated/"
        printf '%s\n' "$root"
    }

    # expect <pass|fail> <root> <text the output must hold> <description>
    expect() {
        local want="$1" root="$2" text="$3" description="$4" got=pass
        cases=$((cases + 1))
        bash "$SCRIPT_DIR/check-generated-tokens.sh" "$root" > "$work/out.txt" 2>&1 || got=fail
        if [ "$got" = "$want" ] && grep -qF -- "$text" "$work/out.txt"; then
            echo "ok   $description"
        else
            echo "FAIL $description (wanted $want with '$text', got $got):"
            sed 's/^/     /' "$work/out.txt"
            failures=$((failures + 1))
        fi
    }

    # set_lock_field <root> <field> <value>: rewrites one string of the copy's lockfile.
    set_lock_field() {
        local lock="$1/$TOKENS_DIR/tokens.lock.json"
        jq --arg value "$3" ".$2 = \$value" "$lock" > "$lock.edited"
        mv "$lock.edited" "$lock"
    }

    local root first_set
    root="$(plant clean)"
    expect pass "$root" "Generated tokens OK" "an untouched copy passes"
    first_set="$(find "$root/$OUTPUT_DIR/$CATALOG" -type d -name '*.colorset' | sort | head -n 1)"
    [ -n "$first_set" ] || { echo "FAIL the committed catalog holds no colour set to plant a defect in."; exit 1; }
    first_set="${first_set#"$root/"}"

    root="$(plant edited-colour-set)"
    sed -i.bak 's/"alpha" : "[0-9.]*"/"alpha" : "0.123"/' "$root/$first_set/Contents.json"
    rm "$root/$first_set/Contents.json.bak"
    expect fail "$root" "Boreal.xcassets is not what the generator writes" "a hand-edited colour set fails"

    root="$(plant edited-swift)"
    echo "// edited by hand" >> "$root/$OUTPUT_DIR/$SWIFT_SOURCE"
    expect fail "$root" "BorealTokens.swift is not what the generator writes" "a hand-edited Swift source fails"

    root="$(plant orphan-colour-set)"
    cp -R "$root/$first_set" "$root/$OUTPUT_DIR/$CATALOG/removedUpstream.colorset"
    expect fail "$root" "removedUpstream.colorset" "a colour set no token stands behind fails"

    root="$(plant missing-colour-set)"
    rm -r "${root:?}/$first_set"
    expect fail "$root" "$(basename "$first_set")" "a token with no committed colour set fails"

    root="$(plant edited-input)"
    echo >> "$root/$TOKENS_DIR/boreal-tokens.json"
    expect fail "$root" "but the lockfile records" "a vendored token file edited after it was pinned fails"

    root="$(plant empty-swift)"
    : > "$root/$OUTPUT_DIR/$SWIFT_SOURCE"
    expect fail "$root" "is missing or empty" "an empty Swift source fails"

    root="$(plant missing-catalog)"
    rm -r "${root:?}/$OUTPUT_DIR/$CATALOG"
    expect fail "$root" "$CATALOG is missing" "a missing catalog fails"

    root="$(plant missing-lock)"
    rm "$root/$TOKENS_DIR/tokens.lock.json"
    expect fail "$root" "tokens.lock.json is missing or empty" "a missing lockfile fails"

    root="$(plant invalid-revision)"
    set_lock_field "$root" revision "not-a-commit"
    expect fail "$root" "is not a full 40-character commit hash" "a lockfile whose revision is not a commit fails"

    root="$(plant foreign-repository)"
    set_lock_field "$root" repository "https://github.com/evil/repo"
    expect fail "$root" "is not where the tokens are exported from" "a lockfile naming another repository fails"

    root="$(plant foreign-path)"
    set_lock_field "$root" path "packages/other/tokens.json"
    expect fail "$root" "is not where the tokens are exported from" "a lockfile naming another path fails"

    root="$(plant invalid-digest)"
    set_lock_field "$root" sha256 "abc123"
    expect fail "$root" "is not a SHA-256" "a lockfile whose digest is not a SHA-256 fails"

    root="$(plant unreadable-lock)"
    echo "{}" > "$root/$TOKENS_DIR/tokens.lock.json"
    expect fail "$root" "the lockfile is not readable" "a lockfile without its fields fails"

    if [ "$failures" -ne 0 ]; then
        echo "FAIL generated tokens self-test: $failures of $cases cases did not behave."
        exit 1
    fi
    echo "Generated tokens self-test OK: $cases cases (1 clean, $((cases - 1)) planted defects that fired)"
}

if [ "${1:-}" = "--self-test" ]; then
    self_test
    exit 0
fi

ROOT="${1:-$TOOL_ROOT}"
ROOT="$(cd "$ROOT" && pwd)"
TOKENS="$ROOT/$TOKENS_DIR"
OUTPUT="$ROOT/$OUTPUT_DIR"

fail() {
    echo "FAIL generated tokens: $1"
    exit 1
}

for input in "$TOKENS/boreal-tokens.json" "$TOKENS/tokens.lock.json"; do
    [ -s "$input" ] || fail "$input is missing or empty."
done
[ -d "$OUTPUT/$CATALOG" ] || fail "$OUTPUT/$CATALOG is missing. Generate it: $REGENERATE"
[ -s "$OUTPUT/$SWIFT_SOURCE" ] || fail "$OUTPUT/$SWIFT_SOURCE is missing or empty. Generate it: $REGENERATE"

FRESH="$(mktemp -d)"
trap 'rm -rf "$FRESH"' EXIT

# 1. The generator's own verdict comes first.
if ! generator generate --tokens "$TOKENS" --output "$FRESH" > "$FRESH.log" 2>&1; then
    tail -n 30 "$FRESH.log"
    rm -f "$FRESH.log"
    fail "the token generator failed, so nothing was compared."
fi
rm -f "$FRESH.log"

# 2. An empty or half-written output is a failure, never a pass over an empty diff.
[ -d "$FRESH/$CATALOG" ] || fail "the generator exited 0 but wrote no catalog."
[ -s "$FRESH/$SWIFT_SOURCE" ] || fail "the generator exited 0 but wrote no Swift source."
COLOR_SETS=$(find "$FRESH/$CATALOG" -type f -path '*.colorset/Contents.json' | wc -l | tr -d ' ')
[ "$COLOR_SETS" -gt 0 ] || fail "the generator wrote a catalog with no colour set."
EMPTY=$(find "$FRESH" -type f -empty | wc -l | tr -d ' ')
[ "$EMPTY" -eq 0 ] || fail "the generator wrote $EMPTY empty file(s)."
WITH_DARK=$(find "$FRESH/$CATALOG" -type f -path '*.colorset/Contents.json' -exec grep -l '"dark"' {} + | wc -l | tr -d ' ')
[ "$WITH_DARK" -eq "$COLOR_SETS" ] ||
    fail "only $WITH_DARK of $COLOR_SETS generated colour sets carry a dark appearance."
ACCESSORS=$(grep -c 'public static let .* = Color("' "$FRESH/$SWIFT_SOURCE" || true)
[ "$ACCESSORS" -eq "$COLOR_SETS" ] ||
    fail "the generated Swift source has $ACCESSORS colour accessors for $COLOR_SETS colour sets."

# 3. Byte for byte, both ways: diff -r also reports a file only one side has.
STALE=0
if ! diff -r "$OUTPUT/$CATALOG" "$FRESH/$CATALOG" > "$FRESH/catalog.diff"; then
    echo "Boreal.xcassets is not what the generator writes:"
    head -n 40 "$FRESH/catalog.diff" | sed "s|$FRESH|<generated>|g; s|$ROOT/||g"
    STALE=1
fi
if ! diff -u "$OUTPUT/$SWIFT_SOURCE" "$FRESH/$SWIFT_SOURCE" > "$FRESH/source.diff"; then
    echo "BorealTokens.swift is not what the generator writes:"
    head -n 40 "$FRESH/source.diff" | sed "s|$FRESH|<generated>|g; s|$ROOT/||g"
    STALE=1
fi
if [ "$STALE" -ne 0 ]; then
    echo "Regenerate and commit the result (never edit the generated files or the vendored token file by hand):"
    echo "  $REGENERATE"
    fail "the committed generated tokens differ from the generator's output."
fi

echo "Generated tokens OK: $COLOR_SETS colour sets and BorealTokens.swift match the generator's output"
