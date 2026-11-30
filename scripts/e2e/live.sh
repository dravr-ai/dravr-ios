#!/bin/bash
# SPDX-License-Identifier: MIT OR Apache-2.0
# Copyright (c) 2026 dravr.ai
# ABOUTME: Runs the app against a real seeded Pierre: a platform worktree at a ref, its stack on a free port, the live suite.
# ABOUTME: The wire contract first, then the UI tests and DravrAPI's live suite; the stack and worktree go even on failure.
#
# Usage:
#   scripts/e2e/live.sh [run]   up, then test, then down (down runs on every exit, failure included)
#   scripts/e2e/live.sh up      a platform worktree at LIVE_PLATFORM_REF, built, seeded and serving
#   scripts/e2e/live.sh test    the live suite against the stack `up` left running
#   scripts/e2e/live.sh down    stops that stack and removes its worktree
#   --model, before or after `run` or `up`: the stack runs dev's coaching tier, Copilot through
#   embacle (copilot_sdk), so a model answers and the turn tests run. Without it, no model answers.
#
# What it reads (README, "The live suite"):
#   LIVE_PLATFORM_REF       the platform commit or ref to run (default origin/main)
#   DRAVR_PLATFORM_REPO     a dravr-platform clone to add the worktree to (default ../dravr-platform,
#                           else a clone of the public repository made under .derived/live)
#   LIVE_PORT               the stack's port, 8091-8099 (default the first free one; never 8081)
#   PIERRE_LLM_CHAIN        the model chain. Set: the turn tests run, and the credential variables
#                           its providers read (chain_credential_vars) are handed to the stack. Unset
#                           with --model: copilot_sdk=<LIVE_COPILOT_MODEL>. Unset without it: the stack's
#                           chain is a local endpoint that refuses every connection, so no model
#                           answers and the failed-turn tests run instead
#   LIVE_COPILOT_MODEL      the copilot_sdk model of --model (default the copilot_sdk entry of
#                           PIERRE_LLM_CHAIN in the platform clone's .envrc, the model dev runs)
#   COPILOT_RUNTIME_PATH    the copilot-runtime a copilot_sdk tier spawns (default the Copilot CLI
#                           the platform's server image pins, installed under .derived/live/copilot)
#   COPILOT_GITHUB_TOKEN    the token a copilot_sdk tier signs in with (default GH_TOKEN, GITHUB_TOKEN,
#                           then `gh auth token`; the runtime keeps no stored login of its own)
#   DRAVR_LIVE_<ROLE>_EMAIL / _PASSWORD
#                           an account per role (ATHLETE, COACHED, ROOMS, NOTICE); by default the
#                           platform's own seed constants, read from the worktree at run time
#   LIVE_SIMULATOR          a simulator UDID (default one made for the run from the gate's choice, and
#                           deleted after it, so another checkout's tests never share it)
#
# Output: .derived/live/logs (the stack's logs are copied there before teardown), and the
# result bundles .derived/live/<run>.xcresult.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(git -C "$SCRIPT_DIR" rev-parse --show-toplevel)"
# shellcheck source=scripts/ci/lib.sh
. "$ROOT/scripts/ci/lib.sh"

LIVE="$ROOT/.derived/live"
LOGS="$LIVE/logs"
WORKTREE="$LIVE/platform"
# The build output outlives the worktree, so a second run rebuilds only what the ref changed.
CARGO_TARGET="$LIVE/cargo-target"
STATE="$LIVE/stack.env"
SIMULATOR_STATE="$LIVE/simulator"
DERIVED_XCODE="$ROOT/.derived/xcode-live"
PUBLIC_PLATFORM="https://github.com/dravr-ai/dravr-platform.git"
FIRST_PORT=8091
LAST_PORT=8099
PIERRE_PORT=8081
HEALTH_SECONDS=120
# The model the stack's chain names when no model answers: a name, never reached.
UNANSWERED_MODEL=no-model-answers
SIMULATOR_BOOT_SECONDS=600
# Dev's copilot_sdk block, value for value (dravr-platform infra/environments/dev/main.tf, and the
# live incident eval lane): tools reach the model over the registered MCP server, every other
# permission request of the runtime is denied, a 41-turn history, and the SDK's turn and handshake
# bounds.
# Set by stack_up when the chain has a copilot_sdk tier.
COPILOT_TOKEN=
COPILOT_RUNTIME=
COPILOT_SDK_SETTINGS=(COPILOT_SDK_MCP_TOOL_CALLING=true COPILOT_SDK_PERMISSION_POLICY=deny_all
    COPILOT_SDK_MAX_HISTORY_TURNS=41 EMBACLE_SDK_PROMPT_TIMEOUT_SECS=300 EMBACLE_SDK_SESSION_TIMEOUT_SECS=60)
