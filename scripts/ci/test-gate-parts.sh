#!/bin/bash
# SPDX-License-Identifier: MIT OR Apache-2.0
# Copyright (c) 2026 dravr.ai
# ABOUTME: Self-test cases of the gate's parts and simulator: its choice, its port, the tiers and UI tests a part runs.
# ABOUTME: Sourced by test-checks.sh, which owns WORK, CASES, FAILURES, simctl_listing and PHONE; never run alone.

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

# The parts of the gate. CI runs each on a runner of its own, so a UI test class that no part
# selects would never run: the last UI part runs every class the others do not name, and a list
# that names a class no file declares is refused. The fixture declares the real lists' classes
# and one class that no list names.
expect_selection() {
    local want="$1" description="$2" part="$3" dir="$4" got status=0
    CASES=$((CASES + 1))
    got=$(ui_test_selection "$part" "$dir" T 2> "$WORK/out.txt" | tr '\n' ' ') || status=$?
    [ "$status" -eq 0 ] || got="refused$([ -s "$WORK/out.txt" ] || echo ' silently')"
    if [ "$got" = "$want" ]; then
        echo "ok   $description"
    else
        echo "FAIL $description (wanted '$want', got '$got'):"
        sed 's/^/     /' "$WORK/out.txt"
        FAILURES=$((FAILURES + 1))
    fi
}
ui_dir="$WORK/ui-tests"
mkdir -p "$ui_dir"
for class in $UI_SHARD_1 $UI_SHARD_2 $DARK_UI_TESTS UnlistedUITests; do
    printf 'final class %s: XCTestCase {}\n' "$class" > "$ui_dir/$class.swift"
done
expected_ui_3="-only-testing:T"
for class in $UI_SHARD_1 $UI_SHARD_2 $DARK_UI_TESTS; do
    expected_ui_3="$expected_ui_3 -skip-testing:T/$class"
done
expect_selection "-only-testing:T -skip-testing:T/$DARK_UI_TESTS " \
    "parts: a whole run selects every UI test but the dark pass" all "$ui_dir"
expect_selection "$(for class in $UI_SHARD_1; do printf -- '-only-testing:T/%s ' "$class"; done)" \
    "parts: ui-1 selects the classes of its list" ui-1 "$ui_dir"
expect_selection "$(for class in $UI_SHARD_2; do printf -- '-only-testing:T/%s ' "$class"; done)" \
    "parts: ui-2 selects the classes of its list" ui-2 "$ui_dir"
expect_selection "$expected_ui_3 " \
    "parts: ui-3 runs every class the other lists leave, a class in no list included" ui-3 "$ui_dir"
expect_selection refused "parts: a part that runs no UI test selects none" checks "$ui_dir"
# Every UI part the gate offers must select tests, or CI would start a runner that refuses its part.
for part in $GATE_PARTS; do
    case "$part" in
        all | checks) ;;
        *)
            CASES=$((CASES + 1))
            if ui_test_selection "$part" "$ui_dir" T > /dev/null 2> "$WORK/out.txt"; then
                echo "ok   parts: $part, a part GATE_PARTS names, selects its UI tests"
            else
                echo "FAIL parts: $part is in GATE_PARTS and selects no UI test:"
                sed 's/^/     /' "$WORK/out.txt"
                FAILURES=$((FAILURES + 1))
            fi
            ;;
    esac
done
expect_selection refused "parts: an unknown part is refused" ui-4 "$ui_dir"
# A part is named whole: a value naming two parts would match none of the tiers and pass having run
# almost nothing.
for value in checks ui-3 all "checks ui-1" "all checks" " checks" ui ""; do
    CASES=$((CASES + 1))
    case "$value" in
        checks | ui-3 | all) want=known ;;
        *) want=refused ;;
    esac
    got=refused
    gate_part_known "$value" && got=known
    if [ "$got" = "$want" ]; then
        echo "ok   parts: '$value' is $want"
    else
        echo "FAIL parts: '$value' is $got, wanted $want"
        FAILURES=$((FAILURES + 1))
    fi
