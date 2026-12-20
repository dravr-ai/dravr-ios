#!/bin/bash
# SPDX-License-Identifier: MIT OR Apache-2.0
# Copyright (c) 2026 dravr.ai
# ABOUTME: The one local gate, and the script CI runs: checks, lint, project generation, builds and tests.
# ABOUTME: Writes <git-dir>/validation-passed only for the commit it validated; .build/hooks/pre-push reads it.
#
# Tiers, in order (the cheap ones first):
#   0  toolchain: Swift 6.4+, xcodegen, swiftlint, ripgrep, jq, the .build submodule
#   1  check self-test (drift checks included), file headers, 500-line cap, no inline lint/format suppression
#   2  limitation register gates (.build/vendor/llm-registre, registre.toml) over every source directory
#   3  swift-format lint --strict, swiftlint --strict, both over the one list of Swift files
#   4  xcodegen generate
#   5  generators: swift test for every package under Tools/, then the committed design tokens and
#      strings compared with what the generators write
#   6  the one Mac-only package suite (DravrAPI's Keychain suite, swift test); the live-server suite
#      is compiled
#   7  simulator builds of every target (Debug), and of the app in Release; what each bundle must embed;
#      the live suite compiled, never run
#   8  simulator tests of the Dravr scheme on a simulator booted and settled first: the package test
#      bundles on iOS, then the UI tests in their own run; each run is retried once, and only when a
#      test runner failed to start before any test case of its bundle ran. The test build talks to
#      the UI tests' scripted server (SCRIPTED_SERVER_URL), never to the local Pierre server
#
# DRAVR_GATE_PART runs one part (GATE_PARTS in lib.sh), as CI does on a runner each: `checks` is tiers
# 0 to 7 and tier 8's package tests; `ui-1` to `ui-3` are tiers 0, 4 and their share of the UI tests,
# `ui-3`'s with the dark pass. Unset, it runs `checks`: the UI tests run in CI, never twice.
# `checks` and `all` (every tier, the UI tests included) write the marker; a UI part does not.
#
# Nothing is signed: every xcodebuild call passes CODE_SIGNING_ALLOWED=NO. Build output goes to
# the git-ignored .derived/ directory. No simulator runtime is downloaded: the watch app is built
# with -sdk watchsimulator and never launched.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(git -C "$SCRIPT_DIR" rev-parse --show-toplevel)"
cd "$PROJECT_ROOT"
# shellcheck source=scripts/ci/lib.sh
. "$SCRIPT_DIR/lib.sh"

MARKER_FILE="$(git rev-parse --absolute-git-dir)/validation-passed"
rm -f "$MARKER_FILE" # Every run withdraws it, a refused part included, so none leaves an earlier pass standing.
GATE_PART="${DRAVR_GATE_PART:-checks}"
gate_part_known "$GATE_PART" || {
    echo "BLOCKED: DRAVR_GATE_PART=$GATE_PART is not a part of the gate. The parts: $GATE_PARTS"
    exit 1
}
# DRAVR_ACCESSIBILITY_REPORT=YES builds the UI tests to run every accessibility audit type and attach
# the findings of the types that do not gate (UITests/AccessibilityAudit.swift). Unset or NO, only the
# gating types run: they are the only ones that can fail a test.
ACCESSIBILITY_REPORT="${DRAVR_ACCESSIBILITY_REPORT:-NO}"
case "$ACCESSIBILITY_REPORT" in
    YES | NO) ;;
    *)
        echo "BLOCKED: DRAVR_ACCESSIBILITY_REPORT=$ACCESSIBILITY_REPORT is neither YES nor NO."
        exit 1
        ;;
esac
# What each tier passed, for the summary; a part leaves the tiers it does not run at zero.
TOOL_TESTS=0
HOST_TESTS=0
SIM_PASSED=0
SIM_RETRIES=0
# What this run validates is the tree as it is now. The marker is decided against these two at the
# end, so a commit or an edit made while the tiers run never inherits their verdict.
START_HEAD=$(head_commit "$PROJECT_ROOT")
START_STATUS=$(git status --porcelain)

