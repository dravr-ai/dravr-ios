#!/bin/bash
# SPDX-License-Identifier: MIT OR Apache-2.0
# Copyright (c) 2026 dravr.ai
# ABOUTME: The CI gate's verdict: the parts' own, or that of an earlier green branch run of the same tree.
# ABOUTME: Sourced by ci.yml's lookup and gate jobs and by the self-test; it defines functions and runs nothing.
#
# A squash merge lands on the default branch a tree byte for byte identical to the branch tip whose
# run already passed (the merge procedure checks that the diff is empty), and the tree holds the
# workflow, the gate and every test. Running the four macOS parts again on it can only catch a
# flaky test, and it takes the account's whole concurrent macOS runner limit for about an hour,
# holding back any branch pushed meanwhile. A push to the default branch whose tree matches no such
# run (a fix pushed straight there, or a squash made after the default branch moved on) runs every
# part, and so does a run started by hand.
#
# Only a branch run is reused: on a branch the parts always run, so a green branch run is one whose
# parts all passed, while a default-branch run may itself have reused another's verdict.

# The green CI runs the lookup reads, newest first: one page of GitHub's run list, which went back
# 18 days when it was chosen, and a branch is squashed within hours of its run.
GREEN_RUNS_READ=100

# tested_run_for_tree <tree sha> <default branch>
# Reads GitHub's workflow run list (GET actions/workflows/ci.yml/runs) on stdin and prints the id of
# the newest green run of a branch other than <default branch> whose head commit has <tree sha>.
# Prints nothing when no run qualifies. Fails on a missing argument or a list it cannot read, so a
# lookup that went wrong reads red instead of passing for "no run found".
tested_run_for_tree() {
    local tree="${1:-}" default_branch="${2:-}"
    [ -n "$tree" ] || { echo "tested_run_for_tree: no tree given" >&2; return 1; }
    [ -n "$default_branch" ] || { echo "tested_run_for_tree: no default branch given" >&2; return 1; }
    # `input` under -n, because jq given no input at all prints nothing and succeeds.
    jq -rn --arg tree "$tree" --arg main "$default_branch" '
        input
        | if (.workflow_runs | type) != "array" then error("no workflow_runs array in the run list") else . end
        | [.workflow_runs[]
            | select(.conclusion == "success" and .head_branch != $main and .head_commit.tree_id == $tree)]
        | max_by(.created_at) | .id // empty'
}

# gate_verdict <the parts' result> <reused run id, or empty> <that run's URL, or empty>
# The gate passes when every part passed, or when no part ran because the lookup found a green
# branch run of this tree. A part that failed, was cancelled, or was skipped with nothing reused
# fails it, so a skip never passes by itself.
gate_verdict() {
    local parts="${1:-}" reused_run="${2:-}" reused_url="${3:-}"
    echo "The gate's parts: ${parts:-none}"
    if [ "$parts" = success ]; then
        return 0
    fi
    if [ "$parts" = skipped ] && [ -n "$reused_run" ]; then
        echo "::notice::This tree passed every part in run $reused_run ($reused_url), so its parts did not run again."
        return 0
    fi
    echo "::error::A part of the gate did not pass ($parts), and no earlier green branch run of this tree stands in for it."
    return 1
}