done
rm "$ui_dir/${UI_SHARD_2##* }.swift"
expect_selection refused "parts: a listed class that no file declares is refused" ui-1 "$ui_dir"
printf 'final class %sHelper: XCTestCase {}\n' "${UI_SHARD_2##* }" > "$ui_dir/Helper.swift"
expect_selection refused "parts: a class whose name only starts with the listed one does not count" ui-1 "$ui_dir"
printf '// the class %s: once declared here\n' "${UI_SHARD_2##* }" > "$ui_dir/Comment.swift"
expect_selection refused "parts: a listed class named only in a comment does not count" ui-1 "$ui_dir"
printf 'final class %s: Sendable {}\n' "${UI_SHARD_2##* }" > "$ui_dir/${UI_SHARD_2##* }.swift"
expect_selection refused "parts: a listed class that is not an XCTestCase does not count" ui-1 "$ui_dir"
printf 'final class %s: XCTestCase {}\n' "${UI_SHARD_2##* }" > "$ui_dir/${UI_SHARD_2##* }.swift"
expect_selection "$(for class in $UI_SHARD_1; do printf -- '-only-testing:T/%s ' "$class"; done)" \
    "parts: the class declared again is selected again" ui-1 "$ui_dir"
saved_shard_1="$UI_SHARD_1"
UI_SHARD_1="$UI_SHARD_1 ${UI_SHARD_2%% *}"
expect_selection refused "parts: a class named in two lists is refused" ui-1 "$ui_dir"
UI_SHARD_1="$saved_shard_1 $DARK_UI_TESTS"
expect_selection refused "parts: the dark suite named in a light list is refused" ui-3 "$ui_dir"
UI_SHARD_1="$saved_shard_1"

# expect_part_runs <yes|no> <part> <piece>...
expect_part_runs() {
    local want="$1" part="$2" got=no
    shift 2
    CASES=$((CASES + 1))
    gate_part_runs "$part" "$@" && got=yes
    if [ "$got" = "$want" ]; then
        echo "ok   parts: $part runs $* ($want)"
    else
        echo "FAIL parts: $part runs $* (wanted $want, got $got)"
        FAILURES=$((FAILURES + 1))
    fi
}
expect_part_runs yes all checks
expect_part_runs yes all ui-3
expect_part_runs yes checks checks
expect_part_runs no checks ui
expect_part_runs yes checks checks ui
expect_part_runs no ui-1 checks
expect_part_runs yes ui-2 ui
expect_part_runs no ui-2 ui-3
expect_part_runs yes ui-3 ui-3

# The simulator a part runs on: the one DRAVR_GATE_SIMULATOR names when it is available, else the
# choice above.
# expect_gate_simulator <udid|none> <description> <DRAVR_GATE_SIMULATOR> <simctl JSON>
expect_gate_simulator() {
    local want="$1" description="$2" udid="$3" listing="$4" got
    CASES=$((CASES + 1))
    if got=$(printf '%s' "$listing" | gate_simulator "$udid" 2> "$WORK/out.txt"); then
        got=${got%%$'\t'*}
    else
        got="none$([ -s "$WORK/out.txt" ] || echo ' silently')"
    fi
    if [ "$got" = "$want" ]; then
        echo "ok   $description"
    else
        echo "FAIL $description (wanted '$want', got '$got')"
        FAILURES=$((FAILURES + 1))
    fi
}
expect_gate_simulator PHONE "simulator: with no UDID named, the choice above picks" "" "$(simctl_listing "$PHONE")"
expect_gate_simulator OLDER-PHONE "simulator: a named UDID wins over the newest runtime's iPhone" OLDER-PHONE \
    "$(simctl_listing "$PHONE")"
expect_gate_simulator none "simulator: a named UDID that is not listed is refused" ABSENT "$(simctl_listing "$PHONE")"
expect_gate_simulator none "simulator: a named UDID that is unavailable is refused" PHONE \
    "$(simctl_listing "$(printf '%s' "$PHONE" | sed 's/"isAvailable": true/"isAvailable": false/')")"

