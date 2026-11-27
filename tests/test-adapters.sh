#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -P "$(dirname "$0")/.." && pwd)
TMP="${TMPDIR:-/tmp}/rglink adapter test $$"
rm -rf "$TMP"
mkdir -p "$TMP"
trap 'rm -rf "$TMP"' EXIT HUP INT TERM

fail()
{
    printf 'FAIL: %s\n' "$*" >&2
    exit 1
}

assert_contains()
{
    printf '%s\n' "$1" | grep -F -- "$2" >/dev/null || fail "missing [$2] in output: $1"
}

assert_line()
{
    printf '%s\n' "$1" | grep -F -x -- "$2" >/dev/null || fail "missing exact line [$2]"
}

assert_fails()
{
    if "$@" >"$TMP/expected-failure.log" 2>&1; then
        fail "command unexpectedly succeeded: $*"
    fi
}

cat >"$TMP/mock-retroarch" <<'EOF'
#!/bin/sh
case "${1:-}" in
    --features) printf 'Netplay: %s\n' "${MOCK_NETPLAY:-yes}" ;;
    --version) printf 'RetroArch mock 1.0.0\n' ;;
    *) printf 'unexpected RetroArch mock arguments\n' >&2; exit 90 ;;
esac
EOF
cat >"$TMP/mock-moonlight" <<'EOF'
#!/bin/sh
if [ "${1:-}" = '--version' ]; then
    printf 'Moonlight mock 1.0.0\n'
    exit 0
fi
printf 'unexpected Moonlight mock arguments\n' >&2
exit 90
EOF
chmod +x "$TMP/mock-retroarch" "$TMP/mock-moonlight"
printf 'mock-gba-core' >"$TMP/core.so"
printf 'same-owned-test-rom' >"$TMP/game.gba"
printf 'different-test-rom' >"$TMP/other.gba"
printf 'mock-core-options' >"$TMP/core-options.cfg"
printf 'mock-gba-bios' >"$TMP/gba_bios.bin"

write_config()
{
    CONFIG_OUT=$1
    ROM_OUT=$2
    FLAVOR_OUT=$3
    cat >"$CONFIG_OUT" <<EOF
RETROARCH_BIN=$TMP/mock-retroarch
RETROARCH_CONFIG=
GBA_CORE=$TMP/core.so
GBA_ROM=$ROM_OUT
GBA_BIOS=$TMP/gba_bios.bin
CORE_OPTIONS_FILE=$TMP/core-options.cfg
NETPLAY_PORT=55435
LAN_INTERFACE=
MOONLIGHT_BIN=$TMP/mock-moonlight
MOONLIGHT_FLAVOR=$FLAVOR_OUT
MOONLIGHT_CONFIG=
MOONLIGHT_KEY_DIR=
MOONLIGHT_MAPPING=
MOONLIGHT_PLATFORM=
STREAM_HOST=
STREAM_APP=Desktop
STREAM_WIDTH=640
STREAM_HEIGHT=480
STREAM_FPS=30
STREAM_BITRATE=6000
EOF
}

write_config "$TMP/embedded.ini" "$TMP/game.gba" embedded
write_config "$TMP/qt.ini" "$TMP/game.gba" qt
write_config "$TMP/other-rom.ini" "$TMP/other.gba" embedded
export HOST_ADDRESS_OVERRIDE=192.168.1.20
export RGLINK_DRY_RUN=1
export RGLINK_CONFIG="$TMP/embedded.ini"

OUTPUT=$(sh "$ROOT/adapter/retroarch.sh" check)
assert_contains "$OUTPUT" 'RETROARCH_CHECK=ok'

MANIFEST=$(sh "$ROOT/adapter/retroarch.sh" manifest)
MANIFEST_AGAIN=$(sh "$ROOT/adapter/retroarch.sh" manifest)
[ "$MANIFEST" = "$MANIFEST_AGAIN" ] || fail 'manifest generation is not deterministic'
for KEY in retroarch_version retroarch_sha256 core_sha256 rom_sha256 bios_sha256 core_options_sha256 fingerprint; do
    assert_contains "$MANIFEST" "$KEY="
done
printf '%s\n' "$MANIFEST" >"$TMP/host.manifest"

