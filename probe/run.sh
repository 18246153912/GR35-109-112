#!/bin/sh
# 从 TF 卡上的 Ports/Apps 入口或 SSH 执行本脚本。

set -u
SCRIPT_DIR=$(CDPATH= cd -P "$(dirname "$0")" && pwd)
OUT_DIR=${RGLINK_PROBE_OUT:-"$SCRIPT_DIR/output"}

printf 'RGLink RG35XX Pro read-only probe\n'
printf 'Output: %s\n' "$OUT_DIR"
printf 'The script changes no system settings.\n\n'

if ! mkdir -p "$OUT_DIR" 2>/dev/null; then
    printf 'ERROR: cannot create output directory.\n' >&2
    printf 'Copy the probe folder to a writable TF card and run it again.\n' >&2
    exit 1
fi

sh "$SCRIPT_DIR/collect.sh" "$OUT_DIR"
STATUS=$?
if [ "$STATUS" -eq 0 ]; then
    printf '\nProbe finished. Keep the generated log for the next implementation step.\n'
else
    printf '\nProbe finished with errors. Keep the generated log for diagnosis.\n'
fi
exit "$STATUS"