# The suite's classes: the contract first, so a drifted shape is named before any screen fails.
CONTRACT_TESTS=DravrLiveTests/WireContractTests
SESSION_TESTS=(DravrLiveTests/LiveSignInTests DravrLiveTests/LiveAthleteTests DravrLiveTests/LiveCoachedAthleteTests
    DravrLiveTests/LivePostbackTests
    DravrLiveTests/LiveRoomsTests DravrLiveTests/LiveProviderNoticeTests)
MODEL_TESTS=(DravrLiveTests/LiveTurnTests DravrLiveTests/LiveTurnRestoreTests)
NO_MODEL_TESTS=DravrLiveTests/LiveFailedTurnTests

say() {
    echo "live: $*"
}

die() {
    echo "live: BLOCKED: $*" >&2
    exit 1
}

# The platform clone the worktree is added to: the caller's, the sibling checkout, or a clone of
# the public repository kept under .derived/live.
platform_repo() {
    if [ -n "${DRAVR_PLATFORM_REPO:-}" ]; then
        printf '%s\n' "$DRAVR_PLATFORM_REPO"
    elif [ -d "$ROOT/../dravr-platform/.git" ] || [ -f "$ROOT/../dravr-platform/.git" ]; then
        (cd "$ROOT/../dravr-platform" && pwd)
    else
        [ -d "$LIVE/platform-repo/.git" ] || git clone --quiet --filter=blob:none "$PUBLIC_PLATFORM" "$LIVE/platform-repo"
        printf '%s\n' "$LIVE/platform-repo"
    fi
}

# The first free port of 8091-8099, or LIVE_PORT when it is free and in range.
pick_port() {
    local port
    if [ -n "${LIVE_PORT:-}" ]; then
        [ "$LIVE_PORT" -ge "$FIRST_PORT" ] && [ "$LIVE_PORT" -le "$LAST_PORT" ] ||
            die "LIVE_PORT=$LIVE_PORT is outside $FIRST_PORT-$LAST_PORT."
        lsof -nP -iTCP:"$LIVE_PORT" -sTCP:LISTEN > /dev/null 2>&1 && die "port $LIVE_PORT is already taken."
        printf '%s\n' "$LIVE_PORT"
        return
    fi
    port=$(free_loopback_port "$FIRST_PORT") || die "no free port from $FIRST_PORT."
    [ "$port" -le "$LAST_PORT" ] && [ "$port" -ne "$PIERRE_PORT" ] || die "every port of $FIRST_PORT-$LAST_PORT is taken."
    printf '%s\n' "$port"
}

# The value assigned to `name` in a seeded command line of the platform's setup script, or in a
# Rust constant: the platform's own public seed constants, read where the platform keeps them.
seed_password() {
    case "$1" in
        planathlete@pierre.dev | plancoach@pierre.dev)
            sed -n "s/.*user create --email $1 --password \([^ ]*\) .*/\1/p" \
                "$WORKTREE/bin/setup-db-with-seeds-and-oauth-and-start-servers.sh" | head -n 1
            ;;
        mobiletest@pierre.dev)
            sed -n 's/^MOBILE_TEST_PASSWORD="\([^"]*\)"$/\1/p' \
                "$WORKTREE/bin/setup-db-with-seeds-and-oauth-and-start-servers.sh" | head -n 1
            ;;
        coach-home-*@pierre.dev)
            sed -n 's/.*const DEMO_USER_PASSWORD: &str = "\([^"]*\)";.*/\1/p' \
                "$WORKTREE/crates/pierre-seeders/src/demo_data.rs" | head -n 1
            ;;
        *) return 1 ;;
    esac
}

