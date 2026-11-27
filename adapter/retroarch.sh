#!/bin/sh
# 用法：retroarch.sh check|manifest|host-code|verify <清单>|host|join <IP-指纹>

set -u
SCRIPT_DIR=$(CDPATH= cd -P "$(dirname "$0")" && pwd)
. "$SCRIPT_DIR/common.sh"

# 允许启动器通过环境变量覆盖 ROM/核心，支持 GBA/MAME/其他模拟器
# RGLINK_CORE 和 RGLINK_ROM 优先于 config 中的 GBA_CORE/GBA_ROM
if [ -n "${RGLINK_CORE:-}" ]; then
    ACTIVE_CORE=$RGLINK_CORE
else
    ACTIVE_CORE=$GBA_CORE
fi
if [ -n "${RGLINK_ROM:-}" ]; then
    ACTIVE_ROM=$RGLINK_ROM
else
    ACTIVE_ROM=$GBA_ROM
fi

retroarch_check()
{
    resolve_executable "$RETROARCH_BIN"
    RETROARCH_BIN=$RESOLVED_EXECUTABLE
    require_readable_file "$ACTIVE_CORE" 'CORE'
    require_readable_file "$ACTIVE_ROM" 'ROM'
    [ -z "$RETROARCH_CONFIG" ] || require_readable_file "$RETROARCH_CONFIG" 'RETROARCH_CONFIG'
    [ -z "$GBA_BIOS" ] || require_readable_file "$GBA_BIOS" 'GBA_BIOS'
    [ -z "$CORE_OPTIONS_FILE" ] || require_readable_file "$CORE_OPTIONS_FILE" 'CORE_OPTIONS_FILE'
    validate_port "$NETPLAY_PORT"

    if [ "${RGLINK_SKIP_FEATURE_CHECK:-0}" != '1' ]; then
        if command -v timeout >/dev/null 2>&1; then
            FEATURES=$(timeout 5 "$RETROARCH_BIN" --features 2>/dev/null || true)
        else
            FEATURES=$("$RETROARCH_BIN" --features 2>/dev/null || true)
        fi
        if [ -n "$FEATURES" ]; then
            NETPLAY_FEATURE=$(printf '%s\n' "$FEATURES" | awk 'tolower($0) ~ /netplay/ {print; exit}')
            if [ -n "$NETPLAY_FEATURE" ]; then
                printf '%s\n' "$NETPLAY_FEATURE" | awk 'tolower($0) ~ /(yes|true|enabled|支持)/ {found=1} END {exit found ? 0 : 1}' \
                    || fail "this RetroArch build lacks Netplay support: $NETPLAY_FEATURE"
            else
                printf 'WARNING: RetroArch feature output does not mention Netplay; verify --help on the device.\n' >&2
            fi
        else
            printf 'WARNING: unable to read RetroArch features; Netplay support remains unverified.\n' >&2
        fi
    fi
}

retroarch_manifest()
{
    RETROARCH_VERSION=$(program_version "$RETROARCH_BIN" | tr '\r\n' ' ' | cut -c1-240)
    [ -n "$RETROARCH_VERSION" ] || RETROARCH_VERSION='unknown'
    RETROARCH_SHA256=$(hash_file "$RETROARCH_BIN")
    CORE_SHA256=$(hash_file "$ACTIVE_CORE")
    ROM_SHA256=$(hash_file "$ACTIVE_ROM")
    BIOS_SHA256=$(optional_file_hash "$GBA_BIOS" 'GBA_BIOS')
    CORE_OPTIONS_SHA256=$(optional_file_hash "$CORE_OPTIONS_FILE" 'CORE_OPTIONS_FILE')
    FINGERPRINT_SOURCE=$(printf 'v=%s\nra=%s\nc=%s\nr=%s\nb=%s\no=%s\n' \
        "$RETROARCH_VERSION" "$RETROARCH_SHA256" "$CORE_SHA256" "$ROM_SHA256" "$BIOS_SHA256" "$CORE_OPTIONS_SHA256")
    COMPATIBILITY_FINGERPRINT=$(hash_text "$FINGERPRINT_SOURCE" | cut -c1-12)

    printf 'format=1\n'
    printf 'retroarch_version=%s\n' "$RETROARCH_VERSION"
    printf 'retroarch_sha256=%s\n' "$RETROARCH_SHA256"
    printf 'core_sha256=%s\n' "$CORE_SHA256"
    printf 'rom_sha256=%s\n' "$ROM_SHA256"
    printf 'bios_sha256=%s\n' "$BIOS_SHA256"
    printf 'core_options_sha256=%s\n' "$CORE_OPTIONS_SHA256"
    printf 'fingerprint=%s\n' "$COMPATIBILITY_FINGERPRINT"
}

