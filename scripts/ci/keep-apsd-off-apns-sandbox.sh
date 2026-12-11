#!/bin/bash
# SPDX-License-Identifier: MIT OR Apache-2.0
# Copyright (c) 2026 dravr.ai
# ABOUTME: Points the APNs sandbox's courier hosts at 0.0.0.0 in a CI runner's /etc/hosts, before a simulator boots.
# ABOUTME: ci.yml and live.yml run it on the hosted macOS runner; a local gate never does.
#
# Usage: keep-apsd-off-apns-sandbox.sh
#   Needs passwordless sudo, as a hosted runner has. Fails when a courier host does not resolve to
#   0.0.0.0 afterwards, so a runner that ignores /etc/hosts fails the job instead of stalling it.
#
# The simulator's apsd cannot hold a connection to the APNs sandbox from the hosted runner: it
# connected and was dropped about 400 times a minute, writing up to 172,000 log lines a minute
# through every UI test, while the system's own launches, exits and taps stalled (run 48776625509).
# Nothing the tests do needs the sandbox: the push tests send through `xcrun simctl push`, and the
# live suite's push contract posts a token of APNs' size to the server, which pushes nothing to it.
# With the couriers at 0.0.0.0, where nothing on the runner serves them, apsd logged under 1,100
# lines a minute and made no courier connection (run 48796475589).

set -euo pipefail

# Where the courier hosts resolve: nothing on the runner serves them there.
SINK=0.0.0.0
# The domain of the APNs sandbox, the one a development-signed build's apsd uses.
SANDBOX=sandbox.push.apple.com
# apsd used couriers 0 to 10 (run 48776625509); the list runs to LAST_COURIER so a courier above
# those still resolves to SINK.
LAST_COURIER=49
# The host looked up afterwards, to prove /etc/hosts took.
PROBE_HOST="1-courier.$SANDBOX"

{
    echo "$SINK init.$SANDBOX courier.$SANDBOX"
    for n in $(seq 0 "$LAST_COURIER"); do echo "$SINK $n-courier.$SANDBOX"; done
} | sudo tee -a /etc/hosts > /dev/null
sudo dscacheutil -flushcache
sudo killall -HUP mDNSResponder

resolved=$(dscacheutil -q host -a name "$PROBE_HOST")
echo "$resolved"
grep -qx "ip_address: $SINK" <<< "$resolved" ||
    { echo "::error::/etc/hosts does not send $PROBE_HOST to $SINK"; exit 1; }