# The checked-out prompts of the dravr-contremaitre revision the platform pins, which cargo has
# fetched as a git dependency: the agents the stack seeds are the ones that revision ships.
agents_dir() {
    local manifest dir
    manifest=$(cd "$WORKTREE" && cargo metadata --format-version 1 2> "$LOGS/cargo-metadata.log" |
        jq -r '[.packages[] | select(.name == "dravr-contremaitre") | .manifest_path] | first // empty')
    [ -n "$manifest" ] || die "the platform resolves no dravr-contremaitre package. Log: $LOGS/cargo-metadata.log"
    dir=$(dirname "$manifest")
    while [ "$dir" != "/" ] && [ ! -d "$dir/prompts" ]; do
        dir=$(dirname "$dir")
    done
    [ -d "$dir/prompts/agents" ] || die "no prompts/agents in the dravr-contremaitre checkout cargo fetched ($dir)."
    printf '%s\n' "$dir/prompts/agents"
}

# The providers of the chain `$1`, one per line, lower-cased, a `#n` second entry folded into its
# provider. Names follow the platform's `LlmProviderType::parse`.
chain_providers() {
    local entry
    local IFS=,
    for entry in $1; do
        printf '%s\n' "${entry%%=*}" | sed 's/#.*//' | tr '[:upper:]' '[:lower:]' | tr -d ' '
    done
}

# The credential variables the providers of the chain `$1` read, one per line: nothing else of the
# caller's environment reaches the stack, so a developer's messaging tokens never start a second
# bot against the real channels, and a key the chain does not name never changes how a tier signs
# in (an ANTHROPIC_API_KEY in the shell takes over the claude_code tier's own login). A CLI tier
# not listed signs in with its own stored login and needs none.
chain_credential_vars() {
    local provider
    chain_providers "$1" | while read -r provider; do
        case "$provider" in
            gemini | google) echo GEMINI_API_KEY ;;
            groq) echo GROQ_API_KEY ;;
            local | ollama | vllm | localai) printf '%s\n' LOCAL_LLM_BASE_URL LOCAL_LLM_MODEL LOCAL_LLM_API_KEY ;;
            openrouter | open_router | open-router) echo OPENROUTER_API_KEY ;;
            cohere | command | command-a) echo COHERE_API_KEY ;;
            anthropic | anthropic_api | anthropic-api) echo ANTHROPIC_API_KEY ;;
            claude_code | claude-code) echo CLAUDE_CODE_OAUTH_TOKEN ;;
            copilot_sdk | copilot-sdk) echo COPILOT_GITHUB_TOKEN ;;
            openai_api | openai-api | openai) printf '%s\n' OPENAI_API_KEY OPENAI_API_BASE_URL OPENAI_API_MODEL ;;
        esac
    done | sort -u
}

# Whether the chain `$1` has a copilot_sdk tier.
chain_has_copilot_sdk() {
    chain_providers "$1" | grep -qx -e copilot_sdk -e copilot-sdk
}