DERIVED="$PROJECT_ROOT/.derived"
LOGS="$DERIVED/logs"
mkdir -p "$LOGS"
# When this run started, for the simulator host crash reports a tier 8 retry names.
GATE_STARTED="$DERIVED/gate-started"
touch "$GATE_STARTED"

PROJECT=Dravr.xcodeproj
APP_SCHEME=Dravr
IOS_SCHEMES=(Dravr DravrWidgets DravrNotificationService DravrNotificationContent)
WATCH_SCHEME=DravrWatch
LIVE_SCHEME=DravrLive
MIN_SWIFT_MAJOR=6
MIN_SWIFT_MINOR=4
# How much of a failed tool's log is replayed. The full log stays in .derived/logs/.
LOG_TAIL_LINES=60
# How long a simulator may take to boot and settle, and to shut down before a retry. A cold boot on
# the hosted runner took up to 170 s inside xcodebuild; the bound only stops a hung boot.
SIMULATOR_BOOT_SECONDS=600
SIMULATOR_SHUTDOWN_SECONDS=120

fail() {
    echo ""
    echo "BLOCKED: $1"
    exit 1
}

tier() {
    echo ""
    echo "--- $1 ---"
}

# replay_and_fail <log name>: replays the diagnostics and the tail of a failed tool's log, then blocks.
replay_and_fail() {
    local name="$1" log="$LOGS/$1.log"
    grep -E '(error|warning):' "$log" | sort -u | head -n "$LOG_TAIL_LINES" || true
    tail -n "$LOG_TAIL_LINES" "$log"
    fail "$name failed. Full log: $log"
}

# run_logged <log name> <command...>: runs the command with its output in a log file, and on
# failure replays the diagnostics and the tail of the log before blocking.
run_logged() {
    local name="$1"
    shift
    "$@" > "$LOGS/$name.log" 2>&1 || replay_and_fail "$name"
}

# boot_simulator <udid>: boots the simulator when it is not booted yet and waits until it has
# finished booting, bounded by SIMULATOR_BOOT_SECONDS. xcodebuild boots a shut-down simulator by
# itself, but starts launching the test runner before the boot has settled. A settled boot does not
# stop the hosted runner's simulator host from crashing mid-run (README, "Troubleshooting"); the
# retry in run_simulator_tests (lib.sh) answers that.
boot_simulator() {
    local udid="$1" started=$SECONDS status=0 log="$LOGS/simulator-boot.log"
    run_bounded "$SIMULATOR_BOOT_SECONDS" xcrun simctl bootstatus "$udid" -b > "$log" 2>&1 || status=$?
    if [ "$status" -ne 0 ]; then
        tail -n "$LOG_TAIL_LINES" "$log"
        fail "the simulator $udid did not finish booting (status $status; 124 is the ${SIMULATOR_BOOT_SECONDS} s bound). Log: $log"
    fi
    echo "Simulator booted and settled in $((SECONDS - started)) s"
}

# host_tests <package directory> [swift test argument...]: runs the package's tests on the Mac and
# sets HOST_TEST_COUNT to how many passed. swift test exits 0 when a package has no test at all, or
# none its filter names, so the count is read from the summary and zero blocks.
host_tests() {
    local package_dir="$1" package
    shift
    package=$(basename "$package_dir")
    run_logged "swift-test-$package" swift test --package-path "$package_dir" \
        --scratch-path "$DERIVED/spm/$package" --disable-xctest "$@"
    HOST_TEST_COUNT=$(sed -n 's/.*Test run with \([0-9][0-9]*\) tests\{0,1\} in [0-9][0-9]* suites\{0,1\} passed.*/\1/p' \
        "$LOGS/swift-test-$package.log" | tail -n 1)
    [ "${HOST_TEST_COUNT:-0}" -gt 0 ] ||
        fail "$package ran no test on the host, so nothing was verified. Log: $LOGS/swift-test-$package.log"
    echo "$package: $HOST_TEST_COUNT tests passed"
}

