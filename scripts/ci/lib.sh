#!/bin/bash
# SPDX-License-Identifier: MIT OR Apache-2.0
# Copyright (c) 2026 dravr.ai
# ABOUTME: Shared helpers for the CI checks: the list of source files a check must cover.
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
