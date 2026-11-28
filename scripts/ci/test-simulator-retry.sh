#!/bin/bash
# SPDX-License-Identifier: MIT OR Apache-2.0
# Copyright (c) 2026 dravr.ai
# ABOUTME: Self-test cases of tier 8's retry: the decision, the bounded wait, and the run-and-retry orchestration.
# ABOUTME: Sourced by test-checks.sh, which owns WORK, CASES and FAILURES; never executed on its own.

# expect_bounded <status> <description> <seconds> <command...>
expect_bounded() {
    local want="$1" description="$2" limit="$3" got=0
    shift 3
    CASES=$((CASES + 1))
    run_bounded "$limit" "$@" > "$WORK/out.txt" 2>&1 || got=$?
    if [ "$got" = "$want" ]; then
        echo "ok   $description"
    else
        echo "FAIL $description (wanted status $want, got $got):"
        sed 's/^/     /' "$WORK/out.txt"
        FAILURES=$((FAILURES + 1))
    fi
}

# The tier 8 retry decision, over test trees shaped as `xcresulttool get test-results tests` prints
# them for the hosted runner's red runs. A runner that never started leaves one synthetic test case
# with no identifier URL and no duration under "System Failures"; a test case that ran carries both.
# The four runner messages are the hosted runner's, from red runs that passed on a rerun of the
# same commit (README, "Troubleshooting").
AX_TIMEOUT='The test runner failed to initialize for UI testing. (Underlying Error: Timed out waiting for AX loaded notification)'
STALLED_WAIT='The test runner crashed while preparing to run tests: DravrUITests-Runner at -[XCTWaiter(StallHandling) handleStalledWait:]'
RUNNER_UNCONNECTED='Test crashed with signal term before establishing connection.'
RUNNER_UNPREPARED='Test crashed with signal term while preparing to run tests.'
LAUNCH_TIMEOUT='Failed to launch <XCUIApplicationImpl: 0x1 ai.dravr.app at Dravr.app> via Xcode: Timed out while launching application via Xcode.'
ASSERTION_FAILURE='XCTAssertTrue failed - the wordmark is not shown'

# runner_failure <message>: the UI test bundle's subtree when its runner never started.
runner_failure() {
    jq -n --arg message "$1" '{name: "DravrUITests", nodeType: "UI test bundle", result: "Failed",
        nodeIdentifierURL: "test://com.apple.xcode/Dravr/DravrUITests",
        children: [{name: "System Failures", nodeType: "Test Suite", result: "Failed",
            children: [{name: "DravrUITests-Runner (51769) encountered an error",
                nodeIdentifier: "DravrUITests-Runner (51769) encountered an error", nodeType: "Test Case",
                result: "Failed", children: [{name: $message, nodeType: "Failure Message"}]}]}]}'
}
# ran_case <Passed|Failed> [message]: a test case that ran, with its failure message when it failed.
ran_case() {
    jq -n --arg result "$1" --arg message "${2:-}" '{name: "testLaunchShowsWordmarkNotMisconfiguration()",
        nodeIdentifier: "LaunchUITests/testLaunchShowsWordmarkNotMisconfiguration()",
        nodeIdentifierURL: "test://com.apple.xcode/Dravr/DravrUITests/LaunchUITests/testLaunchShowsWordmarkNotMisconfiguration",
        nodeType: "Test Case", result: $result, duration: "4s", durationInSeconds: 4.2,
        children: (if $message == "" then [] else [{name: $message, nodeType: "Failure Message"}] end)}'
}
# ui_bundle <Passed|Failed> <test case or suite...>: the UI test bundle holding the nodes given.
ui_bundle() {
    local result="$1"
    shift
    jq -n --arg result "$result" '{name: "DravrUITests", nodeType: "UI test bundle", result: $result,
        children: [{name: "LaunchUITests", nodeType: "Test Suite", result: $result, children: $ARGS.positional}]}' \
        --jsonargs "$@"
}
# package_bundle <Passed|Failed>: a package test bundle whose one Swift Testing test passed or failed.
package_bundle() {
    jq -n --arg result "$1" '{name: "DravrAPITests", nodeType: "Unit test bundle", result: $result,
        children: [{name: "Redaction", nodeType: "Test Suite", result: $result,
            children: [{name: "dropsTheQuery()", nodeType: "Test Case", result: $result, durationInSeconds: 0.01,
                nodeIdentifierURL: "test://com.apple.xcode/DravrAPI/DravrAPITests/Redaction/dropsTheQuery()",
                children: (if $result == "Failed" then [{name: "Expectation failed: (total → 0) > 0",
                    nodeType: "Failure Message"}] else [] end)}]}]}'
}
# test_tree <bundle...>: the whole tree, one test plan holding the bundles given.
test_tree() {
    jq -n '{devices: [{deviceName: "iPhone 17"}], testNodes: [{name: "Dravr", nodeType: "Test Plan",
        result: (if any($ARGS.positional[]; .result == "Failed") then "Failed" else "Passed" end),
        children: $ARGS.positional}]}' --jsonargs "$@"
}

