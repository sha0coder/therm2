#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
./scripts/prepare-deps.sh "$@"
# Without Xcode, the Command Line Tools intermittently fail to resolve swift-testing's
# macro plugin ("plugin for module 'TestingMacros' not found"), so name its directory.
testing_plugins=$(xcode-select -p 2>/dev/null || true)/usr/lib/swift/host/plugins/testing
if [ -d "$testing_plugins" ]; then
    set -- -Xswiftc -plugin-path -Xswiftc "$testing_plugins" "$@"
fi
# AppKit suites share NSApplication and Preferences, including across async waits.
swift test --scratch-path "${THERM2_BUILD_PATH:-.build}" --no-parallel "$@"
