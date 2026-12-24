#!/bin/sh
# Fails unless the signed app at $1 has exactly the entitlements below, so
# one is never gained or lost unnoticed. A debug build signed by Xcode also
# has get-task-allow, which lets a debugger attach. Check it after a build:
# `xcodebuild test` signs the app with entitlements for the test runner.
set -eu

expected="com.apple.security.app-sandbox
com.apple.security.files.bookmarks.app-scope
com.apple.security.files.user-selected.read-write
com.apple.security.network.client"

actual=$(codesign --display --entitlements - --xml "$1" 2>/dev/null |
    python3 -I -c '
import plistlib, sys
data = sys.stdin.buffer.read()
entitlements = plistlib.loads(data) if data else {}
entitlements.pop("com.apple.security.get-task-allow", None)
for key in sorted(entitlements):
    value = entitlements[key]
    print(key if value is True else f"{key}={value!r}")
')

if [ "$actual" != "$expected" ]; then
    printf 'error: %s has other entitlements than expected.\nExpected:\n%s\nFound:\n%s\n' \
        "$1" "$expected" "${actual:-none}" >&2
    exit 1
fi
echo "Entitlements are as expected."