# The model --model runs: LIVE_COPILOT_MODEL, else the copilot_sdk entry of the chain in the
# platform clone's .envrc, the one a platform developer runs locally and dev runs behind its head.
# Only that line is read, never sourced, and only its model leaves it.
copilot_model() {
    local envrc chain entry
    if [ -n "${LIVE_COPILOT_MODEL:-}" ]; then
        printf '%s\n' "$LIVE_COPILOT_MODEL"
        return
    fi
    envrc="$(platform_repo)/.envrc"
    [ -f "$envrc" ] || die "--model needs LIVE_COPILOT_MODEL: there is no $envrc to read dev's Copilot model from."
    chain=$(sed -n "s/^[[:space:]]*export[[:space:]]*PIERRE_LLM_CHAIN=[\"']\{0,1\}\([^\"' ]*\).*/\1/p" "$envrc" | tail -n 1)
    entry=$(printf '%s\n' "$chain" | tr ',' '\n' | sed -n 's/^copilot[_-]sdk=//p' | head -n 1)
    [ -n "$entry" ] || die "--model needs LIVE_COPILOT_MODEL: PIERRE_LLM_CHAIN in $envrc has no copilot_sdk=<model> entry."
    printf '%s\n' "$entry"
}

# The copilot-runtime a copilot_sdk tier spawns: COPILOT_RUNTIME_PATH, else the Copilot CLI the
# platform at `$2` (in the clone `$1`) pins for its server image (COPILOT_CLI_VERSION of
# docker/images/server/Dockerfile), installed and extracted under .derived/live/copilot the way that
# image and the live incident eval lane do. The pin, not the Mac's own `copilot`: the locked
# github-copilot-sdk crate refuses a runtime of another protocol at the handshake ("version
# mismatch: server=4, supported=3–3"), and a CLI that updates itself moves past it.
copilot_runtime() {
    local repo="$1" rev="$2" version platform dir runtime
    if [ -n "${COPILOT_RUNTIME_PATH:-}" ]; then
        runtime="$COPILOT_RUNTIME_PATH"
    else
        version=$(git -C "$repo" show "$rev:docker/images/server/Dockerfile" |
            sed -n 's/^ARG COPILOT_CLI_VERSION=\([0-9][0-9.]*\)$/\1/p' | head -n 1)
        [ -n "$version" ] || die "the platform at $rev pins no COPILOT_CLI_VERSION: set COPILOT_RUNTIME_PATH."
        platform="$(uname -s | tr '[:upper:]' '[:lower:]')-$(uname -m | sed 's/^x86_64$/x64/;s/^aarch64$/arm64/')"
        dir="$LIVE/copilot/$version"
        runtime="$dir/pkg-cache/pkg/$platform/$version/prebuilds/$platform/copilot-runtime"
        if [ ! -f "$dir/pkg-cache/pkg/$platform/$version/.extraction-complete" ]; then
            command -v npm > /dev/null 2>&1 || die "installing the pinned Copilot CLI $version needs npm."
            say "installing the platform's pinned Copilot CLI $version (log: $LOGS/copilot-install.log)" >&2
            rm -rf "$dir"
            {
                npm install -g --prefix "$dir/prefix" "@github/copilot-$platform@$version" &&
                    COPILOT_PKG_CACHE_HOME="$dir/pkg-cache" COPILOT_AUTO_UPDATE=false \
                        "$dir/prefix/bin/copilot-$platform" --version
            } > "$LOGS/copilot-install.log" 2>&1 ||
                die "could not install the Copilot CLI $version. Log: $LOGS/copilot-install.log"
        fi
    fi
    [ -x "$runtime" ] && [ -f "$(dirname "$runtime")/runtime.node" ] ||
        die "no copilot-runtime with its runtime.node at $runtime."
    printf '%s\n' "$runtime"
}

# The token a copilot_sdk tier signs in with, in the runtime's own order, then the gh CLI's sign-in
# (a gho_ token, which the platform's .envrc.example names as working). The runtime runs in a home
# of its own with no stored login, and the platform's boot refuses a copilot_sdk head without one.
copilot_token() {
    local token="${COPILOT_GITHUB_TOKEN:-${GH_TOKEN:-${GITHUB_TOKEN:-}}}"
    [ -n "$token" ] || token=$(gh auth token 2> /dev/null) || true
    [ -n "$token" ] || die "a copilot_sdk tier needs COPILOT_GITHUB_TOKEN, or the gh CLI signed in (gh auth login)."
    printf '%s\n' "$token"
}