manifest_value()
{
    MANIFEST_FILE=$1
    WANTED_KEY=$2
    while IFS='=' read -r MANIFEST_KEY MANIFEST_VALUE || [ -n "${MANIFEST_KEY:-}" ]; do
        MANIFEST_VALUE=${MANIFEST_VALUE%"$CR_CHAR"}
        if [ "$MANIFEST_KEY" = "$WANTED_KEY" ]; then
            printf '%s\n' "$MANIFEST_VALUE"
            return 0
        fi
    done < "$MANIFEST_FILE"
    return 1
}

retroarch_verify()
{
    EXPECTED_MANIFEST=$1
    require_readable_file "$EXPECTED_MANIFEST" 'host compatibility manifest'
    EXPECTED_FORMAT=$(manifest_value "$EXPECTED_MANIFEST" 'format') || fail 'host manifest has no format'
    [ "$EXPECTED_FORMAT" = '1' ] || fail "unsupported host manifest format: $EXPECTED_FORMAT"

    CURRENT_MANIFEST=$(retroarch_manifest)
    for KEY in retroarch_version retroarch_sha256 core_sha256 rom_sha256 bios_sha256 core_options_sha256 fingerprint; do
        EXPECTED_VALUE=$(manifest_value "$EXPECTED_MANIFEST" "$KEY") || fail "host manifest lacks $KEY"
        CURRENT_VALUE=$(printf '%s\n' "$CURRENT_MANIFEST" | while IFS='=' read -r CURRENT_KEY CURRENT_VALUE; do
            [ "$CURRENT_KEY" = "$KEY" ] && printf '%s\n' "$CURRENT_VALUE" && break
        done)
        [ "$EXPECTED_VALUE" = "$CURRENT_VALUE" ] || fail "compatibility mismatch in $KEY"
    done
    printf 'COMPATIBILITY=ok\n'
}

retroarch_host_code()
{
    HOST_IP=$(local_ipv4)
    COMPATIBILITY_FINGERPRINT=$(retroarch_manifest | manifest_value_from_stdin_fingerprint)
    printf '%s-%s\n' "$HOST_IP" "$COMPATIBILITY_FINGERPRINT"
}

# 避免把多行清单写入临时文件；供 host-code 的管道调用。
manifest_value_from_stdin_fingerprint()
{
    while IFS='=' read -r STDIN_KEY STDIN_VALUE; do
        [ "$STDIN_KEY" = 'fingerprint' ] && printf '%s\n' "$STDIN_VALUE" && break
    done
}

split_host_code()
{
    HOST_CODE=$1
    HOST_IP=${HOST_CODE%-*}
    EXPECTED_FINGERPRINT=${HOST_CODE##*-}
    validate_ipv4 "$HOST_IP" || fail "invalid host code or IPv4 address: $HOST_CODE"
    case "$EXPECTED_FINGERPRINT" in
        ''|*[!0-9a-f]*) fail 'host code must end with a 12-character lowercase SHA-256 fingerprint' ;;
    esac
    [ "${#EXPECTED_FINGERPRINT}" -eq 12 ] || fail 'host fingerprint must contain exactly 12 hexadecimal characters'
}

retroarch_launch()
{
    MODE=$1
    HOST_TO_JOIN=${2:-}
    set -- "$RETROARCH_BIN" -L "$ACTIVE_CORE"
    [ -z "$RETROARCH_CONFIG" ] || set -- "$@" --config "$RETROARCH_CONFIG"
    set -- "$@" --appendconfig "$SCRIPT_DIR/netplay-local.cfg" --port="$NETPLAY_PORT"
    if [ "$MODE" = 'host' ]; then
        set -- "$@" --host
    else
        set -- "$@" --connect="$HOST_TO_JOIN"
    fi
    set -- "$@" "$ACTIVE_ROM"
    print_and_maybe_exec "$@"
}

ACTION=${1:-check}
case "$ACTION" in
    check)
        retroarch_check
        printf 'RETROARCH_CHECK=ok\n'
        ;;
    manifest)
        retroarch_check
        retroarch_manifest
        ;;
    host-code)
        retroarch_check
        retroarch_host_code
        ;;
    verify)
        retroarch_check
        [ "$#" -eq 2 ] || fail 'usage: retroarch.sh verify <host-manifest>'
        retroarch_verify "$2"
        ;;
    host)
        retroarch_check
        HOST_CODE=$(retroarch_host_code)
        printf 'RGLINK_HOST_CODE=%s\n' "$HOST_CODE"
        retroarch_launch host
        ;;
    join)
        retroarch_check
        [ "$#" -eq 2 ] || fail 'usage: retroarch.sh join <IPv4-fingerprint>'
        split_host_code "$2"
        CURRENT_FINGERPRINT=$(retroarch_manifest | manifest_value_from_stdin_fingerprint)
        [ "$CURRENT_FINGERPRINT" = "$EXPECTED_FINGERPRINT" ] \
            || fail "compatibility fingerprint mismatch: local=$CURRENT_FINGERPRINT host=$EXPECTED_FINGERPRINT"
        retroarch_launch join "$HOST_IP"
        ;;
    *)
        fail 'usage: retroarch.sh check|manifest|host-code|verify <manifest>|host|join <IP-fingerprint>'
        ;;
esac
