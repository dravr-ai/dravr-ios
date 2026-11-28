#!/bin/bash
# SPDX-License-Identifier: MIT OR Apache-2.0
# Copyright (c) 2026 dravr.ai
# ABOUTME: Self-test of the file checks and the marker decision: each case builds a throwaway repo and makes one fire.
# ABOUTME: A check that cannot fail proves nothing, so the gate runs this before trusting either one.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/ci/lib.sh
. "$SCRIPT_DIR/lib.sh"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

GOOD_HEADER='// ABOUTME: A fixture file used by the check self-test.
// ABOUTME: It holds nothing else.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai'

CASES=0
FAILURES=0

# new_repo <name>: creates an empty git repository and prints its path.
new_repo() {
    local dir="$WORK/$1"
    mkdir -p "$dir"
    git -C "$dir" init -q
    printf '%s\n' "$dir"
}

# expect <pass|fail> <description> <script> <repo>
expect() {
    local want="$1" description="$2" script="$3" repo="$4" got=pass
    CASES=$((CASES + 1))
    bash "$SCRIPT_DIR/$script" "$repo" > "$WORK/out.txt" 2>&1 || got=fail
    if [ "$got" = "$want" ]; then
        echo "ok   $description"
    else
        echo "FAIL $description (wanted $want, got $got):"
        sed 's/^/     /' "$WORK/out.txt"
        FAILURES=$((FAILURES + 1))
    fi
}

# expect_decision <word> <description> <repo> <head at start> <status at start>
expect_decision() {
    local want="$1" description="$2" repo="$3" start_head="$4" start_status="$5" got
    CASES=$((CASES + 1))
    got=$(marker_decision "$repo" "$start_head" "$start_status" 2> "$WORK/out.txt") || got=error
    if [ "$got" = "$want" ]; then
        echo "ok   $description"
    else
        echo "FAIL $description (wanted $want, got $got):"
        sed 's/^/     /' "$WORK/out.txt"
        FAILURES=$((FAILURES + 1))
    fi
}

# commit_all <repo> <message>: commits everything in the repo with a throwaway identity, no hooks
# (the throwaway repo has none configured) and no signing key.
commit_all() {
    git -C "$1" add -A
    git -C "$1" -c user.name=self-test -c user.email=self-test@example.invalid -c commit.gpgsign=false \
        -c core.hooksPath=/dev/null commit -q -m "$2"
}

repo=$(new_repo good)
printf '%s\n\nlet value = 1\n' "$GOOD_HEADER" > "$repo/Good.swift"
printf '// swift-tools-version: 6.4\n%s\n' "$GOOD_HEADER" > "$repo/Package.swift"
expect pass "headers: a correct file and a correct manifest pass" check-file-headers.sh "$repo"
expect pass "size: short files pass" check-file-size.sh "$repo"

repo=$(new_repo empty)
expect fail "headers: a repository with no Swift file fails" check-file-headers.sh "$repo"
expect fail "size: a repository with no Swift file fails" check-file-size.sh "$repo"

expect fail "headers: a directory that is not a repository fails" check-file-headers.sh "$WORK/absent"
expect fail "size: a directory that is not a repository fails" check-file-size.sh "$WORK/absent"

repo=$(new_repo no-header)
printf 'let value = 1\n' > "$repo/Bare.swift"
expect fail "headers: a file with no header fails" check-file-headers.sh "$repo"

repo=$(new_repo zero-bytes)
: > "$repo/Empty.swift"
expect fail "headers: a zero-byte file fails" check-file-headers.sh "$repo"

repo=$(new_repo one-aboutme)
printf '%s\n' "$GOOD_HEADER" | sed '2d' > "$repo/One.swift"
expect fail "headers: a single ABOUTME line fails" check-file-headers.sh "$repo"

repo=$(new_repo blank-aboutme)
printf '%s\n' "$GOOD_HEADER" | sed '1s/.*/\/\/ ABOUTME: /' > "$repo/Blank.swift"
expect fail "headers: an ABOUTME line with no text fails" check-file-headers.sh "$repo"

repo=$(new_repo no-spdx)
printf '%s\n' "$GOOD_HEADER" | sed '4s/.*/\/\/ SPDX-License-Identifier: Apache-2.0/' > "$repo/Licence.swift"
expect fail "headers: another licence identifier fails" check-file-headers.sh "$repo"