# What a test run's result bundle must report for its tests to count.
# expect_passed_count <count|refused> <description> <xcresult summary JSON>
expect_passed_count() {
    local want="$1" description="$2" summary="$3" got
    CASES=$((CASES + 1))
    if got=$(printf '%s' "$summary" | passed_test_count run 2> "$WORK/out.txt"); then
        :
    else
        got="refused$([ -s "$WORK/out.txt" ] || echo ' silently')"
    fi
    if [ "$got" = "$want" ]; then
        echo "ok   $description"
    else
        echo "FAIL $description (wanted '$want', got '$got')"
        FAILURES=$((FAILURES + 1))
    fi
}
expect_passed_count 12 "results: a passed run counts its tests" \
    '{"result": "Passed", "totalTestCount": 12, "passedTests": 12, "skippedTests": 0}'
expect_passed_count refused "results: a failed run is refused" \
    '{"result": "Failed", "totalTestCount": 12, "passedTests": 11, "skippedTests": 0}'
expect_passed_count refused "results: a run of no test is refused" \
    '{"result": "Passed", "totalTestCount": 0, "passedTests": 0, "skippedTests": 0}'
expect_passed_count refused "results: a passed run with a skipped test is refused" \
    '{"result": "Passed", "totalTestCount": 12, "passedTests": 11, "skippedTests": 1}'
expect_passed_count refused "results: a summary with no counts is refused" '{"result": "Passed"}'
expect_passed_count refused "results: output that is not JSON is refused" "xcresulttool: error"

# The push relay: with a stand-in simctl, a payload it takes is renamed .sent, one it refuses leaves
# .failed with its words once the limit has passed, one it refuses once goes on the next try, one it
# hangs on once is killed at the limit and goes on the next try, one it hangs on every time, deaf to
# TERM, is killed on each try and leaves .failed saying so, each is logged, and the relay stops by
# itself once the gate that started it is gone.
relay_dir="$WORK/relay"
relay_bin="$WORK/relay-bin"
mkdir -p "$relay_dir" "$relay_bin"
cat > "$relay_bin/xcrun" << 'STANDIN'
#!/bin/bash
# A stand-in for `xcrun --find simctl`: names the stand-in simctl beside it.
[ "$1" = --find ] && echo "$(dirname "$0")/simctl"
STANDIN
cat > "$relay_bin/simctl" << 'STANDIN'
#!/bin/bash
# A stand-in for `simctl push <udid> <bundle> <file>`: refuses a payload that says so, and hangs on
# one that says so, deaf to TERM (an ignored signal stays ignored across exec), so only KILL ends it.
if grep -q refuse "$4"; then echo "simctl refused it"; exit 1; fi
# Refuses a payload that says "once" the first time only, as a simulator not yet ready does.
if grep -q once "$4" && [ ! -e "$4.refused" ]; then : > "$4.refused"; echo "not ready"; exit 211; fi
# Hangs on a payload that says "stall" the first time only, as a simctl that hung on one push did.
if grep -q stall "$4" && [ ! -e "$4.stalled" ]; then : > "$4.stalled"; trap '' TERM; exec sleep 30; fi
if grep -q hang "$4"; then trap '' TERM; exec sleep 30; fi
STANDIN
chmod +x "$relay_bin/xcrun" "$relay_bin/simctl"
sleep 600 &
relay_gate=$!
echo '{"ok":true}' > "$relay_dir/taken.apns"
echo '{"refuse":true}' > "$relay_dir/refused.apns"
echo '{"once":true}' > "$relay_dir/retried.apns"
# hung sorts before taken, so taken.sent shows that the relay went on past a push that hung.
echo '{"hang":true}' > "$relay_dir/hung.apns"
echo '{"stall":true}' > "$relay_dir/stalled.apns"
PATH="$relay_bin:$PATH" "$SCRIPT_DIR/push-relay.sh" SIM "$relay_dir" ai.dravr.app "$relay_gate" "$WORK/relay.log" 3 2 \
    > "$WORK/relay.out" &
