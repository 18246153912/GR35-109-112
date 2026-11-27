#!/bin/sh
# 只读采集原厂系统能力；唯一写入位置是用户指定的探测日志目录。

set -u

SCRIPT_DIR=$(CDPATH= cd -P "$(dirname "$0")" && pwd)
OUT_DIR=${1:-${RGLINK_PROBE_OUT:-"$SCRIPT_DIR/output"}}

if ! mkdir -p "$OUT_DIR"; then
    printf 'ERROR: cannot create output directory: %s\n' "$OUT_DIR" >&2
    exit 1
fi
if [ ! -w "$OUT_DIR" ]; then
    printf 'ERROR: output directory is not writable: %s\n' "$OUT_DIR" >&2
    exit 1
fi

STAMP=$(date +%Y%m%d-%H%M%S 2>/dev/null || printf 'unknown-time')
LOG_FILE="$OUT_DIR/rg35xx-probe-$STAMP-$$.log"

section()
{
    printf '\n===== %s =====\n' "$1"
}

run()
{
    printf '$'
    printf ' %s' "$@"
    printf '\n'
    "$@" 2>&1
    printf '[exit=%s]\n' "$?"
}

run_optional()
{
    if command -v "$1" >/dev/null 2>&1; then
        run "$@"
    else
        printf 'not found: %s\n' "$1"
    fi
}

show_file()
{
    if [ -f "$1" ] && [ -r "$1" ]; then
        printf '\n--- %s ---\n' "$1"
        cat "$1"
    fi
}

show_path()
{
    if [ -e "$1" ] || [ -L "$1" ]; then
        ls -ld "$1" 2>&1
        if [ -f "$1" ] && [ -r "$1" ]; then
            file "$1" 2>/dev/null || true
        fi
    fi
}

show_version()
{
    label=$1
    shift
    if [ -x "$1" ]; then
        printf '\n--- %s version ---\n' "$label"
        if command -v timeout >/dev/null 2>&1; then
            timeout 5 "$@" 2>&1
        else
            "$@" 2>&1
        fi
        printf '[exit=%s]\n' "$?"
    fi
}

find_capabilities()
{
    root=$1
    [ -d "$root" ] || return 0
    find "$root" -maxdepth 5 \
        \( -iname '*retroarch*' -o -iname '*moonlight*' -o \
           -iname '*tailscale*' -o -iname '*mgba*' -o \
           -iname '*gpsp*' -o -iname '*gba*.so' \) \
        -print 2>/dev/null
}

hash_file()
{
    if [ -f "$1" ] && [ -r "$1" ]; then
        if command -v sha256sum >/dev/null 2>&1; then
            sha256sum "$1"
        elif command -v sha256 >/dev/null 2>&1; then
            sha256 "$1"
        else
            printf 'sha256 unavailable: %s\n' "$1"
        fi
    fi
}