# The worktree's .envrc: the platform's committed example, then this run's port, a fresh master
# key, the model chain and the credentials and settings it needs. Nothing else of any developer's
# .envrc.
write_envrc() {
    local port="$1" envrc="$WORKTREE/.envrc" name setting
    cp "$WORKTREE/.envrc.example" "$envrc"
    {
        echo ""
        echo "# scripts/e2e/live.sh"
        echo "export HTTP_PORT=$port"
        echo "export BASE_URL=http://127.0.0.1:$port"
        echo "export DATABASE_URL=sqlite:./data/users.db"
        echo "export PIERRE_MASTER_ENCRYPTION_KEY=$(openssl rand -base64 32)"
        echo "unset DRAVR_SCIOTTE_REMOTE_URL"
        if [ -n "${PIERRE_LLM_CHAIN:-}" ]; then
            printf 'export PIERRE_LLM_CHAIN=%q\n' "$PIERRE_LLM_CHAIN"
            for name in $(chain_credential_vars "$PIERRE_LLM_CHAIN"); do
                [ "$name" = COPILOT_GITHUB_TOKEN ] || [ -z "${!name:-}" ] || printf 'export %s=%q\n' "$name" "${!name}"
            done
            if [ -n "$COPILOT_RUNTIME" ]; then
                printf 'export COPILOT_GITHUB_TOKEN=%q\n' "$COPILOT_TOKEN"
                printf 'export COPILOT_RUNTIME_PATH=%q\n' "$COPILOT_RUNTIME"
                for setting in "${COPILOT_SDK_SETTINGS[@]}"; do
                    echo "export $setting"
                done
            fi
        else
            # A local endpoint on a port nothing listens on: every turn fails at once, the same
            # way on every machine, and no request leaves the Mac.
            # The chain's head names a model, which the seeders record on the threads they make.
            echo "export PIERRE_LLM_CHAIN=local=$UNANSWERED_MODEL"
            echo "export LOCAL_LLM_BASE_URL=http://127.0.0.1:$(free_loopback_port 47000)"
        fi
    } >> "$envrc"
    chmod 600 "$envrc"
}

# Runs a command of the platform's with an environment of nothing but what finding the tools needs,
# and the assignments given: the stack reads its settings from the worktree's .envrc alone. A
# developer's shell with a project .envrc loaded would otherwise hand the server their messaging
# tokens, and the server would start a second bot against the real channels.
stack_env() {
    local name keep=()
    for name in PATH HOME USER LOGNAME SHELL TMPDIR LANG LC_ALL TERM CARGO_HOME RUSTUP_HOME DEVELOPER_DIR; do
        [ -z "${!name:-}" ] || keep+=("$name=${!name}")
    done
    env -i "${keep[@]}" "$@"
}

stack_up() {
    local repo ref rev port agents
    mkdir -p "$LOGS" "$CARGO_TARGET"
    [ ! -f "$STATE" ] || die "a stack is already up ($STATE). Run: scripts/e2e/live.sh down"
    repo=$(platform_repo)
    ref="${LIVE_PLATFORM_REF:-origin/main}"
    git -C "$repo" fetch --quiet origin
    rev=$(git -C "$repo" rev-parse --verify "$ref^{commit}") || die "$ref is not a commit of $repo."
    port=$(pick_port)
    # A copilot_sdk tier's runtime and token, found before anything is built.
    if [ -n "${PIERRE_LLM_CHAIN:-}" ] && chain_has_copilot_sdk "$PIERRE_LLM_CHAIN"; then
        COPILOT_TOKEN=$(copilot_token)
        COPILOT_RUNTIME=$(copilot_runtime "$repo" "$rev")
        say "chain $PIERRE_LLM_CHAIN, copilot-runtime $COPILOT_RUNTIME"
    fi
    say "platform $rev ($ref) from $repo, port $port"
    [ ! -e "$WORKTREE" ] || git -C "$repo" worktree remove --force "$WORKTREE" 2> /dev/null || rm -rf "$WORKTREE"
    git -C "$repo" worktree prune
    # The state is written before the worktree exists, so a failure from here on is torn down.
    {
        echo "LIVE_REPO=$repo"
        echo "LIVE_REV=$rev"
        echo "LIVE_PORT=$port"
        echo "LIVE_MODEL=$([ -n "${PIERRE_LLM_CHAIN:-}" ] && echo yes || echo no)"
    } > "$STATE"
    git -C "$repo" worktree add --quiet --detach "$WORKTREE" "$rev"
    git -C "$WORKTREE" submodule update --init --recursive --quiet
    ln -s "$CARGO_TARGET" "$WORKTREE/target"
    write_envrc "$port"
    agents=$(agents_dir)
    say "seeding agents from $agents"
    say "building and seeding (log: $LOGS/setup.log)"
    (cd "$WORKTREE" && stack_env HTTP_PORT="$port" PIERRE_AGENTS_DIR="$agents" \
        bin/setup-db-with-seeds-and-oauth-and-start-servers.sh > "$LOGS/setup.log" 2>&1) || {
        tail -n 40 "$LOGS/setup.log"
        die "the platform's setup script failed. Log: $LOGS/setup.log"
    }
    wait_healthy "$port"
    say "Pierre answers on http://127.0.0.1:$port"
}

