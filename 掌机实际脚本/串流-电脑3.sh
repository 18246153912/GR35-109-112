#!/bin/sh
# 串流到电脑 3（改电脑：编辑同目录 串流电脑.txt 对应行）
exec >/tmp/ml.log 2>&1
IDX=3
PORTS=/mnt/sdcard/ROMS/PORTS
CFG_TXT="$PORTS/串流电脑.txt"
ML=/mnt/data/rglink/moonlight
export LD_LIBRARY_PATH=/mnt/vendor/lib:$LD_LIBRARY_PATH

LINE=$(grep -v '^[[:space:]]*#' "$CFG_TXT" 2>/dev/null | grep -v '^[[:space:]]*$' | sed -n "${IDX}p")
if [ -z "$LINE" ]; then
    echo "未配置电脑$IDX，请编辑 $CFG_TXT"
    sleep 3
    exit 1
fi
IP=${LINE#*|}

# 手柄映射（必须，否则 Sunshine 不会创建虚拟手柄）
export SDL_GAMECONTROLLERCONFIG='19000000010000000100000000010000,ANBERNIC-keys,a:b0,b:b1,x:b3,y:b2,back:b6,start:b7,leftshoulder:b4,rightshoulder:b5,lefttrigger:b10,righttrigger:b11,leftstick:b9,rightstick:b12,dpup:h0.1,dpright:h0.2,dpdown:h0.4,dpleft:h0.8,leftx:a0,lefty:a1,rightx:a2,righty:a3,guide:b8,platform:Linux,'

# 组合键退出：L1+R1+Select 同时按住
(
    tl=0; tr=0; sel=0
    evtest /dev/input/event1 2>/dev/null | while IFS= read -r line; do
        case "$line" in
            *"code 308 (BTN_WEST), value 1"*) tl=1 ;;
            *"code 308 (BTN_WEST), value 0"*) tl=0 ;;
            *"code 309 (BTN_Z), value 1"*) tr=1 ;;
            *"code 309 (BTN_Z), value 0"*) tr=0 ;;
            *"code 310 (BTN_TL), value 1"*) sel=1 ;;
            *"code 310 (BTN_TL), value 0"*) sel=0 ;;
            *) continue ;;
        esac
        echo "组合键事件: $line"
        if [ "$tl" = 1 ] && [ "$tr" = 1 ] && [ "$sel" = 1 ]; then
            MPID=$(pgrep -x moonlight | head -1)
            [ -z "$MPID" ] && MPID=$(pgrep -f "moonlight stream" | head -1)
            echo "检测到 L1+R1+Select，退出串流 (pid=$MPID)"
            [ -n "$MPID" ] && kill -INT "$MPID" 2>/dev/null
            sleep 4
            [ -n "$MPID" ] && kill -TERM "$MPID" 2>/dev/null
            break
        fi
    done
) &
WATCH=$!

stdbuf -oL -eL moonlight stream -config "$ML/$IP.conf" -mapping "$ML/gp.txt" \
    -width 640 -height 480 -fps 30 -bitrate 6000 -codec h264 -app Desktop "$IP"

echo "串流已结束，返回菜单"
kill $WATCH 2>/dev/null
pkill -x evtest 2>/dev/null
sleep 1
exit 0