{
    section "RGLink probe"
    printf 'schema=1\n'
    printf 'purpose=read-only stock firmware capability inventory\n'
    printf 'script_dir=%s\n' "$SCRIPT_DIR"
    printf 'output_dir=%s\n' "$OUT_DIR"
    run date
    run id
    run uname -a
    run getconf LONG_BIT

    section "Operating system and firmware"
    show_file /etc/os-release
    show_file /etc/version
    show_file /version
    show_file /etc/fw_version
    show_file /usr/share/anbernic/version
    printf '\n--- root directory ---\n'
    ls -la / 2>&1

    section "Mount flags and writable locations"
    show_file /proc/mounts
    for path in / /tmp /var/tmp /root /home /mnt /media /mnt/sdcard /mnt/extsd /mnt/SDCARD /mnt/SDCARD2; do
        if [ -e "$path" ]; then
            if [ -w "$path" ]; then writable=yes; else writable=no; fi
            printf 'path=%s writable=%s\n' "$path" "$writable"
        fi
    done

    section "Custom executable test on output filesystem"
    EXEC_TEST="$OUT_DIR/.rglink-arm64-exec-test"
    if cp /bin/true "$EXEC_TEST" 2>/dev/null && chmod 755 "$EXEC_TEST" 2>/dev/null; then
        if "$EXEC_TEST" >/dev/null 2>&1; then
            printf 'custom_executable_from_output=yes\n'
        else
            printf 'custom_executable_from_output=no\n'
        fi
        rm -f "$EXEC_TEST"
    else
        printf 'custom_executable_from_output=unavailable\n'
        rm -f "$EXEC_TEST"
    fi
    file /bin/true 2>/dev/null || true

    section "Available commands"
    for cmd in retroarch moonlight moonlight-embedded tailscale tailscaled wg wg-quick \
               ssh dropbear hostapd wpa_supplicant ip iw ifconfig ping sha256sum \
               SDL2-config sdl2-config gcc cc python3 busybox timeout; do
        if command -v "$cmd" >/dev/null 2>&1; then
            printf '%-20s %s\n' "$cmd" "$(command -v "$cmd")"
        else
            printf '%-20s %s\n' "$cmd" 'not found'
        fi
    done

    section "Program and core paths"
    for root in /usr /usr/local /opt /system /vendor /app /apps /mnt /media; do
        printf '\n--- search %s ---\n' "$root"
        find_capabilities "$root"
    done

    section "Common frontend and launcher locations"
    for path in /etc/init.d /etc/rc.local /etc/rc.d /usr/local/etc/init.d \
                /opt /app /apps /root /home /mnt /media \
                /mnt/sdcard /mnt/extsd /mnt/SDCARD /mnt/SDCARD2 \
                /mnt/SDCARD/Apps /mnt/SDCARD/Ports /mnt/SDCARD/Roms/PORTS \
                /mnt/extsd/Apps /mnt/extsd/Ports /mnt/extsd/Roms/PORTS; do
        if [ -e "$path" ]; then
            printf '\n--- %s ---\n' "$path"
            ls -la "$path" 2>&1
        fi
    done

    section "Binary versions"
    for cmd in retroarch moonlight moonlight-embedded; do
        BIN=$(command -v "$cmd" 2>/dev/null || true)
        [ -n "$BIN" ] && show_version "$cmd" "$BIN" --version
    done
    BIN=$(command -v tailscale 2>/dev/null || true)
    [ -n "$BIN" ] && show_version tailscale "$BIN" version
    BIN=$(command -v wg 2>/dev/null || true)
    [ -n "$BIN" ] && show_version wireguard "$BIN" --version

    section "Hashes of discovered executables and GBA cores"
    for root in /usr/bin /usr/local/bin /opt /system /vendor /app /apps /mnt /media; do
        [ -d "$root" ] || continue
        find "$root" -maxdepth 5 -type f \
            \( -name 'retroarch' -o -name 'moonlight' -o -name 'moonlight-embedded' -o \
               -iname '*mgba*.so' -o -iname '*gpsp*.so' -o -iname '*gba*.so' \) \
            -print 2>/dev/null | while IFS= read -r candidate; do
                hash_file "$candidate"
            done
    done

    section "Display, input and graphics libraries"
    for path in /dev/fb0 /dev/graphics/fb0 /dev/input /dev/dri /dev/mali /dev/umemory; do
        show_path "$path"
    done
    if [ -d /dev/input ]; then
        ls -la /dev/input 2>&1
        show_file /proc/bus/input/devices
    fi
    for root in /lib /usr/lib /usr/local/lib; do
        [ -d "$root" ] || continue
        find "$root" -maxdepth 4 \( -iname '*SDL2*' -o -iname '*libEGL*' -o -iname '*libGLES*' \) \
            -print 2>/dev/null
    done

    section "Network interfaces and routes"
    if command -v ip >/dev/null 2>&1; then
        ip -o link show 2>/dev/null | while IFS= read -r line; do
            # 仅保留接口名和状态，避免记录 MAC 地址。
            printf '%s\n' "$line" | cut -d: -f1-2
        done
        printf '\n--- IPv4 addresses ---\n'
        ip -o -4 addr show 2>/dev/null | while IFS= read -r line; do
            printf '%s\n' "$line" | cut -d' ' -f1-7
        done
        printf '\n--- routes ---\n'
        ip route show 2>&1
    elif command -v ifconfig >/dev/null 2>&1; then
        printf 'ip command unavailable; ifconfig exists at %s\n' "$(command -v ifconfig)"
        printf 'Run ifconfig locally only if address discovery fails; do not share MAC addresses.\n'
    fi
    show_file /proc/net/route
    show_file /proc/net/wireless

    section "Virtual networking capability"
    for path in /dev/net/tun /dev/tun /lib/modules /proc/modules; do
        show_path "$path"
    done
    if [ -r /proc/modules ]; then
        cut -d' ' -f1 /proc/modules
    fi

    section "Relevant configuration metadata (contents withheld)"
    for root in /root /home /etc /opt /mnt /media; do
        [ -d "$root" ] || continue
        find "$root" -maxdepth 5 -type f \
            \( -iname 'retroarch.cfg' -o -iname '*moonlight*.conf' -o \
               -iname '*moonlight*.ini' -o -iname '*netplay*.cfg' \) \
            -print 2>/dev/null | while IFS= read -r candidate; do
                ls -l "$candidate" 2>&1
                hash_file "$candidate"
            done
    done

    section "Probe complete"
    printf 'No passwords, private keys, pairing certificates, authentication tokens or full configuration contents were collected.\n'
} >"$LOG_FILE" 2>&1

STATUS=$?
printf 'RGLINK_PROBE_LOG=%s\n' "$LOG_FILE"
exit "$STATUS"
