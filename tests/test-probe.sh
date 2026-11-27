#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -P "$(dirname "$0")/.." && pwd)
TMP=${TMPDIR:-/tmp}/rglink-probe-test-$$
rm -rf "$TMP"
mkdir -p "$TMP"
trap 'rm -rf "$TMP"' EXIT HUP INT TERM

RGLINK_PROBE_OUT="$TMP/output"
export RGLINK_PROBE_OUT
OUTPUT=$(sh "$ROOT/probe/run.sh" 2>&1)
printf '%s\n' "$OUTPUT" | grep -F 'RGLINK_PROBE_LOG=' >/dev/null || {
    printf '%s\n' "$OUTPUT" >&2
    printf 'FAIL: probe did not return a log path\n' >&2
    exit 1
}
LOG=$(printf '%s\n' "$OUTPUT" | sed -n 's/^RGLINK_PROBE_LOG=//p' | tail -n 1)
[ -f "$LOG" ] || {
    printf 'FAIL: probe log does not exist: %s\n' "$LOG" >&2
    exit 1
}
for SECTION in 'RGLink probe' 'Operating system and firmware' 'Custom executable test on output filesystem' \
               'Program and core paths' 'Network interfaces and routes' 'Virtual networking capability' 'Probe complete'; do
    grep -F "$SECTION" "$LOG" >/dev/null || {
        printf 'FAIL: probe log lacks section: %s\n' "$SECTION" >&2
        exit 1
    }
done
printf 'probe smoke test: PASS\n'