xcb() {
    xcodebuild -project "$PROJECT" -derivedDataPath "$DERIVED/xcode" CODE_SIGNING_ALLOWED=NO -quiet "$@"
}

echo "Pre-push validation: $PROJECT_ROOT (part: $GATE_PART)"

# ---------------------------------------------------------------------------
tier "Tier 0: toolchain"
for tool in xcodegen swiftlint rg jq xcodebuild xcrun swift; do
    command -v "$tool" > /dev/null || fail "$tool is not installed. See README.md, Setup."
done
[ -x .build/vendor/llm-registre/limitation-gates.sh ] ||
    fail ".build is not checked out. Run: git submodule update --init --recursive"
xcrun --find swift-format > /dev/null || fail "swift-format is missing from the selected Xcode toolchain."
SWIFT_VERSION=$(swift --version 2>&1 | sed -n 's/.*Swift version \([0-9][0-9]*\)\.\([0-9][0-9]*\).*/\1 \2/p' | head -n 1)
read -r SWIFT_MAJOR SWIFT_MINOR <<< "$SWIFT_VERSION"
[ -n "${SWIFT_MAJOR:-}" ] && [ -n "${SWIFT_MINOR:-}" ] || fail "could not read the Swift version from 'swift --version'."
if [ "$SWIFT_MAJOR" -lt "$MIN_SWIFT_MAJOR" ] ||
    { [ "$SWIFT_MAJOR" -eq "$MIN_SWIFT_MAJOR" ] && [ "$SWIFT_MINOR" -lt "$MIN_SWIFT_MINOR" ]; }; then
    fail "Swift $SWIFT_MAJOR.$SWIFT_MINOR is older than $MIN_SWIFT_MAJOR.$MIN_SWIFT_MINOR, which the packages require. Select Xcode 27.2 or later."
fi
echo "Toolchain OK: Swift $SWIFT_MAJOR.$SWIFT_MINOR, $(xcodebuild -version | tr '\n' ' ')"

# ---------------------------------------------------------------------------
if gate_part_runs "$GATE_PART" checks; then
    tier "Tier 1: file checks"
    bash scripts/ci/test-checks.sh > "$LOGS/test-checks.log" 2>&1 || {
        cat "$LOGS/test-checks.log"
        fail "the header and size checks failed their own self-test."
    }
    tail -n 1 "$LOGS/test-checks.log"
    bash scripts/ci/check-file-headers.sh "$PROJECT_ROOT" || fail "file headers are wrong."
    bash scripts/ci/check-file-size.sh "$PROJECT_ROOT" || fail "a file is over the line cap."
    bash scripts/ci/check-suppressions.sh "$PROJECT_ROOT" || fail "a lint or format rule is switched off inline."
    # The one list of Swift files: the checks above read it, and so do the register scope check,
    # swift-format and SwiftLint below, so no file is seen by one tool and missed by another.
    SWIFT_FILES=()
    while IFS= read -r file; do
        SWIFT_FILES+=("$file")
    done < <(swift_files "$PROJECT_ROOT")
    [ "${#SWIFT_FILES[@]}" -gt 0 ] || fail "no Swift file to check."

    # ---------------------------------------------------------------------------
    tier "Tier 2: limitation register gates"
    # The gates scan only the directories registre.toml lists, so a source directory missing from that
    # list would ship unscanned. Every top-level directory holding a Swift file must be listed.
    SCAN_DIRS=$(sed -n 's/^scan_dirs *= *"\(.*\)" *$/\1/p' registre.toml)
    [ -n "$SCAN_DIRS" ] || fail "registre.toml declares no scan_dirs."
    UNSCANNED=""
    while IFS= read -r dir; do
        case ",$SCAN_DIRS," in
            *",$dir,"*) ;;
            *) UNSCANNED="$UNSCANNED $dir" ;;
        esac
    done < <(printf '%s\n' "${SWIFT_FILES[@]}" | top_level_dirs)
    [ -z "$UNSCANNED" ] || fail "Swift sources outside the limitation register's scope:$UNSCANNED. Add them to scan_dirs in registre.toml."
    # stdin is closed because ripgrep handed an empty path list reads stdin and blocks.
    .build/vendor/llm-registre/limitation-gates.sh < /dev/null || fail "the limitation register gates failed."

    # ---------------------------------------------------------------------------
    tier "Tier 3: format and lint"
    run_logged swift-format xcrun swift-format lint --strict --parallel --configuration .swift-format "${SWIFT_FILES[@]}"
    echo "swift-format OK: ${#SWIFT_FILES[@]} files"
    # SwiftLint is handed the same list, and must report having linted every file in it: a file it
    # skipped (an exclusion, a path it could not read) would otherwise pass with no rule applied.
    run_logged swiftlint swiftlint lint --strict "${SWIFT_FILES[@]}"
    LINTED=$(sed -n 's/.*Found 0 violations, 0 serious in \([0-9][0-9]*\) files\{0,1\}.*/\1/p' "$LOGS/swiftlint.log" | tail -n 1)
    [ "${LINTED:-0}" -eq "${#SWIFT_FILES[@]}" ] ||
        fail "swiftlint linted ${LINTED:-0} of ${#SWIFT_FILES[@]} Swift files, so some were not verified. Log: $LOGS/swiftlint.log"
    echo "SwiftLint OK: $LINTED files"