# expect_infrastructure <retry|no-retry> <description> <tree json> [text the evidence must hold]
# The retry decision of tier 8: only a runner that never started may be retried, and the messages
# it printed are the evidence the retry names.
expect_infrastructure() {
    local want="$1" description="$2" tree="$3" evidence="${4:-}" got=no-retry
    CASES=$((CASES + 1))
    simulator_infrastructure_failure "$tree" > "$WORK/out.txt" 2>&1 && got=retry
    if [ "$got" = "$want" ] && { [ -z "$evidence" ] || grep -qxF -- "$evidence" "$WORK/out.txt"; }; then
        echo "ok   $description"
    else
        echo "FAIL $description (wanted $want${evidence:+ with '$evidence'}, got $got):"
        sed 's/^/     /' "$WORK/out.txt"
        FAILURES=$((FAILURES + 1))
    fi
}
for message in "$AX_TIMEOUT" "$STALLED_WAIT" "$RUNNER_UNCONNECTED" "$RUNNER_UNPREPARED"; do
    expect_infrastructure retry "retry: a UI runner that never started is retried: '$message'" \
        "$(test_tree "$(runner_failure "$message")" "$(package_bundle Passed)")" "DravrUITests: $message"
    expect_infrastructure no-retry "retry: the same message on a test case that ran is not retried: '$message'" \
        "$(test_tree "$(ui_bundle Failed "$(ran_case Failed "$message")")" "$(package_bundle Passed)")"
    expect_infrastructure no-retry "retry: a runner failure beside an assertion in a package bundle is not retried: '$message'" \
        "$(test_tree "$(runner_failure "$message")" "$(package_bundle Failed)")"
done
expect_infrastructure retry "retry: a runner that never started is retried when it is the only bundle run" \
    "$(test_tree "$(runner_failure "$AX_TIMEOUT")")" "DravrUITests: $AX_TIMEOUT"
expect_infrastructure no-retry "retry: an assertion failure is never retried" \
    "$(test_tree "$(ui_bundle Failed "$(ran_case Failed "$ASSERTION_FAILURE")")" "$(package_bundle Passed)")"
expect_infrastructure no-retry "retry: an app launch that timed out inside a test case is not retried" \
    "$(test_tree "$(ui_bundle Failed "$(ran_case Failed "$LAUNCH_TIMEOUT")")" "$(package_bundle Passed)")"
expect_infrastructure no-retry "retry: a runner that failed after a test case ran in its bundle is not retried" \
    "$(test_tree "$(runner_failure "$RUNNER_UNPREPARED" | jq --argjson ran "$(ran_case Passed)" '.children += [$ran]')")"
expect_infrastructure no-retry "retry: a synthetic runner case that carries a duration is not retried" \
    "$(test_tree "$(runner_failure "$AX_TIMEOUT" | jq '.children[0].children[0].durationInSeconds = 3')")"
expect_infrastructure no-retry "retry: a runner failure with no message is not retried" \
    "$(test_tree "$(runner_failure "$AX_TIMEOUT" | jq '.children[0].children[0].children = []')")"
expect_infrastructure no-retry "retry: a failed bundle that holds no test case is not retried" \
    "$(test_tree "$(runner_failure "$AX_TIMEOUT" | jq '.children = []')")"
expect_infrastructure no-retry "retry: a tree with no failed bundle is not retried" \
    "$(test_tree "$(ui_bundle Passed "$(ran_case Passed)")" "$(package_bundle Passed)")"
expect_infrastructure no-retry "retry: a tree with no bundle is not retried" "$(test_tree)"
expect_infrastructure no-retry "retry: a missing result bundle is not retried" ""
expect_infrastructure no-retry "retry: output that is not JSON is not retried" "Error: no such file"
expect_bounded 0 "bounded: a command that ends in time passes its status through" 5 true
expect_bounded 3 "bounded: a command that fails in time passes its failure through" 5 sh -c 'exit 3'
expect_bounded 124 "bounded: a command still running at the bound is stopped with 124" 1 sleep 30

# Stand-ins for the commands run_simulator_tests drives. They stand in because the real ones need a
# simulator, and the failures the retry answers cannot be produced on demand. STUB_OUTCOMES lists
# what each run of the tests ends in: pass, infra (a runner that never started) or real (an
# assertion). A run writes a result bundle holding its outcome, which the test tree reads back,
# the way xcresulttool reads what xcodebuild wrote.
stub_run() {
    local bundle="$1" outcome
    STUB_RUNS=$((STUB_RUNS + 1))
    outcome="${STUB_OUTCOMES[$((STUB_RUNS - 1))]:-pass}"
    mkdir -p "$bundle"
    printf '%s\n' "$outcome" > "$bundle/outcome"
    echo "attempt $STUB_RUNS: $outcome"
    [ "$outcome" = pass ]
}
stub_tree() {
    case "$(cat "$1/outcome")" in
        infra) test_tree "$(runner_failure "$RUNNER_UNPREPARED")" ;;
        real) test_tree "$(ui_bundle Failed "$(ran_case Failed "$ASSERTION_FAILURE")")" ;;
        *) test_tree "$(ui_bundle Passed "$(ran_case Passed)")" ;;
    esac
}
# simctl shutdown can fail on a simulator that already went down; the retry must go on regardless.
stub_shutdown() {
    STUB_SHUTDOWNS=$((STUB_SHUTDOWNS + 1))
    echo "Unable to shutdown device in current state: Shutdown"
    return 149
}
stub_boot() {
    STUB_BOOTS=$((STUB_BOOTS + 1))
}

