#!/bin/bash
# SPDX-License-Identifier: MIT OR Apache-2.0
# Copyright (c) 2026 dravr.ai
# ABOUTME: Shared helpers for the CI checks and the live suite: covered files, the marker, the gate's parts, a chain's tiers.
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

# gate_simulator [UDID]: reads `xcrun simctl list -j` on stdin and prints the simulator the tests
# run on as `udid<TAB>name<TAB>runtime`: the available one UDID names, or else iphone_simulator's
# pick. A UDID lets several gates on one Mac run apart; on one device, one run's app install and
# sign-in sheets land in another's. Fails, with the reason on stderr, when there is none.
gate_simulator() {
    local udid="${1:-}" picked
    [ -n "$udid" ] || {
        iphone_simulator
        return
    }
    picked=$(jq -r --arg udid "$udid" '
        .devices | to_entries[] | .key as $runtime | .value[]
        | select(.udid == $udid and .isAvailable == true) | [.udid, .name, $runtime] | @tsv') || picked=""
    [ -n "$picked" ] || {
        echo "ERROR: DRAVR_GATE_SIMULATOR=$udid is not an available simulator." >&2
        return 1
    }
    printf '%s\n' "$picked"
}

# passed_test_count <name>: reads an xcresult test summary on stdin and prints how many tests
# passed, which is every test of the run. Fails, with the reason on stderr, when the summary holds
# no counts, the run did not pass, ran no test, or passed fewer tests than it ran.
passed_test_count() {
    local name="$1" summary result total passed skipped
    summary=$(cat)
    result=$(printf '%s' "$summary" | jq -r '.result')
    total=$(printf '%s' "$summary" | jq -r '.totalTestCount')
    passed=$(printf '%s' "$summary" | jq -r '.passedTests')
    skipped=$(printf '%s' "$summary" | jq -r '.skippedTests')
    case "$total$passed$skipped" in
        *[!0-9]* | "")
            echo "ERROR: the $name test summary holds no test counts: $summary" >&2
            return 1
            ;;
    esac
    [ "$result" = "Passed" ] || { echo "ERROR: $name simulator tests did not pass (result: $result)." >&2; return 1; }
    [ "$total" -gt 0 ] || { echo "ERROR: the $name simulator run ran no test, so nothing was verified." >&2; return 1; }
    [ "$passed" -eq "$total" ] || {
        echo "ERROR: only $passed of $total $name simulator tests passed ($skipped skipped)." >&2
        return 1
    }
    printf '%s\n' "$passed"
}

# The parts of the gate (GATE_PARTS) and how the UI tests are split between the parts that run them.
# `all` is every part in one process; it and `checks`, the local default, write the marker. CI runs
# each part on its own runner at once, so the run takes as long as its longest part instead of
# their sum. The UI tests are most of a whole run, so they are split three ways.
#   checks    tiers 0 to 7 (the checks, lint, the generators, the Mac-only suite and the builds), then
#             the package test bundles on the simulator (tier 8): together still shorter than a UI
#             part, and one runner fewer, which keeps every part within the account's concurrent
#             macOS runner limit
#   ui-1..3   the UI tests (tier 8), split three ways by class
# UI_SHARD_1 and UI_SHARD_2 name the classes ui-1 and ui-2 run, balanced by their durations; ui-3
# runs every other class, the appearance suite's dark pass included, so a class named in no list
# still runs. DARK_UI_TESTS runs in its own pass with the simulator set to dark (pre-push-validate.sh).
# Balanced on run 50327022582's class durations less the audit types that only report: about 26 min
# of tests a part. ui-1 holds the four classes that meet the notification prompt, so one part waits
# for it.
GATE_PARTS="all checks ui-1 ui-2 ui-3"
UI_SHARD_1="AthleteTabsUITests CheckInUITests CoachPushUITests PushUITests NotificationDoorUITests SettingsUITests RootSheetsUITests RoomsUITests CoachTrainingUITests WeekUITests TodayZoneUITests ThreadVoiceUITests"
UI_SHARD_2="CoachPagesUITests CoachUITests CoachHomeUITests ThreadUITests SessionUITests ConnectUITests LegalUITests RouteUITests ThreadStartUITests"
DARK_UI_TESTS=AppearanceUITests

# The one package suite that runs on the Mac and not on the simulator (pre-push-validate.sh, tier 6).
MAC_ONLY_SUITE=KeychainStoreTests

