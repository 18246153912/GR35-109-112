#!/bin/sh
set -u
SCRIPT_DIR=$(CDPATH= cd -P "$(dirname "$0")" && pwd) || exit 1
RGLINK_ROOT=$(CDPATH= cd -P "$SCRIPT_DIR/../.." && pwd) || exit 1
export RGLINK_ROOT

if [ -n "${RGLINK_LAUNCHER_BIN:-}" ]; then
    LAUNCHER=$RGLINK_LAUNCHER_BIN
else
    LAUNCHER=$RGLINK_ROOT/build/rglink
    if [ ! -x "$LAUNCHER" ] && [ -x "$RGLINK_ROOT/build/rglink-aarch64" ]; then
        LAUNCHER=$RGLINK_ROOT/build/rglink-aarch64
    fi
fi
if [ ! -x "$LAUNCHER" ]; then
    printf 'RGLINK: launcher is not executable: %s\n' "$LAUNCHER" >&2
    exit 1
fi
mkdir -p "$RGLINK_ROOT/runtime" || exit 1

RESTORE_FRONTEND=1
restore_frontend()
{
    STATUS=$?
    trap - EXIT HUP INT TERM
    if [ "$RESTORE_FRONTEND" -eq 1 ] && [ -n "${RGLINK_FRONTEND_START_SCRIPT:-}" ]; then
        /bin/sh "$RGLINK_FRONTEND_START_SCRIPT" || \
            printf 'RGLINK: frontend restore script failed\n' >&2
    fi
    exit "$STATUS"
}
trap restore_frontend EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

if [ -n "${RGLINK_FRONTEND_STOP_SCRIPT:-}" ]; then
    /bin/sh "$RGLINK_FRONTEND_STOP_SCRIPT" || exit 1
fi
"$LAUNCHER"
