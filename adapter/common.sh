#!/bin/sh
# 适配层共享函数。配置文件按普通 key=value 解析，绝不 source 配置内容。

ADAPTER_DIR=$(CDPATH= cd -P "$(dirname "$0")" && pwd)
RGLINK_ROOT=$(CDPATH= cd -P "$ADAPTER_DIR/.." && pwd)
CR_CHAR=$(printf '\r')

fail()
{
    printf 'ERROR: %s\n' "$*" >&2
    exit 1
}

config_load_file()
{
    [ -f "$1" ] || return 0
    while IFS='=' read -r cfg_key cfg_value || [ -n "${cfg_key:-}" ]; do
        cfg_value=${cfg_value%"$CR_CHAR"}
        case "$cfg_key" in
            ''|'#'*) continue ;;
            RETROARCH_BIN) RETROARCH_BIN=$cfg_value ;;
            RETROARCH_CONFIG) RETROARCH_CONFIG=$cfg_value ;;
            GBA_CORE) GBA_CORE=$cfg_value ;;
            GBA_ROM) GBA_ROM=$cfg_value ;;
            GBA_BIOS) GBA_BIOS=$cfg_value ;;
            CORE_OPTIONS_FILE) CORE_OPTIONS_FILE=$cfg_value ;;
            NETPLAY_PORT) NETPLAY_PORT=$cfg_value ;;
            LAN_INTERFACE) LAN_INTERFACE=$cfg_value ;;
            MOONLIGHT_BIN) MOONLIGHT_BIN=$cfg_value ;;
            MOONLIGHT_FLAVOR) MOONLIGHT_FLAVOR=$cfg_value ;;
            MOONLIGHT_CONFIG) MOONLIGHT_CONFIG=$cfg_value ;;
            MOONLIGHT_KEY_DIR) MOONLIGHT_KEY_DIR=$cfg_value ;;
            MOONLIGHT_MAPPING) MOONLIGHT_MAPPING=$cfg_value ;;
            MOONLIGHT_PLATFORM) MOONLIGHT_PLATFORM=$cfg_value ;;
            STREAM_HOST) STREAM_HOST=$cfg_value ;;
            STREAM_APP) STREAM_APP=$cfg_value ;;
            STREAM_WIDTH) STREAM_WIDTH=$cfg_value ;;
            STREAM_HEIGHT) STREAM_HEIGHT=$cfg_value ;;
            STREAM_FPS) STREAM_FPS=$cfg_value ;;
            STREAM_BITRATE) STREAM_BITRATE=$cfg_value ;;
            *) printf 'WARNING: ignoring unknown config key: %s\n' "$cfg_key" >&2 ;;
        esac
    done < "$1"
}

# 先加载默认值，再加载本机配置；RGLINK_CONFIG 可用于测试或指定另一份配置。
config_load_file "$RGLINK_ROOT/config/defaults.ini"
[ -f "$RGLINK_ROOT/config/device.ini" ] && config_load_file "$RGLINK_ROOT/config/device.ini"
[ -n "${RGLINK_CONFIG:-}" ] && config_load_file "$RGLINK_CONFIG"

resolve_executable()
{
    [ -n "$1" ] || fail 'executable path is empty; fill config/device.ini from the probe log'
    if [ -x "$1" ]; then
        RESOLVED_EXECUTABLE=$1
    elif command -v "$1" >/dev/null 2>&1; then
        RESOLVED_EXECUTABLE=$(command -v "$1")
    else
        fail "executable not found or not executable: $1"
    fi
}

require_readable_file()
{
    [ -n "$1" ] || fail "$2 is empty; fill config/device.ini from the probe log"
    [ -f "$1" ] && [ -r "$1" ] || fail "$2 is not a readable file: $1"
}

validate_port()
{
    case "$1" in
        ''|*[!0-9]*) fail "invalid TCP port: $1" ;;
    esac
    [ "$1" -ge 1 ] && [ "$1" -le 65535 ] || fail "TCP port out of range: $1"
}

