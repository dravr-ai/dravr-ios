#!/bin/bash
# SPDX-License-Identifier: MIT OR Apache-2.0
# Copyright (c) 2026 dravr.ai
# ABOUTME: Shared helpers for the CI checks and the live suite: the files a check covers, the marker, a chain's tiers.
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

# iphone_simulator: reads the output of `xcrun simctl list -j` on stdin and prints one line,
# "<udid><TAB><device name><TAB><runtime name>", for the simulator the tests run on: of the
# available iPhones on the newest available iOS version that has one, the first by device type
# identifier, then by name, then by udid.
#
# The choice never depends on the order of the listing, which simctl does not promise: the same
# machine must pick the same phone on every run. Two runtimes can carry one version (a runner image
# ships a device-specific build of iOS beside the general one), so the phones of every runtime of
# the newest version are ordered together. A runtime's devices are the ones listed under its own
# identifier.
#
# Nothing is read out of an identifier or a name, because neither is a contract: a runtime key can
# carry any suffix after its version, and a device can be renamed. A runtime is an iOS one by its
# `platform` field and is ordered by its `version` field; a device is an iPhone when its device
# type's `productFamily` says so. Returns non-zero, with the reason and what the machine does have
# on stderr, when the input is not that JSON or holds no such simulator.
iphone_simulator() {
    local listing picked
    listing=$(cat)
    picked=$(printf '%s' "$listing" | jq -r '
        ([.devicetypes[]? | select(.productFamily == "iPhone") | .identifier]) as $iphones
        | .devices as $devices
        | [ .runtimes[]?
            | select(.isAvailable == true and .platform == "iOS")
            | (.name // .identifier) as $runtime
            | ([(.version // "") | scan("[0-9]+") | tonumber]) as $version
            | ($devices[.identifier] // [])[]
            | select(.isAvailable == true)
            | select(.deviceTypeIdentifier as $type | $iphones | index($type))
            | { udid, name, deviceTypeIdentifier, runtime: $runtime, version: $version } ]
        | (map(.version) | max) as $newest
        | map(select(.version == $newest))
        | sort_by(.deviceTypeIdentifier, .name, .udid) | first
        | if . == null then empty else [.udid, .name, .runtime] | @tsv end' 2> /dev/null) || {
        echo "ERROR: 'xcrun simctl list -j' did not print the JSON the simulator choice reads" >&2
        return 1
    }
    if [ -z "$picked" ] || [ -z "${picked%%$'\t'*}" ]; then
        echo "ERROR: no available iPhone simulator on an available iOS runtime. This machine has:" >&2
        printf '%s' "$listing" | jq -r '
            (.runtimes[]? | "  runtime \(.name // .identifier) (platform \(.platform // "?"), available: \(.isAvailable // false))"),
            (.devices | to_entries[]? | "  \(.value | length) device(s) under \(.key)")' >&2 || true
        return 1
    fi
    printf '%s\n' "$picked"
}

# run_bounded <seconds> <command...>: runs the command and returns its status, or kills it and
# returns 124 (the status coreutils' timeout uses) when it is still running after <seconds>. macOS
# ships no timeout(1), and a wait on the simulator must never hold the gate until the job times out.
run_bounded() {
    local limit="$1" pid elapsed=0 status=0
    shift
    "$@" &
    pid=$!
    while kill -0 "$pid" 2> /dev/null; do
        if [ "$elapsed" -ge "$limit" ]; then
            kill "$pid" 2> /dev/null || true
            wait "$pid" 2> /dev/null || true
            return 124
        fi
        sleep 1
        elapsed=$((elapsed + 1))
    done
    wait "$pid" || status=$?
    return "$status"
}

# free_loopback_port <first>: prints the first TCP port from <first> upward that nothing listens
# on, and fails when none is free within a hundred. The UI tests' scripted server listens there:
# simulators share the Mac's network, so two gates running at once must not share a port, and the
# local Pierre server's 8081 is never one to take (AGENTS.md).
free_loopback_port() {
    local port="$1" last=$(($1 + 100))
    while [ "$port" -lt "$last" ]; do
        if [ "$port" -ne 8081 ] && ! lsof -nP -iTCP:"$port" -sTCP:LISTEN > /dev/null 2>&1; then
            printf '%s\n' "$port"
            return 0
        fi
        port=$((port + 1))
    done
    echo "ERROR: no free TCP port between $1 and $((last - 1))" >&2
    return 1
}

# chain_providers <chain>: the providers of a PIERRE_LLM_CHAIN value, one per line, lower-cased, a
# `#n` second entry folded into its provider. Names follow the platform's `LlmProviderType::parse`.
chain_providers() {
    local entry
    local IFS=,
    for entry in $1; do
        printf '%s\n' "${entry%%=*}" | sed 's/#.*//' | tr '[:upper:]' '[:lower:]' | tr -d ' '
    done
}

# chain_has_copilot_sdk <chain>: whether the chain has a copilot_sdk tier, wherever it stands. The
# providers are read whole rather than piped into `grep -q`: grep stops at the first match, and
# under `pipefail` the writer's SIGPIPE turned a chain with tiers after copilot_sdk into "none".
chain_has_copilot_sdk() {
    local provider providers
    providers=$(chain_providers "$1")
    while read -r provider; do
        case "$provider" in
            copilot_sdk | copilot-sdk) return 0 ;;
        esac
    done <<< "$providers"
    return 1
}

# simulator_infrastructure_failure <tests json>: decides whether a failed `xcodebuild test` failed
# only because a test runner never started, from the result bundle's test tree (the output of
# `xcrun xcresulttool get test-results tests`). Prints the failure messages, one per line as
# "<bundle>: <message>", and returns 0 when every failed test bundle holds no test case that ran;
# returns 1 for anything else, so a test that started and failed is never retried.
#
# The decision is structural and reads no message. When a runner cannot start (the hosted runner's
# `Timed out waiting for AX loaded notification`, `XCTWaiter(StallHandling) handleStalledWait`,
# `Test crashed with signal term before establishing connection`, README "Troubleshooting"),
# xcresulttool records the bundle's only test case as a synthetic "<runner> (<pid>) encountered an
# error" under a "System Failures" suite, with no identifier URL and no duration. Every test case
# that ran, passed or failed, carries both, and a test case that started and then crashed or timed
# out (an app launch that never finished, an assertion) is one of them. A failed bundle with no test
# case at all, a summary that is not that JSON, or a failure with no message is not this case.
simulator_infrastructure_failure() {
    printf '%s' "$1" | jq -er '
        def ran: .nodeIdentifierURL != null or .durationInSeconds != null;
        def cases: [.. | objects | select(.nodeType == "Test Case")];
        def messages: [.. | objects | select(.nodeType == "Failure Message") | .name // ""];
        [.testNodes[]? | .. | objects | select((.nodeType // "") | test("test bundle$"))
            | select(.result != "Passed")] as $failed
        | if ($failed | length) > 0
            and all($failed[]; (cases | length) > 0 and (cases | any(ran) | not)
                and (messages | length) > 0 and all(messages[]; . != ""))
          then [$failed[] | .name as $bundle | messages[] | "\($bundle): \(.)"] | .[]
          else empty end' 2> /dev/null
}

# loud <message>: a line nobody reading the run can miss, and an annotation on the CI run page.
loud() {
    echo ""
    echo "!!!!!!!! $1"
    if [ "${GITHUB_ACTIONS:-}" = "true" ]; then
        echo "::warning title=Simulator retry::$1"
    fi
}

# The crash reports of CoreSimulator's host process. On the hosted runner it crashed with SIGBUS
# in dyld and took the simulator down with it (README, "Troubleshooting"), so a retry names them.
SIMULATOR_CRASH_REPORT_GLOB="SimLaunchHost*.ips"

# run_simulator_tests <log> <bundle> <crash report dir> <since file> <run> <describe> <shutdown> <boot>
# One test run of tier 8 and its one retry. The four last arguments are commands, so the self-test
# can stand in for xcodebuild, xcresulttool and simctl:
#   <run> <bundle>        runs the tests, writing the result bundle; its output goes to <log>
#   <describe> <bundle>   prints the result bundle's test tree JSON
#   <shutdown>            shuts the simulator down; its output goes to simulator-shutdown.log
#   <boot>                boots the simulator and waits until it has settled
# When <run> fails and simulator_infrastructure_failure says no test case ran in any failed bundle,
# the first attempt's log and bundle are kept beside the second's as *-attempt-1, the crash
# reports matching SIMULATOR_CRASH_REPORT_GLOB in <crash report dir> newer than <since file> are
# copied next to the log and named, the simulator is restarted (a shutdown that fails is
# tolerated: the boot starts from whatever state it left), and <run> runs once more. A test that
# ran and failed is never retried. Returns 0 when the last run passed, with SIMULATOR_RETRY_REASON
# set to the failure messages that earned the retry, joined by "; ", or empty when there was none;
# returns 1 when the tests failed for a reason of their own, when the retry failed too, or when the
# boot failed.
run_simulator_tests() {
    local log="$1" bundle="$2" report_dir="$3" since="$4" run="$5" describe="$6" shutdown="$7" boot="$8"
    local first_log="${log%.log}-attempt-1.log" first_bundle="${bundle%.xcresult}-attempt-1.xcresult"
    local reports="${log%.log}-attempt-1-crash-reports" logs tree reason found report
    logs=$(dirname "$log")
    SIMULATOR_RETRY_REASON=""
    rm -rf "$bundle" "$first_bundle" "$first_log" "$reports"
    "$run" "$bundle" > "$log" 2>&1 && return 0
    tree=$("$describe" "$bundle" 2> /dev/null) || tree=""
    reason=$(simulator_infrastructure_failure "$tree") || return 1
    reason=$(printf '%s\n' "$reason" | awk 'NR > 1 { printf "; " } { printf "%s", $0 }')
    mv "$log" "$first_log" || return 1
    mv "$bundle" "$first_bundle" || return 1
    found=""
    if [ -d "$report_dir" ]; then
        while IFS= read -r report; do
            [ -n "$report" ] || continue
            mkdir -p "$reports" && cp "$report" "$reports/" || return 1
            found="$found $(basename "$report")"
        done < <(find "$report_dir" -maxdepth 1 -name "$SIMULATOR_CRASH_REPORT_GLOB" -newer "$since" 2> /dev/null | sort)
    fi
    loud "a test runner failed to start before any test case ran ($reason). Restarting the simulator and running them ONCE more. First attempt: $first_log. Simulator host crash reports since the gate started:${found:- none}${found:+ (copied to $reports)}"
    if ! "$shutdown" > "$logs/simulator-shutdown.log" 2>&1; then
        echo "The simulator did not shut down cleanly (log: $logs/simulator-shutdown.log); booting it from the state it is in"
    fi
    "$boot" || return 1
    "$run" "$bundle" > "$log" 2>&1 || return 1
    SIMULATOR_RETRY_REASON="$reason"
}
