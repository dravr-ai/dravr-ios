#!/bin/bash
# SPDX-License-Identifier: MIT OR Apache-2.0
# Copyright (c) 2026 dravr.ai
# ABOUTME: Self-test of the file checks, the marker decision, the simulator choice and retry, and the drift checks.
# ABOUTME: A check that cannot fail proves nothing, so the gate runs this before trusting either one.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/ci/lib.sh
. "$SCRIPT_DIR/lib.sh"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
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

# expect_output <pass|fail> <text the output must hold> <description> <script> <argument>...
# For a check with several ways to fail: the verdict alone does not say it failed for the reason
# the case planted.
expect_output() {
    local want="$1" text="$2" description="$3" script="$4" got=pass
    CASES=$((CASES + 1))
    bash "$SCRIPT_DIR/$script" "${@:5}" > "$WORK/out.txt" 2>&1 || got=fail
    if [ "$got" = "$want" ] && grep -qF -- "$text" "$WORK/out.txt"; then
        echo "ok   $description"
    else
        echo "FAIL $description (wanted $want with '$text', got $got):"
        sed 's/^/     /' "$WORK/out.txt"
        FAILURES=$((FAILURES + 1))
    fi
}

# strings_copy <name>: copies what the strings drift check reads (the vendored catalogue and the
# committed generated files) into a scratch root, and prints that root.
strings_copy() {
    local root="$WORK/strings-$1" package=Packages/DravrStrings
    mkdir -p "$root/design" "$root/$package/Sources/DravrStrings" "$root/$package/Tests/DravrStringsTests"
    cp -R "$REPO_ROOT/design/strings" "$root/design/"
    cp -R "$REPO_ROOT/$package/Sources/DravrStrings/Resources" "$REPO_ROOT/$package/Sources/DravrStrings/Generated" \
        "$root/$package/Sources/DravrStrings/"
    cp -R "$REPO_ROOT/$package/Tests/DravrStringsTests/Generated" "$root/$package/Tests/DravrStringsTests/"
    printf '%s\n' "$root"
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

# simctl_listing <device entries of the newest runtime> <its identifier> <its version>
# Prints `xcrun simctl list -j` as a machine has it, with an older iOS runtime holding one iPhone
# and a watchOS runtime beside the runtime under test.
simctl_listing() {
    local devices="$1" identifier="${2:-com.apple.CoreSimulator.SimRuntime.iOS-27-2}" version="${3:-27.2}"
    cat << JSON
{
  "devicetypes": [
    {"productFamily": "iPhone", "identifier": "type.phone", "name": "iPhone 18 Pro"},
    {"productFamily": "iPad", "identifier": "type.tablet", "name": "iPad Air"},
    {"productFamily": "Apple Watch", "identifier": "type.watch", "name": "Apple Watch"}
  ],
  "runtimes": [
    {"identifier": "com.apple.CoreSimulator.SimRuntime.iOS-26-9", "version": "26.9", "platform": "iOS",
     "isAvailable": true, "name": "iOS 26.9"},
    {"identifier": "$identifier", "version": "$version", "platform": "iOS",
     "isAvailable": true, "name": "iOS $version"},
    {"identifier": "com.apple.CoreSimulator.SimRuntime.watchOS-99-0", "version": "99.0", "platform": "watchOS",
     "isAvailable": true, "name": "watchOS 99.0"}
  ],
  "devices": {
    "com.apple.CoreSimulator.SimRuntime.iOS-26-9": [
      {"udid": "OLDER-PHONE", "isAvailable": true, "deviceTypeIdentifier": "type.phone", "name": "iPhone 18 Pro"}
    ],
    "$identifier": [$devices],
    "com.apple.CoreSimulator.SimRuntime.watchOS-99-0": [
      {"udid": "WATCH", "isAvailable": true, "deviceTypeIdentifier": "type.watch", "name": "iPhone on the wrist"}
    ]
  },
  "pairs": {}
}
JSON
}

# expect_simulator <udid|none> <description> <simctl JSON>
# "none" wants the choice refused with a non-zero status and a reason on stderr.
expect_simulator() {
    local want="$1" description="$2" listing="$3" got
    CASES=$((CASES + 1))
    if got=$(printf '%s' "$listing" | iphone_simulator 2> "$WORK/out.txt"); then
        got=${got%%$'\t'*}
    elif [ -s "$WORK/out.txt" ]; then
        got=none
    else
        got=silent-failure
    fi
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

# The simulator choice. The first listing is the hosted runner's shape, which broke a choice that
# read the version out of the key: a runtime whose identifier carries a model suffix after it.
PHONE='{"udid": "PHONE", "isAvailable": true, "deviceTypeIdentifier": "type.phone", "name": "iPhone 18 Pro"}'
TABLET='{"udid": "TABLET", "isAvailable": true, "deviceTypeIdentifier": "type.tablet", "name": "iPhone-sized iPad"}'
expect_simulator PHONE "simulator: a runtime key with a non-numeric suffix is chosen by its version field" \
    "$(simctl_listing "$PHONE" com.apple.CoreSimulator.SimRuntime.iOS-27-2-iPhone19 27.2)"
expect_simulator PHONE "simulator: the newest iOS runtime wins, 26.10 over 26.9" \
    "$(simctl_listing "$PHONE" com.apple.CoreSimulator.SimRuntime.iOS-26-10 26.10)"
expect_simulator RENAMED "simulator: a renamed iPhone is chosen by its device type, after the iPad listed first" \
    "$(simctl_listing "$TABLET, $(printf '%s' "$PHONE" | sed 's/"PHONE"/"RENAMED"/; s/"iPhone 18 Pro"/"Test device"/')")"
expect_simulator FIRST-BY-NAME "simulator: of two iPhones of one device type, the first by name is chosen, whatever the listing order" \
    "$(simctl_listing "$(printf '%s' "$PHONE" | sed 's/"iPhone 18 Pro"/"iPhone B"/'), $(printf '%s' "$PHONE" | sed 's/"PHONE"/"FIRST-BY-NAME"/; s/"iPhone 18 Pro"/"iPhone A"/')")"
expect_simulator FIRST-BY-TYPE "simulator: the device type identifier orders iPhones before the name does" \
    "$(simctl_listing "$(printf '%s' "$PHONE" | sed 's/"iPhone 18 Pro"/"iPhone A"/'), $(printf '%s' "$PHONE" | sed 's/"PHONE"/"FIRST-BY-TYPE"/; s/"type.phone"/"type.a-phone"/; s/"iPhone 18 Pro"/"iPhone Z"/')" |
        sed 's/^  "devicetypes": \[$/&{"productFamily": "iPhone", "identifier": "type.a-phone", "name": "iPhone Z"},/')"
SAME_VERSION=com.apple.CoreSimulator.SimRuntime.iOS-26-9-iPhone19-4
expect_simulator OLDER-PHONE "simulator: of two runtimes of one version, the first iPhone by name wins when its runtime is listed first" \
    "$(simctl_listing "$(printf '%s' "$PHONE" | sed 's/"iPhone 18 Pro"/"iPhone Z"/')" "$SAME_VERSION" 26.9)"
expect_simulator PHONE "simulator: of two runtimes of one version, the first iPhone by name wins when its runtime is listed last" \
    "$(simctl_listing "$(printf '%s' "$PHONE" | sed 's/"iPhone 18 Pro"/"iPhone 10"/')" "$SAME_VERSION" 26.9)"
expect_simulator OLDER-PHONE "simulator: iPhones listed under a key that is not the newest runtime's identifier are not that runtime's" \
    "$(simctl_listing "$PHONE" | sed 's/^    "com.apple.CoreSimulator.SimRuntime.iOS-27-2": \[/    "com.apple.CoreSimulator.SimRuntime.iOS-27-2-other": [/')"
expect_simulator OLDER-PHONE "simulator: a newest runtime with no iPhone falls to the next one that has one" \
    "$(simctl_listing "$TABLET")"
expect_simulator OLDER-PHONE "simulator: an unavailable iPhone is not chosen" \
    "$(simctl_listing "$(printf '%s' "$PHONE" | sed 's/"isAvailable": true/"isAvailable": false/')")"
expect_simulator none "simulator: no iPhone on any iOS runtime is refused, whatever a watch is named" \
    "$(simctl_listing "$TABLET" | sed 's/"type.phone", "name": "iPhone 18 Pro"}$/"type.tablet", "name": "iPad Air"}/')"
expect_simulator none "simulator: a listing with no runtime is refused" '{"devices": {}, "devicetypes": [], "runtimes": []}'
expect_simulator none "simulator: an empty listing is refused" ""
expect_simulator none "simulator: output that is not JSON is refused" "xcrun: error: unable to find utility"

# The UI tests' port: a port something listens on is passed over, and 8081 is never chosen.
CASES=$((CASES + 1))
held=$(free_loopback_port 47000)
python3 -c "import socket, time; s = socket.socket(); s.bind(('127.0.0.1', $held)); s.listen(); time.sleep(30)" &
holder=$!
for _ in 1 2 3 4 5 6 7 8 9 10; do
    lsof -nP -iTCP:"$held" -sTCP:LISTEN > /dev/null 2>&1 && break
    sleep 0.2
done
chosen=$(free_loopback_port "$held")
kill "$holder" 2> /dev/null || true
wait "$holder" 2> /dev/null || true
if [ -n "$chosen" ] && [ "$chosen" -gt "$held" ]; then
    echo "ok   port: a port with a listener is passed over ($held held, $chosen chosen)"
else
    echo "FAIL port: a port with a listener is passed over ($held held, '$chosen' chosen)"
    FAILURES=$((FAILURES + 1))
fi
CASES=$((CASES + 1))
if [ "$(free_loopback_port 8081)" != 8081 ]; then
    echo "ok   port: the local Pierre server's 8081 is never chosen"
else
    echo "FAIL port: the local Pierre server's 8081 was chosen"
    FAILURES=$((FAILURES + 1))
fi

# A model chain's copilot_sdk tier is found wherever it stands, under this script's `pipefail`: the
# dev chain has tiers after it, which once read as "no copilot_sdk tier" and left the token out.
expect_chain() {
    local want="$1" chain="$2" got=no
    CASES=$((CASES + 1))
    if chain_has_copilot_sdk "$chain"; then
        got=yes
    fi
    if [ "$got" = "$want" ]; then
        echo "ok   chain: copilot_sdk tier $want in '$chain'"
    else
        echo "FAIL chain: copilot_sdk tier wanted $want, got $got in '$chain'"
        FAILURES=$((FAILURES + 1))
    fi
}
expect_chain yes "copilot_sdk=claude-sonnet-5.5"
expect_chain yes "copilot_sdk=claude-sonnet-5.5,claude_code=sonnet,gemini=gemini-flash-lite-latest"
expect_chain yes "anthropic=a,anthropic#2=b,anthropic#3=c,copilot_sdk=d,claude_code=e,gemini=f,groq=g,local=h"
expect_chain yes "Copilot-SDK=x,gemini"
expect_chain no "gemini=gemini-flash-lite-latest,claude_code=sonnet"
expect_chain no "copilot=claude-opus-4.6"
expect_chain no ""

# The tier 8 retry: its decision and its orchestration, with stand-ins for xcodebuild and simctl.
# shellcheck source=scripts/ci/test-simulator-retry.sh
. "$SCRIPT_DIR/test-simulator-retry.sh"

# The drift checks. Each compares committed generated files with a fresh run of its generator, so
# each must fail on a copy where the two differ, and for that reason.
expect_output pass "planted defects that fired)" \
    "tokens: a clean copy passes and every planted defect of the token drift check fires" \
    check-generated-tokens.sh --self-test

STRINGS_CATALOG=Packages/DravrStrings/Sources/DravrStrings/Resources/Localizable.xcstrings
STRINGS_DRIFT="the committed files differ from what design/strings generates"
root=$(strings_copy clean)
expect_output pass "Generated strings OK" "strings: an untouched copy passes" check-generated-strings.sh "$root"

root=$(strings_copy edited-catalog)
sed -i.bak 's/Sign Out/Edited by hand/' "$root/$STRINGS_CATALOG"
rm "$root/$STRINGS_CATALOG.bak"
expect_output fail "$STRINGS_DRIFT" "strings: a hand-edited String Catalog fails" check-generated-strings.sh "$root"

root=$(strings_copy stale-accessor)
echo "// edited by hand" >> "$root/Packages/DravrStrings/Sources/DravrStrings/Generated/L10n+Common.swift"
expect_output fail "$STRINGS_DRIFT" "strings: a hand-edited accessor file fails" check-generated-strings.sh "$root"

root=$(strings_copy orphan-accessor)
cp "$root/Packages/DravrStrings/Sources/DravrStrings/Generated/L10n+Common.swift" \
    "$root/Packages/DravrStrings/Sources/DravrStrings/Generated/L10n+RemovedUpstream.swift"
expect_output fail "$STRINGS_DRIFT" "strings: an accessor file no key stands behind fails" check-generated-strings.sh "$root"

root=$(strings_copy edited-vendored)
sed -i.bak 's/Sign Out/Edited by hand/' "$root/design/strings/en.json"
rm "$root/design/strings/en.json.bak"
expect_output fail "the generator failed" "strings: a vendored locale edited after it was pinned fails" \
    check-generated-strings.sh "$root"

root=$(strings_copy no-design)
rm -r "${root:?}/design/strings"
expect_output fail "does not exist" "strings: a missing design directory fails" check-generated-strings.sh "$root"

# The token check the live workflow runs before an upload from this public repository: each kind
# of leak must fail it, in a plain log and in a zstd stream the way an xcresult bundle stores one.
# The fixtures are built at run time, so no token-shaped string sits in the repository.
leaks="$WORK/leaks"
mkdir -p "$leaks"
fake_token() {
    printf '%s_%s' "$1" "$(printf 'A%.0s' $(seq 1 "$2"))"
}
export CHECK_TOKEN_VARS=FAKE_LIVE_SECRET FAKE_LIVE_SECRET=planted-secret-value-1234
echo "live: stack stopped and worktree removed" > "$leaks/clean.log"
expect_output pass "no token in 1 file(s)" "secrets: a log with no token passes" check-no-tokens.sh "$leaks"
for kind in gho:36 ghp:36 ghs:36 github_pat:82; do
    fake_token "${kind%%:*}" "${kind#*:}" > "$leaks/leak.log"
    expect_output fail "holds a GitHub token" "secrets: a ${kind%%:*} token in a log fails" check-no-tokens.sh "$leaks"
done
echo "export COPILOT_GITHUB_TOKEN=$FAKE_LIVE_SECRET" > "$leaks/leak.log"
expect_output fail "holds the value of a secret variable" "secrets: a secret's value in a log fails" \
    check-no-tokens.sh "$leaks"
rm "$leaks/leak.log"
fake_token gho 36 | zstd -q > "$leaks/data.0"
expect_output fail "holds a GitHub token (decompressed)" "secrets: a token in a zstd stream fails" \
    check-no-tokens.sh "$leaks"
rm "$leaks/data.0"
expect_output pass "no secret value in 1 path(s)" "secrets: --values-only passes a tree with no secret value" \
    check-no-tokens.sh --values-only "$leaks"
mkdir -p "$leaks/cache/git/db"
echo "url = https://x-access-token:$FAKE_LIVE_SECRET@github.com/" > "$leaks/cache/git/db/config"
expect_output fail "holds the value of a secret variable" "secrets: --values-only finds a secret's value in a cache" \
    check-no-tokens.sh --values-only "$leaks"
expect_output fail "no path to check" "secrets: no path at all is an error" check-no-tokens.sh
unset CHECK_TOKEN_VARS FAKE_LIVE_SECRET

if [ "$CASES" -eq 0 ]; then
    echo "ERROR: the self-test ran no case"
    exit 1
fi
if [ "$FAILURES" -gt 0 ]; then
    echo "Check self-test: $FAILURES of $CASES cases failed"
    exit 1
fi
echo "Check self-test OK: $CASES cases"