wait_healthy() {
    local port="$1" waited=0
    until curl -fsS "http://127.0.0.1:$port/health" > /dev/null 2>&1; do
        [ "$waited" -lt "$HEALTH_SECONDS" ] || die "Pierre did not answer /health on $port within $HEALTH_SECONDS s."
        sleep 1
        waited=$((waited + 1))
    done
}

stack_down() {
    local repo
    [ -f "$STATE" ] || return 0
    repo=$(sed -n 's/^LIVE_REPO=//p' "$STATE")
    if [ -d "$WORKTREE/bin" ]; then
        mkdir -p "$LOGS/platform"
        cp "$WORKTREE"/logs/*.log "$LOGS/platform/" 2> /dev/null || true
        (cd "$WORKTREE" && stack_env HTTP_PORT="$(sed -n 's/^LIVE_PORT=//p' "$STATE")" bin/stop-all.sh \
            > "$LOGS/stop.log" 2>&1) ||
            say "stop-all.sh failed; see $LOGS/stop.log"
    fi
    git -C "$repo" worktree remove --force "$WORKTREE" 2> /dev/null || rm -rf "$WORKTREE"
    git -C "$repo" worktree prune
    rm -f "$STATE"
    say "stack stopped and worktree removed"
}

# The account a role signs in with: the caller's DRAVR_LIVE_<ROLE>_EMAIL/_PASSWORD, else the seed.
account() {
    local role="$1" default_email="$2" email_var password_var email password
    email_var="DRAVR_LIVE_${role}_EMAIL"
    password_var="DRAVR_LIVE_${role}_PASSWORD"
    email="${!email_var:-$default_email}"
    password="${!password_var:-}"
    [ -n "$password" ] || password=$(seed_password "$email") || true
    [ -n "$password" ] || die "no password for $email: set $password_var."
    export "TEST_RUNNER_${email_var}=$email" "TEST_RUNNER_${password_var}=$password"
}

# xcresult counts: passed and total, which must show a passed run of at least one test.
counts() {
    local bundle="$1" summary
    summary=$(xcrun xcresulttool get test-results summary --path "$bundle") || return 1
    printf '%s' "$summary" | jq -r '"\(.result) \(.passedTests) \(.totalTestCount) \(.failedTests)"'
}

# A simulator of the suite's own, made for this run from the gate's choice (its device type and
# runtime; nothing is downloaded) and deleted when the run ends. The gate's simulator is the same
# one for every checkout on a Mac, and another checkout's UI tests on it terminate this run's app
# mid-test ("Terminating for automation testing").
own_simulator() {
    local listing picked source device_type runtime created
    listing=$(xcrun simctl list -j)
    picked=$(printf '%s' "$listing" | iphone_simulator) || die "no iPhone simulator can run the suite."
    source="${picked%%$'\t'*}"
    device_type=$(printf '%s' "$listing" | jq -r --arg udid "$source" \
        '[.devices[][] | select(.udid == $udid) | .deviceTypeIdentifier] | first // empty')
    runtime=$(printf '%s' "$listing" | jq -r --arg udid "$source" \
        '.devices | to_entries[] | select(any(.value[]; .udid == $udid)) | .key')
    [ -n "$device_type" ] && [ -n "$runtime" ] || die "could not read the device type and runtime of $source."
    created=$(xcrun simctl create "dravr-live-$$" "$device_type" "$runtime") || die "could not create a simulator."
    echo "$created" > "$SIMULATOR_STATE"
    printf '%s\n' "$created"
}

# Deletes the simulator own_simulator made, if this run made one.
delete_own_simulator() {
    local udid
    [ -f "$SIMULATOR_STATE" ] || return 0
    udid=$(cat "$SIMULATOR_STATE")
    xcrun simctl shutdown "$udid" > /dev/null 2>&1 || true
    xcrun simctl delete "$udid" > /dev/null 2>&1 || say "could not delete the simulator $udid"
    rm -f "$SIMULATOR_STATE"
}

stack_test() {
    local port model udid picked url run status=0 result passed total failed all_passed=0 all_total=0
    [ -f "$STATE" ] || die "no stack is up. Run: scripts/e2e/live.sh up"
    port=$(sed -n 's/^LIVE_PORT=//p' "$STATE")
    model=$(sed -n 's/^LIVE_MODEL=//p' "$STATE")
    url="http://127.0.0.1:$port"
    wait_healthy "$port"
    account ATHLETE planathlete@pierre.dev
    account COACHED coach-home-00@pierre.dev
    account ROOMS plancoach@pierre.dev
    account NOTICE mobiletest@pierre.dev
    export TEST_RUNNER_DRAVR_LIVE_MODEL="$model"
    if [ -n "${LIVE_SIMULATOR:-}" ]; then
        udid="$LIVE_SIMULATOR"
    else
        udid=$(own_simulator)
    fi
    run_bounded "$SIMULATOR_BOOT_SECONDS" xcrun simctl bootstatus "$udid" -b > "$LOGS/simulator-boot.log" 2>&1 ||
        die "the simulator $udid did not boot. Log: $LOGS/simulator-boot.log"
    say "building the live suite against $url (log: $LOGS/build.log)"
    (cd "$ROOT" && xcodegen generate --spec project.yml > "$LOGS/xcodegen.log" 2>&1) || die "xcodegen failed."
    xcodebuild build-for-testing -project "$ROOT/Dravr.xcodeproj" -scheme DravrLive -configuration Debug \
        -destination "platform=iOS Simulator,id=$udid" -derivedDataPath "$DERIVED_XCODE" \
        DRAVR_API_BASE_URL="$url" > "$LOGS/build.log" 2>&1 || {
        grep -E '(error|warning):' "$LOGS/build.log" | sort -u | head -n 40 || true
        die "the live suite did not build. Log: $LOGS/build.log"
    }
    local runs=("contract:$CONTRACT_TESTS" "session:${SESSION_TESTS[*]}")
    if [ "$model" = yes ]; then
        runs+=("turns:${MODEL_TESTS[*]}")
    else
        runs+=("failed-turns:$NO_MODEL_TESTS")
    fi
    for run in "${runs[@]}"; do
        local name="${run%%:*}" only=() test
        for test in ${run#*:}; do
            only+=("-only-testing:$test")
        done
        rm -rf "$LIVE/$name.xcresult"
        say "running $name"
        xcodebuild test-without-building -project "$ROOT/Dravr.xcodeproj" -scheme DravrLive -configuration Debug \
            -destination "platform=iOS Simulator,id=$udid" -derivedDataPath "$DERIVED_XCODE" \
            -resultBundlePath "$LIVE/$name.xcresult" "${only[@]}" > "$LOGS/test-$name.log" 2>&1 || status=1
        read -r result passed total failed <<< "$(counts "$LIVE/$name.xcresult" || echo "unreadable 0 0 0")"
        say "$name: $result, $passed of $total passed, $failed failed (log: $LOGS/test-$name.log)"
        [ "$result" = Passed ] && [ "${total:-0}" -gt 0 ] && [ "$passed" -eq "$total" ] || status=1
        all_passed=$((all_passed + ${passed:-0}))
        all_total=$((all_total + ${total:-0}))
    done
    # DravrAPI's own live suite, on the Mac: sign-in, restore, refresh and logout through the
    # package's live transport, and with a model one streamed chat turn. Its suites run one after
    # the other (--no-parallel): they sign the same account in and out, and two first sign-ins at
    # once on the hosted runner crashed the test process inside DeviceCheck
    # (DCAppAttestService.isSupported: "-[DCDeviceMetadataDaemonConnection appAttestType]:
    # unrecognized selector") while the same run's other tests passed.
    local api_log="$LOGS/test-api.log" api_passed api_total
    say "running api (DravrAPI's live suite on the Mac)"
    env DRAVR_LIVE_BASE_URL="$url" DRAVR_LIVE_EMAIL="$TEST_RUNNER_DRAVR_LIVE_COACHED_EMAIL" \
        DRAVR_LIVE_PASSWORD="$TEST_RUNNER_DRAVR_LIVE_COACHED_PASSWORD" \
        DRAVR_LIVE_STREAM="$([ "$model" = yes ] && echo 1 || echo 0)" \
        swift test --package-path "$ROOT/Packages/DravrAPI" --scratch-path "$ROOT/.derived/spm/DravrAPI-live" \
        --disable-xctest --no-parallel --filter DravrAPILiveTests > "$api_log" 2>&1 || status=1
    # swift test's summary: "Test run with N tests in M suites passed" or "… failed …".
    api_total=$(sed -n 's/.*Test run with \([0-9][0-9]*\) tests\{0,1\} in .*/\1/p' "$api_log" | tail -n 1)
    api_passed=$(grep -c '^✔ Test "' "$api_log" || true)
    say "api: ${api_passed:-0} of ${api_total:-0} passed (log: $api_log)"
    [ "${api_passed:-0}" -gt 0 ] && [ "${api_passed:-0}" -eq "${api_total:-0}" ] || status=1
    all_passed=$((all_passed + ${api_passed:-0}))
    all_total=$((all_total + ${api_total:-0}))
    say "live suite: $all_passed of $all_total passed against platform $(sed -n 's/^LIVE_REV=//p' "$STATE")"
    [ "$status" -eq 0 ] || die "the live suite failed. Logs: $LOGS"
}

# --model may stand before or after the command; one command at most.
COMMAND=
for arg in "$@"; do
    case "$arg" in
        --model) MODEL_RUN=yes ;;
        -*) die "unknown option '$arg': --model is the only one." ;;
        *)
            [ -z "$COMMAND" ] || die "one command at most: run, up, test or down."
            COMMAND="$arg"
            ;;
    esac
done
if [ "${MODEL_RUN:-}" = yes ]; then
    case "${COMMAND:-run}" in
        run | up) ;;
        *) die "--model goes with run or up: the stack's chain is set when it comes up." ;;
    esac
    [ -n "${PIERRE_LLM_CHAIN:-}" ] || PIERRE_LLM_CHAIN="copilot_sdk=$(copilot_model)"
fi

case "${COMMAND:-run}" in
    up) stack_up ;;
    test)
        trap delete_own_simulator EXIT
        stack_test
        ;;
    down) stack_down ;;
    run)
        [ ! -f "$STATE" ] || die "a stack is already up ($STATE). Run: scripts/e2e/live.sh down"
        trap 'delete_own_simulator; stack_down' EXIT
        stack_up
        stack_test
        ;;
    *) die "unknown command '$COMMAND': run, up, test or down." ;;
esac