# expect_retry <status> <runs> <attempt kept: yes|no> <description> <outcome...>
# Runs run_simulator_tests over the stand-ins in a fresh directory that already holds a stale first
# attempt and a crash report from before the gate started, and checks the status, how many runs
# and restarts happened, and that a first attempt and its crash report are kept exactly on a retry.
expect_retry() {
    local want="$1" want_runs="$2" kept="$3" description="$4" dir got=0 problems=""
    shift 4
    CASES=$((CASES + 1))
    STUB_OUTCOMES=("$@")
    STUB_RUNS=0
    STUB_SHUTDOWNS=0
    STUB_BOOTS=0
    dir=$(mktemp -d "$WORK/retry.XXXXXX")
    mkdir -p "$dir/logs" "$dir/reports" "$dir/test-attempt-1.xcresult"
    echo stale > "$dir/logs/test-attempt-1.log"
    echo old > "$dir/reports/SimLaunchHost.arm64-before.ips"
    touch -t 202601010000 "$dir/reports/SimLaunchHost.arm64-before.ips"
    touch -t 202601010001 "$dir/since"
    echo crash > "$dir/reports/SimLaunchHost.arm64-during.ips"
    echo other > "$dir/reports/logd-during.ips"
    run_simulator_tests "$dir/logs/test.log" "$dir/test.xcresult" "$dir/reports" "$dir/since" \
        stub_run stub_tree stub_shutdown stub_boot > "$WORK/out.txt" 2>&1 || got=$?
    [ "$got" = "$want" ] || problems="$problems status $got;"
    [ "$STUB_RUNS" = "$want_runs" ] || problems="$problems $STUB_RUNS runs;"
    if [ "$kept" = yes ]; then
        [ "$STUB_SHUTDOWNS" = 1 ] && [ "$STUB_BOOTS" = 1 ] || problems="$problems restarted $STUB_SHUTDOWNS/$STUB_BOOTS;"
        grep -qx "attempt 1: infra" "$dir/logs/test-attempt-1.log" || problems="$problems first log not kept;"
        grep -qx infra "$dir/test-attempt-1.xcresult/outcome" || problems="$problems first bundle not kept;"
        grep -qx "attempt 2: ${STUB_OUTCOMES[1]}" "$dir/logs/test.log" || problems="$problems second log missing;"
        [ -f "$dir/logs/test-attempt-1-crash-reports/SimLaunchHost.arm64-during.ips" ] ||
            problems="$problems crash report not copied;"
        [ ! -e "$dir/logs/test-attempt-1-crash-reports/SimLaunchHost.arm64-before.ips" ] &&
            [ ! -e "$dir/logs/test-attempt-1-crash-reports/logd-during.ips" ] ||
            problems="$problems a report from before the gate or of another process was copied;"
        grep -q "SimLaunchHost.arm64-during.ips" "$WORK/out.txt" || problems="$problems crash report not named;"
        grep -q "did not shut down cleanly" "$WORK/out.txt" || problems="$problems shutdown failure not reported;"
    else
        [ "$STUB_SHUTDOWNS" = 0 ] && [ "$STUB_BOOTS" = 0 ] || problems="$problems restarted $STUB_SHUTDOWNS/$STUB_BOOTS;"
        [ ! -e "$dir/logs/test-attempt-1.log" ] && [ ! -e "$dir/test-attempt-1.xcresult" ] &&
            [ ! -e "$dir/logs/test-attempt-1-crash-reports" ] || problems="$problems a first attempt is left;"
        grep -qsx "attempt 1: $1" "$dir/logs/test.log" || problems="$problems log missing;"
    fi
    if [ "$want" = 0 ] && [ "$kept" = yes ]; then
        [ "${SIMULATOR_RETRY_REASON:-}" = "DravrUITests: $RUNNER_UNPREPARED" ] ||
            problems="$problems retry reason '${SIMULATOR_RETRY_REASON:-}';"
    elif [ "$want" = 0 ]; then
        [ -z "${SIMULATOR_RETRY_REASON:-}" ] || problems="$problems retry reason '${SIMULATOR_RETRY_REASON:-}';"
    fi
    if [ -z "$problems" ]; then
        echo "ok   $description"
    else
        echo "FAIL $description:$problems"
        sed 's/^/     /' "$WORK/out.txt"
        FAILURES=$((FAILURES + 1))
    fi
}
expect_retry 0 1 no "retry run: tests that pass run once" pass
expect_retry 1 1 no "retry run: a real failure blocks with no retry" real
expect_retry 0 2 yes "retry run: a runner that never started restarts the simulator and passes on the second run" infra pass
expect_retry 1 2 yes "retry run: a runner that fails to start twice blocks" infra infra
expect_retry 1 2 yes "retry run: a real failure on the second run blocks" infra real