relay_pid=$!
for _ in $(seq 1 400); do
    [ -f "$relay_dir/taken.sent" ] && [ -f "$relay_dir/refused.failed" ] && [ -f "$relay_dir/hung.failed" ] \
        && [ -f "$relay_dir/retried.sent" ] && [ -f "$relay_dir/stalled.sent" ] && break
    sleep 0.1
done
CASES=$((CASES + 1))
if [ -f "$relay_dir/taken.sent" ] && [ ! -e "$relay_dir/taken.apns" ] && grep -q "simctl refused it" "$relay_dir/refused.failed" 2> /dev/null && [ ! -e "$relay_dir/refused.apns" ]; then
    echo "ok   relay: a delivered payload is .sent, a refused one leaves .failed with simctl's words"
else
    echo "FAIL relay: wanted taken.sent and refused.failed, found: $(ls "$relay_dir" | tr '\n' ' ')"
    FAILURES=$((FAILURES + 1))
fi
CASES=$((CASES + 1))
if [ -f "$relay_dir/retried.sent" ] && grep -q "retried: refused (exit 211), sending again: not ready" "$WORK/relay.log" \
    && grep -q "retried: sent on try 1" "$WORK/relay.log"; then
    echo "ok   relay: a push simctl refuses is sent again until it goes, and each refusal is logged"
else
    echo "FAIL relay: wanted retried.sent after one logged refusal, found: $(ls "$relay_dir" | tr '\n' ' ') / $(cat "$WORK/relay.log" 2> /dev/null)"
    FAILURES=$((FAILURES + 1))
fi
CASES=$((CASES + 1))
if grep -q "did not return within 3 s on any of 2 tries" "$relay_dir/hung.failed" 2> /dev/null \
    && [ ! -e "$relay_dir/hung.apns" ] && grep -q "taken: sent on try 1" "$WORK/relay.log" \
    && grep -q "refused: refused (exit 1)" "$WORK/relay.log" \
    && grep -q "hung: killed after 3 s on try 1 of 2, sending again" "$WORK/relay.log" \
    && grep -q "hung: killed after 3 s on every one of 2 tries" "$WORK/relay.log"; then
    echo "ok   relay: a push simctl hangs on every try is killed on each and fails saying so, and each is logged"
else
    echo "FAIL relay: wanted hung.failed naming the limit and a log line per push, found: $(ls "$relay_dir" | tr '\n' ' ') / $(cat "$WORK/relay.log" 2> /dev/null)"
    FAILURES=$((FAILURES + 1))
fi
CASES=$((CASES + 1))
if [ -f "$relay_dir/stalled.sent" ] && [ ! -e "$relay_dir/stalled.failed" ] \
    && grep -q "stalled: killed after 3 s on try 1 of 2, sending again" "$WORK/relay.log" \
    && grep -q "stalled: sent on try 2" "$WORK/relay.log" \
    && grep -q "^::warning::push relay: simctl hung on push stalled, killed after 3 s on try 1 of 2" "$WORK/relay.out"; then
    echo "ok   relay: a push simctl hangs on once is killed at the limit, warned of, and goes on the next try"
else
    echo "FAIL relay: wanted stalled.sent on try 2 after one logged kill, found: $(ls "$relay_dir" | tr '\n' ' ') / $(cat "$WORK/relay.log" 2> /dev/null)"
    FAILURES=$((FAILURES + 1))
fi
kill "$relay_gate" 2> /dev/null || true
wait "$relay_gate" 2> /dev/null || true # A killed sleep exits non-zero.
relay_stopped=no
for _ in $(seq 1 50); do
    kill -0 "$relay_pid" 2> /dev/null || { relay_stopped=yes; break; }
    sleep 0.1
done
CASES=$((CASES + 1))
if [ "$relay_stopped" = yes ]; then
    echo "ok   relay: it stops by itself once the gate that started it has exited"
else
    echo "FAIL relay: still running after its gate exited"
    kill "$relay_pid" 2> /dev/null
    FAILURES=$((FAILURES + 1))
fi
wait "$relay_pid" 2> /dev/null || true