# gate_part_known <part>: whether <part> is one of GATE_PARTS, compared whole, so a value naming two
# parts or a part with spaces around it is refused rather than run as a part that runs nothing.
gate_part_known() {
    local known
    for known in $GATE_PARTS; do
        [ "$known" = "$1" ] && return 0
    done
    return 1
}

# gate_part_runs <part> <piece>...: whether a gate run of <part> runs any of the pieces, each a part
# name or `ui` for any of the UI parts. A whole run (`all`) runs every piece.
gate_part_runs() {
    local part="$1" piece
    shift
    [ "$part" = all ] && return 0
    for piece in "$@"; do
        case "$piece:$part" in
            "$part:$part" | ui:ui-[0-9]*) return 0 ;;
        esac
    done
    return 1
}

# ui_test_selection <part> <UI test directory> <UI test target>: prints, one per line, the
# xcodebuild arguments that select the light UI tests a gate run of <part> runs: every class but
# DARK_UI_TESTS for `all`, the classes of its list for ui-1 and ui-2, and every class neither list
# names for ui-3. Fails, with the reason on stderr, for any other part, when a class a list names
# is declared as an XCTestCase in no file of the directory (a renamed class would otherwise leave
# its list and run where nobody balanced it, and a helper class would select no test), and when a
# class is named twice (it would run twice, or the dark suite in light).
ui_test_selection() {
    local part="$1" dir="$2" target="$3" class repeated
    repeated=$(printf '%s\n' $UI_SHARD_1 $UI_SHARD_2 $DARK_UI_TESTS | sort | uniq -d | tr '\n' ' ')
    [ -z "$repeated" ] || {
        echo "ERROR: UI test classes named twice in UI_SHARD_1, UI_SHARD_2 and DARK_UI_TESTS (scripts/ci/lib.sh): $repeated" >&2
        return 1
    }
    for class in $UI_SHARD_1 $UI_SHARD_2 $DARK_UI_TESTS; do
        grep -rqE "^[[:space:]]*(@[A-Za-z]+[[:space:]]+)*(final[[:space:]]+)?class[[:space:]]+${class}[[:space:]]*:[[:space:]]*XCTestCase([^A-Za-z0-9_]|$)" \
            "$dir" 2> /dev/null || {
            echo "ERROR: the UI test class $class (scripts/ci/lib.sh) is declared in no file of $dir" >&2
            return 1
        }
    done
    case "$part" in
        all) printf '%s\n' "-only-testing:$target" "-skip-testing:$target/$DARK_UI_TESTS" ;;
        ui-1) for class in $UI_SHARD_1; do printf '%s\n' "-only-testing:$target/$class"; done ;;
        ui-2) for class in $UI_SHARD_2; do printf '%s\n' "-only-testing:$target/$class"; done ;;
        ui-3)
            printf '%s\n' "-only-testing:$target"
            for class in $UI_SHARD_1 $UI_SHARD_2 $DARK_UI_TESTS; do printf '%s\n' "-skip-testing:$target/$class"; done
            ;;
        *)
            echo "ERROR: '$part' is not a part of the gate that runs UI tests" >&2
            return 1
            ;;
    esac
}

# start_push_relay <simulator udid>: starts scripts/ci/push-relay.sh in the background on a fresh
# directory, PUSH_RELAY_DIR, and stops it and removes the directory when the gate exits. The push
# tests write their payloads there (UITests/PushRelay.swift) and the relay delivers each to the app
# with `xcrun simctl push`: XCTest cannot push. Each push is logged to $LOGS/push-relay.log, and a push
# simctl has not finished in PUSH_RELAY_LIMIT seconds, under the tests' 60 s wait (UITestTimeout.push,
# UITests/UITestSupport.swift), is refused with that reason and never sent again, as the tests count
# what each push did. Fails when no directory can be made.
PUSH_RELAY_LIMIT=45
start_push_relay() {
    PUSH_RELAY_DIR=$(mktemp -d "${TMPDIR:-/tmp}/dravr-push-relay.XXXXXX") || return 1
    "$SCRIPT_DIR/push-relay.sh" "$1" "$PUSH_RELAY_DIR" ai.dravr.app "$$" "$LOGS/push-relay.log" "$PUSH_RELAY_LIMIT" &
    PUSH_RELAY_PID=$!
    trap 'kill "$PUSH_RELAY_PID" 2> /dev/null; rm -rf "$PUSH_RELAY_DIR"' EXIT
}
