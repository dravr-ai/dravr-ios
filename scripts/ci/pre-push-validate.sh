#!/bin/bash
# SPDX-License-Identifier: MIT OR Apache-2.0
# Copyright (c) 2026 dravr.ai
# ABOUTME: The one local gate, and the script CI runs: checks, lint, project generation, builds and tests.
# ABOUTME: Writes <git-dir>/validation-passed for HEAD only when every tier passed; .build/hooks/pre-push reads it.
#
# Tiers, in order (the cheap ones first):
#   0  toolchain: Swift 6.4+, xcodegen, swiftlint, ripgrep, jq, the .build submodule
#   1  check self-test, file headers, 500-line cap
#   2  limitation register gates (.build/vendor/llm-registre, registre.toml)
#   3  swift-format lint --strict, swiftlint --strict
#   4  xcodegen generate
#   5  swift test on the host for every package under Packages/
#   6  simulator builds of every target (Debug), and of the app in Release
#   7  simulator tests of the Dravr scheme (UI launch test + package tests on iOS)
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
rm -f "$MARKER_FILE"

DERIVED="$PROJECT_ROOT/.derived"
LOGS="$DERIVED/logs"
mkdir -p "$LOGS"

PROJECT=Dravr.xcodeproj
APP_SCHEME=Dravr
IOS_SCHEMES=(Dravr DravrWidgets DravrNotificationService DravrNotificationContent)
WATCH_SCHEME=DravrWatch
MIN_SWIFT_MAJOR=6
MIN_SWIFT_MINOR=4
# How much of a failed tool's log is replayed. The full log stays in .derived/logs/.
LOG_TAIL_LINES=60

fail() {
    echo ""
    echo "BLOCKED: $1"
    exit 1
}

tier() {
    echo ""
    echo "--- $1 ---"
}

# run_logged <log name> <command...>: runs the command with its output in a log file, and on
# failure replays the diagnostics and the tail of the log before blocking.
run_logged() {
    local name="$1" log="$LOGS/$1.log"
    shift
    if ! "$@" > "$log" 2>&1; then
        grep -E '(error|warning):' "$log" | sort -u | head -n "$LOG_TAIL_LINES" || true
        tail -n "$LOG_TAIL_LINES" "$log"
        fail "$name failed. Full log: $log"
    fi
}

xcb() {
    xcodebuild -project "$PROJECT" -derivedDataPath "$DERIVED/xcode" CODE_SIGNING_ALLOWED=NO -quiet "$@"
}

echo "Pre-push validation: $PROJECT_ROOT"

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
tier "Tier 1: file checks"
bash scripts/ci/test-checks.sh > "$LOGS/test-checks.log" 2>&1 || {
    cat "$LOGS/test-checks.log"
    fail "the header and size checks failed their own self-test."
}
tail -n 1 "$LOGS/test-checks.log"
bash scripts/ci/check-file-headers.sh "$PROJECT_ROOT" || fail "file headers are wrong."
bash scripts/ci/check-file-size.sh "$PROJECT_ROOT" || fail "a file is over the line cap."

# ---------------------------------------------------------------------------
tier "Tier 2: limitation register gates"
# stdin is closed because ripgrep handed an empty path list reads stdin and blocks.
.build/vendor/llm-registre/limitation-gates.sh < /dev/null || fail "the limitation register gates failed."

# ---------------------------------------------------------------------------
tier "Tier 3: format and lint"
# The same file list the header and size checks use, so no Swift file escapes the formatter.
SWIFT_FILES=()
while IFS= read -r file; do
    SWIFT_FILES+=("$file")
done < <(swift_files "$PROJECT_ROOT")
[ "${#SWIFT_FILES[@]}" -gt 0 ] || fail "no Swift file to format-check."
run_logged swift-format xcrun swift-format lint --strict --parallel --configuration .swift-format "${SWIFT_FILES[@]}"
echo "swift-format OK: ${#SWIFT_FILES[@]} files"
run_logged swiftlint swiftlint lint --strict --quiet
LINTED=$(swiftlint lint --strict 2>&1 | sed -n 's/.*Found 0 violations, 0 serious in \([0-9][0-9]*\) files.*/\1/p')
[ "${LINTED:-0}" -gt 0 ] || fail "swiftlint reported no file linted, so nothing was verified."
echo "SwiftLint OK: $LINTED files"

# ---------------------------------------------------------------------------
tier "Tier 4: xcodegen generate"
run_logged xcodegen xcodegen generate --spec project.yml
[ -f "$PROJECT/project.pbxproj" ] || fail "xcodegen did not produce $PROJECT."
echo "Project generated"