repo=$(new_repo no-copyright)
printf '%s\n' "$GOOD_HEADER" | sed '5s/.*/\/\/ Copyright 2026 Someone Else/' > "$repo/Holder.swift"
expect fail "headers: another copyright holder fails" check-file-headers.sh "$repo"

repo=$(new_repo manifest-order)
printf '%s\n// swift-tools-version: 6.4\n' "$GOOD_HEADER" > "$repo/Package.swift"
expect fail "headers: a manifest whose first line is not the tools version fails" check-file-headers.sh "$repo"

repo=$(new_repo ignored)
printf '%s\n' "$GOOD_HEADER" > "$repo/Good.swift"
mkdir "$repo/out"
printf 'let generated = 1\n' > "$repo/out/Generated.swift"
printf 'out/\n' > "$repo/.gitignore"
expect pass "headers: a git-ignored file is not checked" check-file-headers.sh "$repo"

repo=$(new_repo at-cap)
{ printf '%s\n' "$GOOD_HEADER"; awk 'BEGIN { for (i = 0; i < 495; i++) print "// line" }'; } > "$repo/AtCap.swift"
expect pass "size: a 500-line file passes" check-file-size.sh "$repo"

repo=$(new_repo over-cap)
{ printf '%s\n' "$GOOD_HEADER"; awk 'BEGIN { for (i = 0; i < 496; i++) print "// line" }'; } > "$repo/OverCap.swift"
expect fail "size: a 501-line file fails" check-file-size.sh "$repo"

repo=$(new_repo over-cap-no-newline)
{ printf '%s\n' "$GOOD_HEADER"; awk 'BEGIN { for (i = 0; i < 495; i++) print "// line" }'; printf '// last'; } > "$repo/NoNewline.swift"
expect fail "size: a 501-line file with no trailing newline fails" check-file-size.sh "$repo"

repo=$(new_repo suppress-none)
printf '%s\n\nlet value = 1\n' "$GOOD_HEADER" > "$repo/Good.swift"
expect pass "suppressions: a file with no directive passes" check-suppressions.sh "$repo"

repo=$(new_repo suppress-empty)
expect fail "suppressions: a repository with no Swift file fails" check-suppressions.sh "$repo"

for directive in 'swiftlint:disable force_cast' 'swiftlint:disable:next all' 'swiftlint:disable:this custom_rules' \
    'swiftlint:enable all' 'swift-format-ignore' 'swift-format-ignore-file' 'swift-format-ignore: NoBlockComments'; do
    repo=$(new_repo "suppress-$CASES")
    printf '%s\n\nlet value = 1  // %s\n' "$GOOD_HEADER" "$directive" > "$repo/Quiet.swift"
    expect fail "suppressions: '$directive' fails" check-suppressions.sh "$repo"
done

# The marker decision: a gate run vouches only for the commit it started on.
repo=$(new_repo marker)
expect_decision no-commit "marker: no commit at the start or the end writes nothing" "$repo" "" ""
printf '%s\n' "$GOOD_HEADER" > "$repo/One.swift"
expect_decision moved "marker: a file created during the run is refused" "$repo" "" ""
commit_all "$repo" first
first=$(head_commit "$repo")
expect_decision moved "marker: a first commit made during the run is refused" "$repo" "" ""
expect_decision write "marker: a clean tree on an unchanged commit earns the marker" "$repo" "$first" ""
printf '%s\n' "$GOOD_HEADER" > "$repo/Two.swift"
expect_decision moved "marker: an edit made during the run is refused" "$repo" "$first" ""
dirty=$(git -C "$repo" status --porcelain)
expect_decision dirty "marker: a tree that was already dirty and did not change writes nothing" "$repo" "$first" "$dirty"
commit_all "$repo" second
expect_decision moved "marker: a commit made during the run is refused, clean tree or not" "$repo" "$first" ""
expect_decision moved "marker: committing the dirty files during the run is refused" "$repo" "$first" "$dirty"
expect_decision error "marker: a directory that is not a repository is an error" "$WORK/absent" "$first" ""

if [ "$CASES" -eq 0 ]; then
    echo "ERROR: the self-test ran no case"
    exit 1
fi
if [ "$FAILURES" -gt 0 ]; then
    echo "Check self-test: $FAILURES of $CASES cases failed"
    exit 1
fi
echo "Check self-test OK: $CASES cases"