fi

# ---------------------------------------------------------------------------
tier "Tier 4: xcodegen generate"
run_logged xcodegen xcodegen generate --spec project.yml
[ -f "$PROJECT/project.pbxproj" ] || fail "xcodegen did not produce $PROJECT."
echo "Project generated"

# ---------------------------------------------------------------------------
if gate_part_runs "$GATE_PART" checks; then
    tier "Tier 5: generators and generated sources"
    # A generator is trusted only after its own tests, and the files it wrote are trusted only when a
    # fresh run writes the same bytes: a stale or hand-edited colour or sentence reads like a real one.
    TOOLS=0
    for manifest in Tools/*/Package.swift; do
        [ -f "$manifest" ] || fail "no generator found under Tools/."
        TOOLS=$((TOOLS + 1))
        host_tests "$(dirname "$manifest")"
        TOOL_TESTS=$((TOOL_TESTS + HOST_TEST_COUNT))
    done
    [ "$TOOLS" -gt 0 ] || fail "no generator found under Tools/."
    bash scripts/ci/check-generated-tokens.sh "$PROJECT_ROOT" || fail "the generated design tokens are stale."
    bash scripts/ci/check-generated-strings.sh "$PROJECT_ROOT" || fail "the generated strings are stale."

    # ---------------------------------------------------------------------------
    tier "Tier 6: the Mac-only package suite (swift test)"
    # Every package's tests run once, in tier 8 on the simulator: the platform the app ships on, where
    # the render tests only iOS has run too. The Keychain suite alone runs here, on the Mac's keychain:
    # a package test bundle on the simulator has no host app to give it one (KeychainStoreTests.swift).
    host_tests Packages/DravrAPI --filter "$MAC_ONLY_SUITE"
    HOST_TESTS=$HOST_TEST_COUNT
    # DravrAPI's live-server suite is a target only when DRAVR_LIVE_BASE_URL is set, and its chat turn
    # test is compiled in only with DRAVR_LIVE_STREAM=1, so no test run compiles either. Both are built
    # here, and nothing in them runs, so neither can stop compiling unseen.
    run_logged swift-build-DravrAPI-live env DRAVR_LIVE_BASE_URL=build-only DRAVR_LIVE_STREAM=1 swift build --build-tests \
        --package-path Packages/DravrAPI --scratch-path "$DERIVED/spm/DravrAPI-live"
    echo "DravrAPI: live-server suite compiles, chat turn test included (run it with DRAVR_LIVE_BASE_URL, see README)"

    # ---------------------------------------------------------------------------
    tier "Tier 7: simulator builds (unsigned)"
    for scheme in "${IOS_SCHEMES[@]}"; do
        run_logged "build-$scheme" xcb build -scheme "$scheme" -configuration Debug \
            -destination 'generic/platform=iOS Simulator'
        echo "$scheme: Debug build OK (iOS Simulator)"
    done
    run_logged "build-$WATCH_SCHEME" xcb build -scheme "$WATCH_SCHEME" -configuration Debug -sdk watchsimulator
    echo "$WATCH_SCHEME: Debug build OK (watchOS Simulator)"
    run_logged "build-$APP_SCHEME-release" xcb build -scheme "$APP_SCHEME" -configuration Release \
        -destination 'generic/platform=iOS Simulator'
    echo "$APP_SCHEME: Release build OK (iOS Simulator)"
    # The live suite runs only against a real stack (scripts/e2e/live.sh, never this gate). It is built
    # here, and nothing in it runs, so it cannot stop compiling unseen.
    run_logged "build-$LIVE_SCHEME" xcb build-for-testing -scheme "$LIVE_SCHEME" -configuration Debug \
        -destination 'generic/platform=iOS Simulator'
    echo "$LIVE_SCHEME: the live suite compiles (run it with scripts/e2e/live.sh, see README)"

    # Every embedded product must be inside the app that was just built.
    APP="$DERIVED/xcode/Build/Products/Debug-iphonesimulator/Dravr.app"
    for product in PlugIns/DravrWidgets.appex PlugIns/DravrNotificationService.appex \
        PlugIns/DravrNotificationContent.appex Watch/DravrWatch.app; do
        [ -d "$APP/$product" ] || fail "$product is not embedded in Dravr.app."
    done
    echo "Dravr.app embeds the three extensions and the watch app"
    [ -f "$APP/PrivacyInfo.xcprivacy" ] || fail "PrivacyInfo.xcprivacy is not in Dravr.app."
    # A bundle inherits no resource from the app that embeds it: each one that draws the wordmark
    # carries its own copy of the generated colours and of the brand face. A bundle is checked only for
    # what its code draws with, so the list grows with the first call, never ahead of it.
    for bundle in "" PlugIns/DravrWidgets.appex/ Watch/DravrWatch.app/; do
        for resource in DravrDesign_DravrDesign.bundle/Assets.car \
            DravrDesign_DravrDesign.bundle/SchibstedGrotesk-SemiBold.ttf; do
            [ -f "$APP/$bundle$resource" ] || fail "$resource is not in Dravr.app/$bundle, so that bundle draws without it."
        done
    done
    echo "Dravr.app carries its privacy manifest; every bundle that draws the wordmark carries the tokens and the brand face"
fi

# ---------------------------------------------------------------------------
if gate_part_runs "$GATE_PART" checks ui; then
    tier "Tier 8: simulator tests"
    UI_TEST_TARGET=DravrUITests
    # The part's UI tests, chosen before any boot, so a list naming a renamed class fails at once.
    UI_SELECTION=()
    if gate_part_runs "$GATE_PART" ui; then
        SELECTION=$(ui_test_selection "$GATE_PART" UITests "$UI_TEST_TARGET") ||
            fail "the UI tests of part $GATE_PART could not be selected."
        while IFS= read -r argument; do
            UI_SELECTION+=("$argument")
        done <<< "$SELECTION"
    fi
    # An installed iPhone simulator on the newest iOS runtime. Nothing is created or downloaded.
    SIMCTL_LIST=$(xcrun simctl list -j) || fail "xcrun simctl could not list the simulators."
    PICKED=$(printf '%s' "$SIMCTL_LIST" | gate_simulator "${DRAVR_GATE_SIMULATOR:-}") ||
        fail "no simulator can run the tests; the reason is above."
    IFS=$'\t' read -r SIMULATOR SIMULATOR_NAME SIMULATOR_RUNTIME <<< "$PICKED"
    echo "Simulator: $SIMULATOR_NAME on $SIMULATOR_RUNTIME ($SIMULATOR)"
    # The end-to-end tests sign in against a server they run themselves (UITests/ScriptedServer.swift),
    # listening where the app is built to call. Port 8081 is the local Pierre server's, so the test
    # build is pointed at a free loopback port of its own; the UI test bundle reads the same setting
    # from its Info.plist. The port starts from this run's process id, so two gates on one Mac start
    # apart. Both test runs build with it, so the second reuses the first one's build.
    UI_TEST_PORT=$(free_loopback_port $((20000 + $$ % 10000))) || fail "no free loopback port for the UI tests."
    SCRIPTED_SERVER_URL="http://127.0.0.1:$UI_TEST_PORT"
    echo "UI tests' scripted server: $SCRIPTED_SERVER_URL"
    # The push tests' relay (start_push_relay, lib.sh): its directory goes into the UI test bundle's
    # Info.plist, so every test run builds with it, as with the scripted server's address.
    start_push_relay "$SIMULATOR" || fail "no directory for the push relay."
    boot_simulator "$SIMULATOR"
    # The package test bundles and the UI tests run in two xcodebuild invocations, the UI tests last.
    # Every runner that failed to start on the hosted runner was the UI test runner, beside 249 to 308
    # package tests that had passed (README, "Troubleshooting"): apart, its retry runs the UI tests
    # alone, and a runner that cannot start never stands in the way of the package tests' verdict.
    # One test run on the simulator, built to call the scripted server and to push through the relay.
    simulator_test() {
        xcb test -scheme "$APP_SCHEME" -configuration Debug -destination "platform=iOS Simulator,id=$SIMULATOR" \
            DRAVR_API_BASE_URL="$SCRIPTED_SERVER_URL" DRAVR_PUSH_RELAY_DIR="$PUSH_RELAY_DIR" \
            DRAVR_ACCESSIBILITY_REPORT="$ACCESSIBILITY_REPORT" "$@"
    }
    package_tests() { simulator_test -skip-testing:"$UI_TEST_TARGET" -resultBundlePath "$1"; }
    # The appearance suite (DARK_UI_TESTS, lib.sh) runs on its own with the simulator set to dark:
    # XCUIDevice.appearance leaves the iOS 27 runtime's appearance as it is, and simctl sets it for the
    # whole device. Every other UI test runs in light, the share of them this part runs
    # (ui_test_selection, lib.sh). The run sets dark before each attempt (a retry reboots the
    # simulator) and sets light again after it.
    # The app is removed before the UI tests, so the system's notification prompt is due in every
    # run and the first test that turns a check-in on meets it (UITests/NotificationPermission.swift).
    ui_tests() {
        xcrun simctl uninstall "$SIMULATOR" ai.dravr.app || return 1
        simulator_test "${UI_SELECTION[@]}" -resultBundlePath "$1"
    }
    dark_ui_tests() {
        local status=0
        xcrun simctl ui "$SIMULATOR" appearance dark || return 1
        simulator_test -only-testing:"$UI_TEST_TARGET/$DARK_UI_TESTS" -resultBundlePath "$1" || status=$?
        xcrun simctl ui "$SIMULATOR" appearance light || status=1
        return "$status"
    }
    test_tree() { xcrun xcresulttool get test-results tests --path "$1"; }
    simulator_shutdown() { run_bounded "$SIMULATOR_SHUTDOWN_SECONDS" xcrun simctl shutdown "$SIMULATOR"; }
    simulator_boot() { boot_simulator "$SIMULATOR"; }
    # simulator_log <since> <name>: the simulator's own log since <since> (local time), for what a
    # result bundle cannot show: a push simctl hung on, a launch, an exit or a backgrounding the tests
    # never heard of (runningboardd tracks the app's process, testmanagerd tells the tests).
    simulator_log() {
        run_bounded 300 xcrun simctl spawn "$SIMULATOR" log show --style compact --start "$1" --predicate \
            'process IN {"apsd", "SpringBoard", "usernotificationsd", "runningboardd", "testmanagerd", "Dravr"} OR subsystem CONTAINS "usernotifications"' \
            > "$LOGS/simulator-system-$2.log" 2>&1 ||
            echo "The simulator's log could not be read; what it said: $LOGS/simulator-system-$2.log"
    }
    # simulator_run <name> <run command>: one test run and its one retry (run_simulator_tests and
    # simulator_infrastructure_failure in lib.sh), then the counts its result bundle reports, which
    # must show a passed run of at least one test. Adds the passed tests to SIM_PASSED.
    simulator_run() {
        local name="$1" run="$2" bundle="$DERIVED/test-$1.xcresult" summary passed retried started
        started=$(date '+%Y-%m-%d %H:%M:%S')
        run_simulator_tests "$LOGS/test-$name.log" "$bundle" "$HOME/Library/Logs/DiagnosticReports" \
            "$GATE_STARTED" "$run" test_tree simulator_shutdown simulator_boot || {
            simulator_log "$started" "$name"
            replay_and_fail "test-$name"
        }
        retried="${SIMULATOR_RETRY_REASON:+ after one retry for a test runner that failed to start}"
        [ -z "$SIMULATOR_RETRY_REASON" ] || SIM_RETRIES=$((SIM_RETRIES + 1))
        summary=$(xcrun xcresulttool get test-results summary --path "$bundle") ||
            fail "could not read the test results in $bundle."
        passed=$(printf '%s' "$summary" | passed_test_count "$name") || fail "the $name simulator tests did not all pass."
        SIM_PASSED=$((SIM_PASSED + passed))
        echo "Simulator tests OK ($name): all $passed passed$retried"
    }
    if gate_part_runs "$GATE_PART" checks; then
        simulator_run packages package_tests
    fi
    if gate_part_runs "$GATE_PART" ui; then
        simulator_run ui ui_tests
    fi
    if gate_part_runs "$GATE_PART" ui-3; then
        simulator_run ui-dark dark_ui_tests
    fi
fi
SIM_RETRIED=""
[ "$SIM_RETRIES" -eq 0 ] || SIM_RETRIED=" after $SIM_RETRIES retried run(s) for a test runner that failed to start"

# ---------------------------------------------------------------------------
echo ""
TESTS="$TOOL_TESTS generator + $HOST_TESTS Mac-only package tests (swift test) + $SIM_PASSED on the iOS simulator"
gate_part_runs "$GATE_PART" checks || TESTS="$SIM_PASSED on the iOS simulator (part $GATE_PART runs no host tests)"
echo "Tests: $TESTS, all passed$SIM_RETRIED"
if [ "$GATE_PART" != all ] && [ "$GATE_PART" != checks ]; then
    echo "Part $GATE_PART of the gate passed. Only checks or all writes the marker, so none was written."
    exit 0
fi
DECISION=$(marker_decision "$PROJECT_ROOT" "$START_HEAD" "$START_STATUS") || fail "could not decide whether to write the marker."
case "$DECISION" in
    write)
        echo "$(date +%s) $START_HEAD" > "$MARKER_FILE"
        echo "All validation passed. Marker: $MARKER_FILE (commit ${START_HEAD:0:12}, valid 15 minutes)"
        ;;
    no-commit)
        echo "All validation passed. No commit exists yet, so no marker was written; commit, then run this again before pushing."
        ;;
    dirty)
        echo "All validation passed, but the working tree differs from HEAD, so no marker was written."
        echo "Commit, then run this again before pushing: the marker vouches for a commit, not for uncommitted files."
        ;;
    moved)
        fail "HEAD or the working tree changed while the gate ran (started on ${START_HEAD:0:12}), so what passed is not what is checked out. No marker was written; run the gate again and leave the tree alone until it ends."
        ;;
    *)
        fail "unknown marker decision: $DECISION"
        ;;
esac
