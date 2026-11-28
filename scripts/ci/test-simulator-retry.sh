#!/bin/bash
# SPDX-License-Identifier: MIT OR Apache-2.0
# Copyright (c) 2026 dravr.ai
# ABOUTME: Self-test cases of tier 8's retry: the decision, the bounded wait, and the run-and-retry orchestration.
# ABOUTME: Sourced by test-checks.sh, which owns WORK, CASES and FAILURES; never executed on its own.

# expect_infrastructure <retry|no-retry> <description> <summary json>
# The retry decision of tier 8: only a failure the simulator caused may be retried.
expect_infrastructure() {
    local want="$1" description="$2" summary="$3" got=no-retry
    CASES=$((CASES + 1))
    simulator_infrastructure_failure "$summary" > "$WORK/out.txt" 2>&1 && got=retry
    if [ "$got" = "$want" ]; then
        echo "ok   $description"
    else
        echo "FAIL $description (wanted $want, got $got):"
        sed 's/^/     /' "$WORK/out.txt"
        FAILURES=$((FAILURES + 1))
    fi
}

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

# The tier 8 retry decision. The failure texts are the hosted runner's, from red runs that passed
# on a rerun of the same commit.
LAUNCH_TIMEOUT='Failed to launch <XCUIApplicationImpl: 0x1 ai.dravr.app at Dravr.app> via Xcode: Timed out while launching application via Xcode.'
RUNNER_UNCONNECTED='Test crashed with signal term before establishing connection.'
RUNNER_UNPREPARED='Test crashed with signal term while preparing to run tests.'
ASSERTION_FAILURE='XCTAssertTrue failed - the wordmark is not shown'
failed_summary() {
    jq -n --args '{result: "Failed", totalTestCount: 227, passedTests: (227 - ($ARGS.positional | length)),
        failedTests: ($ARGS.positional | length), testFailures: [$ARGS.positional[] | {failureText: .}]}' "$@"
}
expect_infrastructure retry "retry: an app launch that timed out is the simulator's" "$(failed_summary "$LAUNCH_TIMEOUT")"
expect_infrastructure retry "retry: a test runner terminated before it connected is the simulator's" \
    "$(failed_summary "$RUNNER_UNCONNECTED")"
expect_infrastructure retry "retry: a test runner terminated while preparing is the simulator's" \
    "$(failed_summary "$RUNNER_UNPREPARED")"
expect_infrastructure no-retry "retry: a test runner that crashed on a trap is not retried" \
    "$(failed_summary 'Test crashed with signal trap.')"
expect_infrastructure no-retry "retry: an assertion failure is never retried" "$(failed_summary "$ASSERTION_FAILURE")"
expect_infrastructure no-retry "retry: a launch timeout beside an assertion failure is not retried" \
    "$(failed_summary "$LAUNCH_TIMEOUT" 'Expectation failed: (total → 0) > 0')"
expect_infrastructure no-retry "retry: a summary with no failure is not retried" "$(failed_summary)"
expect_infrastructure no-retry "retry: a failed run that counts no failed test is not retried, whatever its texts say" \
    "$(failed_summary "$LAUNCH_TIMEOUT" | jq -c '.failedTests = 0')"
expect_infrastructure no-retry "retry: a missing result bundle is not retried" ""
expect_infrastructure no-retry "retry: a summary that is not JSON is not retried" "Error: no such file"
expect_bounded 0 "bounded: a command that ends in time passes its status through" 5 true
expect_bounded 3 "bounded: a command that fails in time passes its failure through" 5 sh -c 'exit 3'
expect_bounded 124 "bounded: a command still running at the bound is stopped with 124" 1 sleep 30

# Stand-ins for the commands run_simulator_tests drives. They stand in because the real ones need a
# simulator, and the failures the retry answers cannot be produced on demand. STUB_OUTCOMES lists
# what each run of the tests ends in: pass, infra (the simulator's launch failure) or real (an
# assertion). A run writes a result bundle holding its outcome, which the summary reads back, the
# way xcresulttool reads what xcodebuild wrote.
stub_run() {
    local bundle="$1" outcome
    STUB_RUNS=$((STUB_RUNS + 1))
    outcome="${STUB_OUTCOMES[$((STUB_RUNS - 1))]:-pass}"
    mkdir -p "$bundle"
    printf '%s\n' "$outcome" > "$bundle/outcome"
    echo "attempt $STUB_RUNS: $outcome"
    [ "$outcome" = pass ]
}
stub_summary() {
    case "$(cat "$1/outcome")" in
        infra) failed_summary "$RUNNER_UNPREPARED" ;;
        real) failed_summary "$ASSERTION_FAILURE" ;;
        *) jq -n '{result: "Passed", totalTestCount: 227, passedTests: 227, failedTests: 0, testFailures: []}' ;;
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
        stub_run stub_summary stub_shutdown stub_boot > "$WORK/out.txt" 2>&1 || got=$?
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
        [ "${SIMULATOR_RETRY_REASON:-}" = "Test crashed with signal term while preparing to run tests" ] ||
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
expect_retry 0 2 yes "retry run: a launch failure restarts the simulator and passes on the second run" infra pass
expect_retry 1 2 yes "retry run: a second launch failure blocks" infra infra
expect_retry 1 2 yes "retry run: a real failure on the second run blocks" infra real
