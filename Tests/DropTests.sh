#!/bin/zsh
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Vorssaint
#
# Drop's transfers, end to end over local sockets: a simulated Windows PC and
# a simulated Android phone, with OpenSSL and protoc as independent checks.
# Kept out of the main suite because each one plays both sides of a connection
# and runs a copy of itself as the receiver.
set -eu
cd "$(dirname "$0")/.."
WORK=$(mktemp -d "${TMPDIR:-/tmp}/vorssaint-drop.XXXXXX")
trap 'rm -rf "$WORK"' EXIT
SOURCES=(Sources/Vorssaint/Services/Drop/*.swift)
SOURCES=(${SOURCES:#*/DropModel.swift})
suites=(NearbySharingTests QuickShareTests)
compile() {
    mkdir -p "$WORK/$1"
    cp "Tests/Drop/$1.swift" "$WORK/$1/main.swift"
    swiftc -O -suppress-warnings -swift-version 5 -target "$(uname -m)-apple-macosx14.0" \
        $SOURCES "$WORK/$1/main.swift" -o "$WORK/$1/run"
}
pids=()
for suite in $suites; do compile "$suite" & pids+=($!); done
for pid in $pids; do wait "$pid"; done
# One after the other: both measure memory and speed.
test_status=0
for suite in $suites; do
    if "$WORK/$suite/run" > "$WORK/$suite.log" 2>&1; then
        echo "Drop $suite: OK ($(grep -c '^  ok' "$WORK/$suite.log") checks)"
    else
        echo "Drop $suite: FAILED"
        grep -vE '^  ok' "$WORK/$suite.log"
        test_status=1
    fi
done
exit $test_status
