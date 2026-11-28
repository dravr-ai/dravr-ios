#!/bin/bash
# SPDX-License-Identifier: MIT OR Apache-2.0
# Copyright (c) 2026 dravr.ai
# ABOUTME: Shared helpers for the CI checks: the source files a check must cover, and the marker decision.
# ABOUTME: Sourced, never executed; every helper fails closed when it cannot answer.

# Prints every Swift file of the repository at $1, tracked or not yet tracked, one per line.
# Ignored files (build output, the generated project) and files deleted from the working tree
# are left out. Returns non-zero when git cannot list the files or when the list is empty: a
# check handed nothing would otherwise pass without having looked at anything.
swift_files() {
    local root="$1" listed deleted files
    listed=$(git -C "$root" ls-files --cached --others --exclude-standard -- '*.swift') || {
        echo "ERROR: git could not list the Swift files under $root" >&2
        return 1
    }
    deleted=$(git -C "$root" ls-files --deleted -- '*.swift') || {
        echo "ERROR: git could not list the deleted files under $root" >&2
        return 1
    }
    files=$(printf '%s\n' "$listed" | grep -v '^$' | grep -vxF -f <(printf '%s\n' "$deleted" | grep -v '^$') || true)
    if [ -z "$files" ]; then
        echo "ERROR: no Swift file found under $root, so there is nothing to check" >&2
        return 1
    fi
    printf '%s\n' "$files"
}

# Prints the commit the repository at $1 has checked out, or nothing when it has no commit yet.
head_commit() {
    git -C "$1" rev-parse --verify -q HEAD || true
}

# marker_decision <root> <head at start> <git status --porcelain at start>
# Decides whether a gate run that passed may vouch for a commit. The run validated the tree it
# started on, so the marker is earned only when that tree was exactly a commit and is still the
# one checked out. Prints one word:
#   write      the tree was clean at the start, HEAD has not moved and the tree is still clean
#   no-commit  there was no commit at the start and there is none now
#   dirty      the tree differed from HEAD at the start and nothing changed during the run
#   moved      HEAD or the working tree changed during the run: what passed is not what is here
# Returns non-zero when git cannot answer.
marker_decision() {
    local root="$1" start_head="$2" start_status="$3" end_head end_status
    end_head=$(head_commit "$root")
    end_status=$(git -C "$root" status --porcelain) || {
        echo "ERROR: git could not read the working tree state of $root" >&2
        return 1
    }
    if [ "$end_head" != "$start_head" ] || [ "$end_status" != "$start_status" ]; then
        echo moved
    elif [ -z "$start_head" ]; then
        echo no-commit
    elif [ -n "$start_status" ]; then
        echo dirty
    else
        echo write
    fi
}

# Prints the top-level directory of every path on stdin that sits in one, once each.
top_level_dirs() {
    sed -n 's|^\([^/]*\)/.*|\1|p' | sort -u
}
