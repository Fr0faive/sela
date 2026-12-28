#!/bin/sh
set -eu

root=$(cd "$(dirname "$0")/../.." && pwd)
scratch=$(mktemp -d "${TMPDIR:-/tmp}/boring-notch-prayer-tests.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
sources="$root/boringNotch/components/DeveloperTools/PrayerSchedule"

xcrun swiftc -swift-version 5 -module-cache-path "$scratch/modules" \
    "$sources/PrayerSchedule.swift" "$sources/PrayerRepository.swift" "$sources/PrayerBreakSession.swift" \
    "$root/Tests/PrayerSchedule/PrayerScheduleTests.swift" -o "$scratch/prayer-tests"

"$scratch/prayer-tests" "$scratch" "$@"
