#!/bin/sh
# 用法：moonlight.sh check|pair <主机>|stream [主机]

set -u
SCRIPT_DIR=$(CDPATH= cd -P "$(dirname "$0")" && pwd)
. "$SCRIPT_DIR/common.sh"

moonlight_check()
{
    resolve_executable "$MOONLIGHT_BIN"
    MOONLIGHT_BIN=$RESOLVED_EXECUTABLE
    case "$MOONLIGHT_FLAVOR" in
        qt|embedded) ;;
        '') fail 'MOONLIGHT_FLAVOR is empty; set qt or embedded after inspecting probe results' ;;
        *) fail "unsupported MOONLIGHT_FLAVOR: $MOONLIGHT_FLAVOR" ;;
    esac
    for NUMBER in "$STREAM_WIDTH" "$STREAM_HEIGHT" "$STREAM_FPS" "$STREAM_BITRATE"; do
        case "$NUMBER" in
            ''|*[!0-9]*) fail "stream dimensions, FPS and bitrate must be positive integers" ;;
        esac
        [ "$NUMBER" -gt 0 ] || fail 'stream dimensions, FPS and bitrate must be greater than zero'
    done
    [ -z "$MOONLIGHT_CONFIG" ] || require_readable_file "$MOONLIGHT_CONFIG" 'MOONLIGHT_CONFIG'
    if [ -n "$MOONLIGHT_KEY_DIR" ]; then
        [ -d "$MOONLIGHT_KEY_DIR" ] || fail "MOONLIGHT_KEY_DIR is not a directory: $MOONLIGHT_KEY_DIR"
    fi
    [ -z "$MOONLIGHT_MAPPING" ] || require_readable_file "$MOONLIGHT_MAPPING" 'MOONLIGHT_MAPPING'
    [ -n "$STREAM_APP" ] || fail 'STREAM_APP is empty'
}

moonlight_stream()
{
    HOST=${1:-$STREAM_HOST}
    validate_stream_host "$HOST"

    if [ "$MOONLIGHT_FLAVOR" = 'qt' ]; then
        set -- "$MOONLIGHT_BIN" stream \
            --resolution "${STREAM_WIDTH}x${STREAM_HEIGHT}" \
            --fps "$STREAM_FPS" --bitrate "$STREAM_BITRATE" \
            --video-codec H.264 --video-decoder auto \
            "$HOST" "$STREAM_APP"
    else
        set -- "$MOONLIGHT_BIN" stream \
            -width "$STREAM_WIDTH" -height "$STREAM_HEIGHT" \
            -fps "$STREAM_FPS" -bitrate "$STREAM_BITRATE" \
            -codec h264 -app "$STREAM_APP"
        [ -n "${MOONLIGHT_REMOTE:-}" ] && set -- "$@" -remote "$MOONLIGHT_REMOTE"
        [ -z "$MOONLIGHT_CONFIG" ] || set -- "$@" -config "$MOONLIGHT_CONFIG"
        [ -z "$MOONLIGHT_KEY_DIR" ] || set -- "$@" -keydir "$MOONLIGHT_KEY_DIR"
        [ -z "$MOONLIGHT_MAPPING" ] || set -- "$@" -mapping "$MOONLIGHT_MAPPING"
        [ -z "$MOONLIGHT_PLATFORM" ] || set -- "$@" -platform "$MOONLIGHT_PLATFORM"
        set -- "$@" "$HOST"
    fi
    print_and_maybe_exec "$@"
}

moonlight_pair()
{
    HOST=$1
    validate_stream_host "$HOST"
    if [ "$MOONLIGHT_FLAVOR" = 'qt' ]; then
        set -- "$MOONLIGHT_BIN" pair "$HOST"
    else
        set -- "$MOONLIGHT_BIN" pair
        [ -z "$MOONLIGHT_CONFIG" ] || set -- "$@" -config "$MOONLIGHT_CONFIG"
        [ -z "$MOONLIGHT_KEY_DIR" ] || set -- "$@" -keydir "$MOONLIGHT_KEY_DIR"
        [ -z "$MOONLIGHT_MAPPING" ] || set -- "$@" -mapping "$MOONLIGHT_MAPPING"
        [ -z "$MOONLIGHT_PLATFORM" ] || set -- "$@" -platform "$MOONLIGHT_PLATFORM"
        set -- "$@" "$HOST"
    fi
    print_and_maybe_exec "$@"
}

ACTION=${1:-check}
case "$ACTION" in
    check)
        moonlight_check
        printf 'MOONLIGHT_CHECK=ok\n'
        ;;
    pair)
        moonlight_check
        [ "$#" -eq 2 ] || fail 'usage: moonlight.sh pair <host>'
        moonlight_pair "$2"
        ;;
    stream)
        moonlight_check
        [ "$#" -le 2 ] || fail 'usage: moonlight.sh stream [host]'
        moonlight_stream "${2:-}"
        ;;
    *)
        fail 'usage: moonlight.sh check|pair <host>|stream [host]'
        ;;
esac
