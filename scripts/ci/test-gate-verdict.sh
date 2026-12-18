#!/bin/bash
# SPDX-License-Identifier: MIT OR Apache-2.0
# Copyright (c) 2026 dravr.ai
# ABOUTME: Self-test cases of the CI gate's verdict: the earlier green run a tree reuses, and when the gate passes.
# ABOUTME: Sourced by test-checks.sh, which owns WORK, CASES and FAILURES; never run alone.

# shellcheck source=scripts/ci/gate-verdict.sh
. "$SCRIPT_DIR/gate-verdict.sh"

VERDICT_TREE=aaaa1111
VERDICT_OTHER_TREE=bbbb2222

# run_entry <id> <branch> <conclusion> <tree> <created at>: one run as GitHub's run list holds it.
run_entry() {
    printf '{"id": %s, "head_branch": "%s", "conclusion": "%s", "event": "push", "created_at": "%s", "head_commit": {"id": "c%s", "tree_id": "%s"}}' \
        "$1" "$2" "$3" "$5" "$1" "$4"
}

# run_list <entry>...: a run list holding the entries in the order given.
run_list() {
    local IFS=,
    printf '{"total_count": %s, "workflow_runs": [%s]}' "$#" "$*"
}

# expect_tested_run <id|none|error> <description> <run list JSON>
# "none" wants success and no output; "error" wants a failure with a reason on stderr.
expect_tested_run() {
    local want="$1" description="$2" list="$3" got
    CASES=$((CASES + 1))
    if got=$(printf '%s' "$list" | tested_run_for_tree "$VERDICT_TREE" main 2> "$WORK/out.txt"); then
        got=${got:-none}
    elif [ -s "$WORK/out.txt" ]; then
        got=error
    else
        got=silent-failure
    fi
    if [ "$got" = "$want" ]; then
        echo "ok   verdict: $description"
    else
        echo "FAIL verdict: $description (wanted $want, got $got):"
        sed 's/^/     /' "$WORK/out.txt"
        FAILURES=$((FAILURES + 1))
    fi
}

expect_tested_run 11 "a green branch run of the tree is found" \
    "$(run_list "$(run_entry 12 main success "$VERDICT_OTHER_TREE" 2026-12-18T12:00:00Z)" \
        "$(run_entry 11 feature/a success "$VERDICT_TREE" 2026-12-18T11:00:00Z)")"
expect_tested_run none "a default-branch run of the tree is not reused, since it may have reused another's" \
    "$(run_list "$(run_entry 21 main success "$VERDICT_TREE" 2026-12-18T12:00:00Z)")"
expect_tested_run none "a branch run that did not pass is not reused, whatever the list was asked for" \
    "$(run_list "$(run_entry 31 claude/a failure "$VERDICT_TREE" 2026-12-18T12:00:00Z)" \
        "$(run_entry 32 claude/b cancelled "$VERDICT_TREE" 2026-12-18T12:00:00Z)")"
expect_tested_run none "a green branch run of another tree is not reused" \
    "$(run_list "$(run_entry 41 feature/a success "$VERDICT_OTHER_TREE" 2026-12-18T12:00:00Z)")"
expect_tested_run none "an empty run list finds nothing" "$(run_list)"
expect_tested_run 52 "of two green branch runs of the tree, the newer is named, whatever the list order" \
    "$(run_list "$(run_entry 51 feature/a success "$VERDICT_TREE" 2026-12-17T09:00:00Z)" \
        "$(run_entry 52 claude/b success "$VERDICT_TREE" 2026-12-18T09:00:00Z)")"
expect_tested_run error "a reply with no run list is an error, not an absent run" '{"message": "Bad credentials"}'
expect_tested_run error "a reply that is not JSON is an error" "gh: HTTP 502"
expect_tested_run error "an empty reply is an error" ""

CASES=$((CASES + 1))
if ! printf '%s' "$(run_list)" | tested_run_for_tree "" main > /dev/null 2>&1 &&
    ! printf '%s' "$(run_list)" | tested_run_for_tree "$VERDICT_TREE" "" > /dev/null 2>&1; then
    echo "ok   verdict: a lookup with no tree or no default branch fails"
else
    echo "FAIL verdict: a lookup with no tree or no default branch passed"
    FAILURES=$((FAILURES + 1))
fi

# expect_gate <pass|fail> <the parts' result> <reused run id> <text the output must hold> <description>
expect_gate() {
    local want="$1" parts="$2" reused="$3" text="$4" description="$5" got=pass
    CASES=$((CASES + 1))
    gate_verdict "$parts" "$reused" "https://example.invalid/runs/$reused" > "$WORK/out.txt" 2>&1 || got=fail
    if [ "$got" = "$want" ] && grep -qF -- "$text" "$WORK/out.txt"; then
        echo "ok   verdict: $description"
    else
        echo "FAIL verdict: $description (wanted $want with '$text', got $got):"
        sed 's/^/     /' "$WORK/out.txt"
        FAILURES=$((FAILURES + 1))
    fi
}

expect_gate pass success "" "The gate's parts: success" "the gate passes when every part passed"
expect_gate pass skipped 61 "passed every part in run 61" "the gate passes on a reused run, and names it"
expect_gate fail skipped "" "::error::" "parts skipped with no reused run fail the gate"
expect_gate fail failure "" "did not pass (failure)" "a failed part fails the gate"
expect_gate fail failure 62 "did not pass (failure)" "a failed part fails the gate, whatever run was found"
expect_gate fail cancelled 63 "did not pass (cancelled)" "a cancelled part fails the gate, whatever run was found"
expect_gate fail "" "" "The gate's parts: none" "no result at all fails the gate"
