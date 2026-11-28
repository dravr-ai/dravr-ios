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

# The failures the simulator's own services cause before a test can run, read from the hosted
# runner's red runs (README, "Troubleshooting"). Each is the xcresult summary's `failureText`:
# the app under test never came up, or the UI test runner was sent SIGTERM by the test machinery
# before it connected or before it ran a test. A defect in our code crashes a process with a trap
# or an abort, never with SIGTERM, and fails an assertion with its own message.
SIMULATOR_FAILURE_TEXTS=(
    "Timed out while launching application via Xcode"
    "Test crashed with signal term before establishing connection"
    "Test crashed with signal term while preparing to run tests"
)

# simulator_infrastructure_failure <summary json>: prints the reason and returns 0 when a failed
# `xcodebuild test` failed only because the simulator could not launch or connect a process, and
# returns 1 for anything else, so a real test failure is never mistaken for one. Every failure in
# the summary must carry one of SIMULATOR_FAILURE_TEXTS, and at least one failure must exist. A
# summary that is not JSON or holds no failure is not this case.
simulator_infrastructure_failure() {
    local summary="$1" texts text candidate known reason=""
    texts=$(printf '%s' "$summary" | jq -r '
        if (.failedTests // 0) > 0 and ((.testFailures // []) | length) > 0
        then .testFailures[].failureText // ""
        else error("no failure") end' 2> /dev/null) || return 1
    [ -n "$texts" ] || return 1
    while IFS= read -r text; do
        known=""
        for candidate in "${SIMULATOR_FAILURE_TEXTS[@]}"; do
            case "$text" in
                *"$candidate"*) known="$candidate" ;;
            esac
        done
        [ -n "$known" ] || return 1
        reason="$known"
    done <<< "$texts"
    printf '%s\n' "$reason"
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

# run_simulator_tests <log> <bundle> <crash report dir> <since file> <run> <summarize> <shutdown> <boot>
# Tier 8's test run and its one retry. The four last arguments are commands, so the self-test can
# stand in for xcodebuild, xcresulttool and simctl:
#   <run> <bundle>        runs the tests, writing the result bundle; its output goes to <log>
#   <summarize> <bundle>  prints the result bundle's summary JSON
#   <shutdown>            shuts the simulator down; its output goes to simulator-shutdown.log
#   <boot>                boots the simulator and waits until it has settled
# When <run> fails and simulator_infrastructure_failure says the simulator caused every failure,
# the first attempt's log and bundle are kept beside the second's as *-attempt-1, the crash
# reports matching SIMULATOR_CRASH_REPORT_GLOB in <crash report dir> newer than <since file> are
# copied next to the log and named, the simulator is restarted (a shutdown that fails is
# tolerated: the boot starts from whatever state it left), and <run> runs once more. A test that
# ran and failed is never retried. Returns 0 when the last run passed, with SIMULATOR_RETRY_REASON
# set to the reason of the retry or empty when there was none; returns 1 when the tests failed for
# a reason of their own, when the retry failed too, or when the boot failed.
run_simulator_tests() {
    local log="$1" bundle="$2" report_dir="$3" since="$4" run="$5" summarize="$6" shutdown="$7" boot="$8"
    local first_log="${log%.log}-attempt-1.log" first_bundle="${bundle%.xcresult}-attempt-1.xcresult"
    local reports="${log%.log}-attempt-1-crash-reports" logs summary reason found report
    logs=$(dirname "$log")
    SIMULATOR_RETRY_REASON=""
    rm -rf "$bundle" "$first_bundle" "$first_log" "$reports"
    "$run" "$bundle" > "$log" 2>&1 && return 0
    summary=$("$summarize" "$bundle" 2> /dev/null) || summary=""
    reason=$(simulator_infrastructure_failure "$summary") || return 1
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
    loud "simulator tests failed before a test could run ($reason). Restarting the simulator and running them ONCE more. First attempt: $first_log. Simulator host crash reports since the gate started:${found:- none}${found:+ (copied to $reports)}"
    if ! "$shutdown" > "$logs/simulator-shutdown.log" 2>&1; then
        echo "The simulator did not shut down cleanly (log: $logs/simulator-shutdown.log); booting it from the state it is in"
    fi
    "$boot" || return 1
    "$run" "$bundle" > "$log" 2>&1 || return 1
    SIMULATOR_RETRY_REASON="$reason"
}
