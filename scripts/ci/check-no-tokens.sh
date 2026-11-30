#!/bin/bash
# SPDX-License-Identifier: MIT OR Apache-2.0
# Copyright (c) 2026 dravr.ai
# ABOUTME: Fails when a file under the given paths holds a GitHub token or the value of a named secret variable.
# ABOUTME: The live workflow runs it before anything of a run is uploaded from this public repository.
#
# Usage: check-no-tokens.sh [--values-only] <path>...
#   Every regular file under each path is read: a zstd stream (an xcresult bundle's Data files) is
#   read decompressed. A path that does not exist is named and passed over, since a run that
#   failed early leaves some unwritten; no path at all is an error.
#   --values-only   only the secret values are looked for, in one bulk pass over plain bytes: for
#                   a build cache, where a token-shaped string can occur by chance in a binary.
#
# The secrets are the values of the variables CHECK_TOKEN_VARS names (default
# "COPILOT_GITHUB_TOKEN DRAVR_PRIVATE_DEPS_TOKEN"); an unset or empty one is skipped. A hit is
# reported by file and kind, never by the text that matched.

set -euo pipefail

# GitHub's token prefixes (OAuth, classic personal, server, user-to-server, refresh) and the
# fine-grained personal token.
TOKEN_RE='(gh[opsur]_[A-Za-z0-9]{36,}|github_pat_[A-Za-z0-9_]{22,})'
# The four bytes a zstd frame opens with.
ZSTD_MAGIC=28b52ffd

VALUES_ONLY=no
if [ "${1:-}" = --values-only ]; then
    VALUES_ONLY=yes
    shift
fi
[ "$#" -gt 0 ] || {
    echo "check-no-tokens: no path to check" >&2
    exit 2
}

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
VALUES="$WORK/values"
(
    umask 077
    : > "$VALUES"
    for name in ${CHECK_TOKEN_VARS:-COPILOT_GITHUB_TOKEN DRAVR_PRIVATE_DEPS_TOKEN}; do
        [ -z "${!name:-}" ] || printf '%s\n' "${!name}" >> "$VALUES"
    done
)
value_count=$(grep -c . "$VALUES" || true)
if [ "$VALUES_ONLY" = yes ] && [ "$value_count" -eq 0 ]; then
    echo "check-no-tokens: --values-only with no secret value set (CHECK_TOKEN_VARS)" >&2
    exit 2
fi

hits=0
files=0

# report <file> <kind>
report() {
    echo "::error file=$1::check-no-tokens: $1 holds $2"
    hits=$((hits + 1))
}

# scan_bytes <file> <bytes> <label>: the bytes, read for a token shape and each value, reported as
# the file's.
scan_bytes() {
    local file="$1" bytes="$2" label="$3"
    if grep -aqE "$TOKEN_RE" "$bytes"; then
        report "$file" "a GitHub token${label}"
    fi
    if [ "$value_count" -gt 0 ] && grep -aqF -f "$VALUES" "$bytes"; then
        report "$file" "the value of a secret variable${label}"
    fi
}

scan_file() {
    local file="$1" magic
    files=$((files + 1))
    magic=$(head -c 4 "$file" | xxd -p)
    if [ "$magic" = "$ZSTD_MAGIC" ]; then
        command -v zstd > /dev/null 2>&1 || {
            echo "check-no-tokens: $file is zstd-compressed and zstd is not installed" >&2
            exit 2
        }
        if zstd -dcq "$file" > "$WORK/stream" 2> /dev/null; then
            scan_bytes "$file" "$WORK/stream" " (decompressed)"
        else
            report "$file" "a zstd stream that could not be read"
        fi
    else
        scan_bytes "$file" "$file" ""
    fi
}

checked=0
for path in "$@"; do
    if [ ! -e "$path" ]; then
        echo "check-no-tokens: $path does not exist, passed over"
        continue
    fi
    checked=$((checked + 1))
    if [ "$VALUES_ONLY" = yes ]; then
        while IFS= read -r file; do
            report "$file" "the value of a secret variable"
        done < <(grep -rlaF -f "$VALUES" -- "$path" 2> /dev/null || true)
        continue
    fi
    while IFS= read -r -d '' file; do
        scan_file "$file"
    done < <(find "$path" -type f -print0)
done

if [ "$hits" -gt 0 ]; then
    echo "check-no-tokens: $hits finding(s); nothing of these paths may be published" >&2
    exit 1
fi
if [ "$VALUES_ONLY" = yes ]; then
    echo "check-no-tokens: no secret value in $checked path(s) ($value_count value(s))"
else
    echo "check-no-tokens: no token in $files file(s) of $checked path(s) ($value_count secret value(s) looked for)"
fi
