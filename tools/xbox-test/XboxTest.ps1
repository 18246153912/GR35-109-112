# Xbox 手柄实时状态读取器
# 用法：在 112 串流 B、正在按摇杆时，在 B 上运行此脚本
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class XInput {
    [StructLayout(LayoutKind.Sequential)]
    public struct XINPUT_STATE {
        public uint dwPacketNumber;
        public XINPUT_GAMEPAD Gamepad;
    }
    [StructLayout(LayoutKind.Sequential)]
    public struct XINPUT_GAMEPAD {
        public ushort wButtons;
        public byte bLeftTrigger;
        public byte bRightTrigger;
        public short sThumbLX;
        public short sThumbLY;
        public short sThumbRX;
        public short sThumbRY;
    }
    [DllImport("xinput1_4.dll")]
    public static extern int XInputGetState(int PlayerIndex, out XINPUT_STATE pState);
}
"@

Write-Host "=== Xbox 手柄状态读取器 ==="
Write-Host "在 112 正在串流 B、正在按摇杆时运行此脚本"
Write-Host "按 Ctrl+C 退出`n"

while ($true) {
    foreach ($slot in 0,1,2,3) {
        $state = New-Object XInput+XINPUT_STATE
        $ret = [XInput]::XInputGetState($slot, [ref]$state)
        if ($ret -eq 0) {
            $gp = $state.Gamepad
            $btns = $gp.wButtons
            $L = "L=({0,6},{1,6})" -f $gp.sThumbLX, $gp.sThumbLY
            $R = "R=({0,6},{1,6})" -f $gp.sThumbRX, $gp.sThumbRY
            $btnsHex = "0x{0:X4}" -f $btns
            Write-Host "[$slot] OK $L $R LT=$($gp.bLeftTrigger) RT=$($gp.bRightTrigger) BTNS=$btnsHex" -ForegroundColor Green
        } else {
            Write-Host "[$slot] 无手柄 (ret=$ret)" -ForegroundColor DarkGray
        }
    }
    Start-Sleep -Milliseconds 500
    Write-Host "---"
}