validate_ipv4()
{
    [ -n "$1" ] || return 1
    OLD_IFS=$IFS
    IFS='.'
    # 禁用通配符展开，避免异常输入被解释为文件路径。
    set -f
    set -- $1
    set +f
    IFS=$OLD_IFS
    [ "$#" -eq 4 ] || return 1
    for OCTET in "$@"; do
        case "$OCTET" in
            ''|*[!0-9]*) return 1 ;;
        esac
        [ "$OCTET" -le 255 ] || return 1
    done
    return 0
}

validate_stream_host()
{
    [ -n "$1" ] || fail 'stream host is empty'
    case "$1" in
        -*|*[!A-Za-z0-9._-]*) fail "invalid stream host: $1" ;;
    esac
}

hash_file()
{
    require_readable_file "$1" 'file to hash'
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$1" | cut -d' ' -f1
    elif command -v sha256 >/dev/null 2>&1; then
        sha256 "$1" | cut -d' ' -f1
    elif command -v openssl >/dev/null 2>&1; then
        openssl dgst -sha256 "$1" | cut -d' ' -f2
    else
        fail 'sha256sum, sha256 or openssl is required for compatibility checks'
    fi
}

hash_text()
{
    if command -v sha256sum >/dev/null 2>&1; then
        printf '%s' "$1" | sha256sum | cut -d' ' -f1
    elif command -v sha256 >/dev/null 2>&1; then
        printf '%s' "$1" | sha256 | cut -d' ' -f1
    elif command -v openssl >/dev/null 2>&1; then
        printf '%s' "$1" | openssl dgst -sha256 | cut -d' ' -f2
    else
        fail 'no SHA-256 implementation found'
    fi
}

optional_file_hash()
{
    if [ -n "$1" ]; then
        require_readable_file "$1" "$2"
        hash_file "$1"
    else
        printf '\n'
    fi
}

program_version()
{
    if command -v timeout >/dev/null 2>&1; then
        timeout 5 "$1" --version 2>&1
    else
        "$1" --version 2>&1
    fi
}

local_ipv4()
{
    if [ -n "${HOST_ADDRESS_OVERRIDE:-}" ]; then
        validate_ipv4 "$HOST_ADDRESS_OVERRIDE" || fail "invalid HOST_ADDRESS_OVERRIDE: $HOST_ADDRESS_OVERRIDE"
        printf '%s\n' "$HOST_ADDRESS_OVERRIDE"
        return 0
    fi
    command -v ip >/dev/null 2>&1 || fail 'ip command is required to discover the hotspot address'
    if [ -n "${LAN_INTERFACE:-}" ]; then
        ADDRESS=$(ip -o -4 addr show dev "$LAN_INTERFACE" 2>/dev/null | awk '$4 != "" {sub(/\/.*/, "", $4); print $4; exit}')
    else
        ADDRESS=$(ip -o -4 addr show scope global 2>/dev/null | awk '$2 ~ /^wlan/ {sub(/\/.*/, "", $4); print $4; exit}')
        if [ -z "$ADDRESS" ]; then
            ADDRESS=$(ip -o -4 addr show scope global 2>/dev/null | awk '$2 != "lo" {sub(/\/.*/, "", $4); print $4; exit}')
        fi
    fi
    validate_ipv4 "$ADDRESS" || fail 'no usable IPv4 address found; check hotspot connection or LAN_INTERFACE'
    printf '%s\n' "$ADDRESS"
}

print_and_maybe_exec()
{
    if [ "${RGLINK_DRY_RUN:-0}" = '1' ]; then
        printf 'EXEC=%s\n' "$1"
        ARG_INDEX=0
        shift
        for COMMAND_ARG in "$@"; do
            ARG_INDEX=$((ARG_INDEX + 1))
            printf 'ARG_%s=%s\n' "$ARG_INDEX" "$COMMAND_ARG"
        done
        return 0
    fi
    exec "$@"
}