HOST_CODE=$(sh "$ROOT/adapter/retroarch.sh" host-code)
printf '%s\n' "$HOST_CODE" | grep -E '^192\.168\.1\.20-[0-9a-f]{12}$' >/dev/null \
    || fail "invalid host code: $HOST_CODE"

OUTPUT=$(sh "$ROOT/adapter/retroarch.sh" host)
assert_contains "$OUTPUT" "RGLINK_HOST_CODE=$HOST_CODE"
assert_line "$OUTPUT" "EXEC=$TMP/mock-retroarch"
assert_line "$OUTPUT" 'ARG_6=--host'
assert_contains "$OUTPUT" '--appendconfig'
assert_contains "$OUTPUT" '--port=55435'

OUTPUT=$(sh "$ROOT/adapter/retroarch.sh" join "$HOST_CODE")
assert_contains "$OUTPUT" '--connect=192.168.1.20'
assert_contains "$OUTPUT" "$TMP/game.gba"

OUTPUT=$(sh "$ROOT/adapter/retroarch.sh" verify "$TMP/host.manifest")
assert_contains "$OUTPUT" 'COMPATIBILITY=ok'

RGLINK_CONFIG="$TMP/other-rom.ini"
export RGLINK_CONFIG
assert_fails sh "$ROOT/adapter/retroarch.sh" join "$HOST_CODE"
assert_contains "$(cat "$TMP/expected-failure.log")" 'fingerprint mismatch'
assert_fails sh "$ROOT/adapter/retroarch.sh" verify "$TMP/host.manifest"
assert_contains "$(cat "$TMP/expected-failure.log")" 'compatibility mismatch in rom_sha256'
assert_fails sh "$ROOT/adapter/retroarch.sh" join '999.1.1.1-0123456789ab'
RGLINK_CONFIG="$TMP/embedded.ini"
export RGLINK_CONFIG

MOCK_NETPLAY=no
export MOCK_NETPLAY
assert_fails sh "$ROOT/adapter/retroarch.sh" check
assert_contains "$(cat "$TMP/expected-failure.log")" 'lacks Netplay support'
unset MOCK_NETPLAY

OUTPUT=$(sh "$ROOT/adapter/moonlight.sh" check)
assert_contains "$OUTPUT" 'MOONLIGHT_CHECK=ok'
OUTPUT=$(sh "$ROOT/adapter/moonlight.sh" stream 100.64.0.1)
assert_line "$OUTPUT" "EXEC=$TMP/mock-moonlight"
assert_line "$OUTPUT" 'ARG_1=stream'
assert_line "$OUTPUT" 'ARG_2=-width'
assert_line "$OUTPUT" 'ARG_3=640'
assert_line "$OUTPUT" 'ARG_4=-height'
assert_line "$OUTPUT" 'ARG_5=480'
assert_line "$OUTPUT" 'ARG_8=-bitrate'
assert_line "$OUTPUT" 'ARG_9=6000'
assert_line "$OUTPUT" 'ARG_10=-codec'
assert_line "$OUTPUT" 'ARG_11=h264'
assert_line "$OUTPUT" 'ARG_14=100.64.0.1'

OUTPUT=$(sh "$ROOT/adapter/moonlight.sh" pair 100.64.0.1)
assert_line "$OUTPUT" 'ARG_1=pair'
assert_line "$OUTPUT" 'ARG_2=100.64.0.1'
assert_fails sh "$ROOT/adapter/moonlight.sh" stream '-invalid-host'

RGLINK_CONFIG="$TMP/qt.ini"
export RGLINK_CONFIG
OUTPUT=$(sh "$ROOT/adapter/moonlight.sh" stream 100.64.0.1)
assert_line "$OUTPUT" 'ARG_2=--resolution'
assert_line "$OUTPUT" 'ARG_3=640x480'
assert_line "$OUTPUT" 'ARG_8=--video-codec'
assert_line "$OUTPUT" 'ARG_9=H.264'
assert_line "$OUTPUT" 'ARG_12=100.64.0.1'
assert_line "$OUTPUT" 'ARG_13=Desktop'

printf 'adapter integration tests: PASS\n'
