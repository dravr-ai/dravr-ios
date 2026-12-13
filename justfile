# ABOUTME: The project's everyday commands as just recipes: setup, generate, lint, test, build, the gate, TestFlight.
# ABOUTME: Run `just` to list them; each recipe runs the command or script the README documents.
#
# SPDX-License-Identifier: MIT OR Apache-2.0
# Copyright (c) 2026 dravr.ai

set shell := ["bash", "-euo", "pipefail", "-c"]

# Build output goes only under .derived/, which is git-ignored.
derived := ".derived"
archive_path := derived / "archives/Dravr.xcarchive"
team := "RGDD7MLAK7"

# List the recipes
default:
    @just --list --unsorted

# Check out .build, arm its hooks, install the tools and generate the project
setup:
    git submodule update --init --recursive
    git config core.hooksPath .build/hooks
    brew install xcodegen swiftlint ripgrep jq
    xcodegen generate

# Generate Dravr.xcodeproj from project.yml
generate:
    xcodegen generate

# Run swift-format and SwiftLint in strict mode over every Swift file git knows
lint:
    git ls-files --cached --others --exclude-standard -- '*.swift' \
        | xargs xcrun swift-format lint --strict --configuration .swift-format
    swiftlint lint --strict

# Test one package on the Mac; more arguments go to swift test (just test DravrAPI --filter Session)
test package *args:
    swift test --package-path Packages/{{ package }} --scratch-path {{ derived }}/spm/{{ package }} \
        --disable-xctest {{ args }}

# Build one scheme for the simulator, unsigned: Dravr, DravrWidgets, DravrNotificationService, DravrNotificationContent or DravrWatch
build scheme="Dravr": generate
    xcodebuild build -project Dravr.xcodeproj -scheme {{ scheme }} \
        {{ if scheme == "DravrWatch" { "-sdk watchsimulator" } else { "-destination 'generic/platform=iOS Simulator'" } }} \
        -derivedDataPath {{ derived }}/xcode CODE_SIGNING_ALLOWED=NO

# Run the gate, the same script CI runs
gate:
    scripts/ci/pre-push-validate.sh

# Archive the Release build for a device, signed by Xcode's automatic signing with the team's account
archive: generate
    xcodebuild archive -project Dravr.xcodeproj -scheme Dravr -configuration Release \
        -destination 'generic/platform=iOS' \
        -archivePath {{ archive_path }} -derivedDataPath {{ derived }}/xcode \
        -allowProvisioningUpdates

# Archive the checked-out commit and upload it to TestFlight, once CI has passed it
[confirm("Archive the checked-out commit and upload it to TestFlight?")]
testflight: ci-passed archive (export "upload")

# Archive and write .derived/export/Dravr.ipa signed for distribution, uploading nothing
ipa: archive (export "export")

# Refuse a working tree with changes, or a commit whose CI run did not succeed: TestFlight takes
# only a commit the gate passed, and CI runs the gate.
[private]
ci-passed:
    #!/usr/bin/env bash
    set -euo pipefail
    if [ -n "$(git status --porcelain)" ]; then
        echo "BLOCKED: the working tree has changes; TestFlight takes a commit CI passed" >&2
        exit 1
    fi
    head=$(git rev-parse HEAD)
    state=$(gh run list --commit "$head" --workflow ci.yml --limit 1 \
        --json status,conclusion --jq '.[0] | "\(.status) \(.conclusion)"')
    if [ "$state" != "completed success" ]; then
        echo "BLOCKED: CI on ${head:0:7} is '${state:-not run}'; TestFlight takes a commit CI passed" >&2
        exit 1
    fi
    echo "CI passed ${head:0:7}"

# Sign the archive for App Store Connect, then upload it (upload) or write the .ipa (export).
# manageAppVersionAndBuildNumber gives the build the next number App Store Connect has not seen.
[private]
export destination:
    #!/usr/bin/env bash
    set -euo pipefail
    options={{ derived }}/ExportOptions-{{ destination }}.plist
    output={{ derived }}/{{ destination }}
    plutil -create xml1 "$options"
    plutil -insert method -string app-store-connect "$options"
    plutil -insert destination -string {{ destination }} "$options"
    plutil -insert teamID -string {{ team }} "$options"
    plutil -insert signingStyle -string automatic "$options"
    plutil -insert manageAppVersionAndBuildNumber -bool YES "$options"
    plutil -insert uploadSymbols -bool YES "$options"
    xcodebuild -exportArchive -archivePath {{ archive_path }} -exportOptionsPlist "$options" \
        -exportPath "$output" -allowProvisioningUpdates
    # An upload writes nothing to $output, so the build number is read in App Store Connect.
    version=$(/usr/libexec/PlistBuddy -c 'Print :ApplicationProperties:CFBundleShortVersionString' \
        {{ archive_path }}/Info.plist)
    echo "Dravr $version from $(git rev-parse --short HEAD): {{ destination }} done"
