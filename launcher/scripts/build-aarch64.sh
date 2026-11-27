#!/bin/sh
set -u
SCRIPT_DIR=$(CDPATH= cd -P "$(dirname "$0")" && pwd) || exit 1
ROOT=$(CDPATH= cd -P "$SCRIPT_DIR/../.." && pwd) || exit 1
CC=${CC:-aarch64-linux-gnu-gcc}
CFLAGS=${CFLAGS:--O2 -std=c11 -Wall -Wextra -Wpedantic}
LDFLAGS=${LDFLAGS:-}
mkdir -p "$ROOT/build" || exit 1

# CC/CFLAGS/LDFLAGS 按构建工具惯例分词，项目路径始终独立引用。
$CC $CFLAGS -I"$ROOT/launcher/src" \
    "$ROOT/launcher/src/main.c" \
    "$ROOT/launcher/src/netplay.c" \
    "$ROOT/launcher/src/stream.c" \
    "$ROOT/launcher/src/process.c" \
    "$ROOT/launcher/src/protocol.c" \
    "$ROOT/launcher/src/ui.c" \
    -o "$ROOT/build/rglink-aarch64" $LDFLAGS || exit 1
$CC $CFLAGS -I"$ROOT/launcher/src" \
    "$ROOT/launcher/src/protocol.c" "$ROOT/launcher/tests/test_protocol.c" \
    -o "$ROOT/build/test-protocol-aarch64" $LDFLAGS || exit 1
printf 'Built %s and %s\n' "$ROOT/build/rglink-aarch64" "$ROOT/build/test-protocol-aarch64"