# ---------------------------------------------------------------------------
tier "Tier 5: package tests on the host (swift test)"
HOST_TESTS=0
PACKAGES=0
for manifest in Packages/*/Package.swift; do
    [ -f "$manifest" ] || fail "no package found under Packages/."
    package_dir=$(dirname "$manifest")
    package=$(basename "$package_dir")
    PACKAGES=$((PACKAGES + 1))
    run_logged "swift-test-$package" swift test --package-path "$package_dir" \
        --scratch-path "$DERIVED/spm/$package" --disable-xctest
    # swift test exits 0 when a package has no test at all, so the count is read from the summary.
    count=$(sed -n 's/.*Test run with \([0-9][0-9]*\) tests\{0,1\} in [0-9][0-9]* suites\{0,1\} passed.*/\1/p' \
        "$LOGS/swift-test-$package.log" | tail -n 1)
    [ "${count:-0}" -gt 0 ] || fail "$package ran no test on the host, so nothing was verified. Log: $LOGS/swift-test-$package.log"
    echo "$package: $count tests passed"
    HOST_TESTS=$((HOST_TESTS + count))
done
[ "$PACKAGES" -gt 0 ] || fail "no package found under Packages/."

# ---------------------------------------------------------------------------
tier "Tier 6: simulator builds (unsigned)"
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

# Every embedded product must be inside the app that was just built.
APP="$DERIVED/xcode/Build/Products/Debug-iphonesimulator/Dravr.app"
for product in PlugIns/DravrWidgets.appex PlugIns/DravrNotificationService.appex \
    PlugIns/DravrNotificationContent.appex Watch/DravrWatch.app; do
    [ -d "$APP/$product" ] || fail "$product is not embedded in Dravr.app."
done
echo "Dravr.app embeds the three extensions and the watch app"

# ---------------------------------------------------------------------------
tier "Tier 7: simulator tests"
# The newest installed iOS runtime's first iPhone. Nothing is created or downloaded.
SIMULATOR=$(xcrun simctl list devices available -j | jq -r '
    [ .devices | to_entries[]
      | select(.key | contains("SimRuntime.iOS-"))
      | { runtime: (.key | sub(".*SimRuntime.iOS-"; "") | split("-") | map(tonumber)),
          device: (.value[] | select(.name | startswith("iPhone"))) } ]
    | sort_by(.runtime) | last | .device.udid // empty')
[ -n "$SIMULATOR" ] || fail "no iPhone simulator is available. Install an iOS simulator runtime in Xcode."
RESULT_BUNDLE="$DERIVED/test.xcresult"
rm -rf "$RESULT_BUNDLE"
run_logged "test-$APP_SCHEME" xcb test -scheme "$APP_SCHEME" -configuration Debug \
    -destination "platform=iOS Simulator,id=$SIMULATOR" -resultBundlePath "$RESULT_BUNDLE"
SUMMARY=$(xcrun xcresulttool get test-results summary --path "$RESULT_BUNDLE") ||
    fail "could not read the test results in $RESULT_BUNDLE."
SIM_RESULT=$(printf '%s' "$SUMMARY" | jq -r '.result')
SIM_TOTAL=$(printf '%s' "$SUMMARY" | jq -r '.totalTestCount')
SIM_PASSED=$(printf '%s' "$SUMMARY" | jq -r '.passedTests')
SIM_SKIPPED=$(printf '%s' "$SUMMARY" | jq -r '.skippedTests')
case "$SIM_TOTAL$SIM_PASSED$SIM_SKIPPED" in
    *[!0-9]* | "") fail "the test summary holds no test counts: $SUMMARY" ;;
esac
[ "$SIM_RESULT" = "Passed" ] || fail "simulator tests did not pass (result: $SIM_RESULT)."
[ "$SIM_TOTAL" -gt 0 ] || fail "the simulator ran no test, so nothing was verified."
[ "$SIM_PASSED" -eq "$SIM_TOTAL" ] || fail "only $SIM_PASSED of $SIM_TOTAL simulator tests passed ($SIM_SKIPPED skipped)."
echo "Simulator tests OK: $SIM_PASSED of $SIM_TOTAL passed"

# ---------------------------------------------------------------------------
echo ""
echo "Tests: $HOST_TESTS on the host (swift test) + $SIM_PASSED on the iOS simulator, all passed"
if ! HEAD_SHA=$(git rev-parse --verify -q HEAD); then
    echo "All validation passed. No commit exists yet, so no marker was written; commit, then run this again before pushing."
    exit 0
fi
if [ -n "$(git status --porcelain)" ]; then
    echo "All validation passed, but the working tree differs from HEAD, so no marker was written."
    echo "Commit, then run this again before pushing: the marker vouches for a commit, not for uncommitted files."
    exit 0
fi
echo "$(date +%s) $HEAD_SHA" > "$MARKER_FILE"
echo "All validation passed. Marker: $MARKER_FILE (commit ${HEAD_SHA:0:12}, valid 15 minutes)"
