#!/bin/sh
echo "=== 跨网对战脚本 ==="
ls -la /mnt/sdcard/ROMS/PORTS/ | grep -i "跨网\|对战\|netplay" 2>/dev/null
for f in /mnt/sdcard/ROMS/PORTS/跨网对战*.sh; do
    if [ -f "$f" ]; then
        echo "=====FILE: $(basename $f)====="
        cat "$f"
        echo "=====END: $(basename $f)====="
    fi
done
echo "=== autostart ==="
cat /mnt/mmc/anbernic/autostart 2>/dev/null
echo "=== ARCADE.csv 改后行 ==="
grep "kf2k5uni" /mnt/mmc/anbernic/autocores/ARCADE.csv 2>/dev/null
