#!/bin/bash
# SPDX-License-Identifier: MIT OR Apache-2.0
# Copyright (c) 2026 dravr.ai
# ABOUTME: The live suite's accounts: each role's email and password, the seed's unless the caller names one.
# ABOUTME: Sourced by live.sh; an account the caller names is signed in first and stops the run if it owes the terms.
#
# Reads live.sh's WORKTREE and LIVE, and its say and die.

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

# Stops the run when the caller's account for a role owes the Terms of Service and Privacy Policy:
# its sign-in would stop on the server's accept page, or the app on its own accept screen. The seeds
# accept them when the setup script creates them; an account the caller names may not have. It is
# signed in with the platform's own headless sign-in, as the app is, then the session read's
# `user.legal.outstanding` is checked, and the session is signed out.
require_accepted_terms() {
    local role="$1" url="$2" email_var="DRAVR_LIVE_${1}_EMAIL" password_var="TEST_RUNNER_DRAVR_LIVE_${1}_PASSWORD"
    local sign_in="$WORKTREE/scripts/auth/first-party-sign-in.sh" email work refused remedy outstanding
    email="${!email_var:-}"
    [ -n "$email" ] || return 0
    [ -x "$sign_in" ] || die "the platform worktree has no $sign_in: the terms check of the $role account cannot run."
    # pierre-cli has no command that only records an acceptance: `user create --force` rewrites the
    # account whole, so the remedy names every attribute it would otherwise reset.
    remedy="sign in as $email in the app and accept them, or, for a fixture account, record the acceptance as the seeds do from the platform worktree, restating what the account already has: pierre-cli user create --email $email --password <its password> --name <its name> --role <its role> --locale <its locale> --accept-terms --force"
    work=$(mktemp -d "$LIVE/terms.XXXXXX")
    if ! printf '%s\n' "${!password_var}" | "$sign_in" "$url" "$email" - > "$work/token.json" 2> "$work/refused"; then
        refused=$(cat "$work/refused")
        rm -rf "$work"
        refused="${refused#first-party-sign-in: }"
        # A first-party client skips the consent screen, so /oauth2/authorize answers 200 itself,
        # without calling the app back, only with the accept page an account that owes an
        # acceptance meets.
        case "$refused" in
            *"/oauth2/authorize answered HTTP 200 "*)
                die "the $role account $email (DRAVR_LIVE_${role}_EMAIL) owes the Terms of Service and Privacy Policy: its sign-in stopped on the server's accept page. To run with it, $remedy."
                ;;
        esac
        die "the $role account $email (DRAVR_LIVE_${role}_EMAIL) did not sign in: $refused"
    fi
    # The header goes through a file, so the token never reaches a process list.
    if ! jq -er '"Authorization: Bearer \(.access_token)"' "$work/token.json" > "$work/authorization" ||
        ! curl -fsS -H "@$work/authorization" -o "$work/session.json" "$url/api/auth/session"; then
        rm -rf "$work"
        die "the session read of the $role account $email failed."
    fi
    outstanding=$(jq -er '.user.legal.outstanding | booleans | tostring' "$work/session.json") || outstanding=
    # The check's own session ends here, so the stack holds no session the suite did not open.
    curl -fsS -X POST -H "@$work/authorization" -o /dev/null "$url/api/auth/logout" ||
        say "could not sign the $role account's check session out."
    rm -rf "$work"
    [ -n "$outstanding" ] || die "the session of the $role account $email carries no user.legal.outstanding."
    [ "$outstanding" != true ] ||
        die "the $role account $email (DRAVR_LIVE_${role}_EMAIL) owes the Terms of Service and Privacy Policy (its session's user.legal.outstanding), so the app would meet its accept screen in place of the screens the tests read. To run with it, $remedy."
}
