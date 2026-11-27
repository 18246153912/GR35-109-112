# 手柄转鼠标（电脑端）
# 用途：Moonlight 串流时，把掌机手柄映射成 Windows 鼠标
# 映射：右摇杆/左摇杆=移动指针，A=左键，B=右键，X=双击，十字上下=滚轮
# 停止：关闭本窗口即可

Add-Type -AssemblyName System.Windows.Forms

# 用 XboxTest 验证过的签名：int 返回值 + out 参数（比 uint/ref 更可靠）
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

[StructLayout(LayoutKind.Sequential)]
public struct XINPUT_GAMEPAD
{
    public ushort wButtons;
    public byte bLeftTrigger;
    public byte bRightTrigger;
    public short sThumbLX;
    public short sThumbLY;
    public short sThumbRX;
    public short sThumbRY;
}

[StructLayout(LayoutKind.Sequential)]
public struct XINPUT_STATE
{
    public uint dwPacketNumber;
    public XINPUT_GAMEPAD Gamepad;
}

public static class PadMouse
{
    [DllImport("xinput1_4.dll")]
    public static extern int XInputGetState(int PlayerIndex, out XINPUT_STATE pState);

    [DllImport("user32.dll")]
    public static extern bool SetCursorPos(int x, int y);

    [DllImport("user32.dll")]
    public static extern void mouse_event(uint dwFlags, uint dx, uint dy, int dwData, UIntPtr dwExtraInfo);

    public const uint LEFTDOWN = 0x0002;
    public const uint LEFTUP = 0x0004;
    public const uint RIGHTDOWN = 0x0008;
    public const uint RIGHTUP = 0x0010;
    public const uint WHEEL = 0x0800;
}
'@

$ErrorActionPreference = 'Stop'

# 日志（排查用）
$LOG = Join-Path $env:TEMP 'PadToMouse.log'
function Log([string]$m) {
    $line = ('{0} {1}' -f (Get-Date -Format 'HH:mm:ss'), $m)
    [Console]::WriteLine($m)
    try { Add-Content -Path $LOG -Value $line -Encoding UTF8 } catch { }
}

# XInput 按键位
$BTN_UP = 0x0001; $BTN_DOWN = 0x0002; $BTN_LEFT = 0x0004; $BTN_RIGHT = 0x0008
$BTN_A = 0x1000; $BTN_B = 0x2000; $BTN_X = 0x4000

$screen = [System.Windows.Forms.SystemInformation]::VirtualScreen
$minX = $screen.Left
$minY = $screen.Top
$maxX = $screen.Right - 1
$maxY = $screen.Bottom - 1

$deadzone = 0.18
$speed = 22.0          # 满推时每帧移动像素
$scrollStep = 120

$prevButtons = @(0, 0, 0, 0)
$slotInUse = @($false, $false, $false, $false)
$tick = 0

Log '手柄转鼠标已启动。'
Log '右摇杆/左摇杆=移动  A=左键  B=右键  X=双击  十字上下=滚轮'
Log '等待手柄…（串流开始后会自动生效）'
Log '关闭本窗口即停止。'

# 同时监听 Xbox 手柄 0~3 号槽位（串流会新建虚拟手柄，不一定在 0 号）
while ($true) {
    $activeCount = 0
    for ($slot = 0; $slot -lt 4; $slot++) {
    $state = New-Object XINPUT_STATE
    $rc = [PadMouse]::XInputGetState([int]$slot, [ref]$state)

    if ($rc -ne 0) {
        if ($slotInUse[$slot]) {
            Log "槽位$slot 手柄已断开"
            $slotInUse[$slot] = $false
        }
        $prevButtons[$slot] = 0
        continue
    }

    $activeCount++
    if (-not $slotInUse[$slot]) {
        Log "槽位$slot 手柄已连接，开始工作"
        $slotInUse[$slot] = $true
        $prevButtons[$slot] = 0
    }

    $gp = $state.Gamepad

    # 摇杆 -> 指针（取两个摇杆中偏移较大的一个）
    $lx = [Math]::Max(-1.0, [Math]::Min(1.0, $gp.sThumbLX / 32767.0))
    $ly = [Math]::Max(-1.0, [Math]::Min(1.0, $gp.sThumbLY / 32767.0))
    $rx = [Math]::Max(-1.0, [Math]::Min(1.0, $gp.sThumbRX / 32767.0))
    $ry = [Math]::Max(-1.0, [Math]::Min(1.0, $gp.sThumbRY / 32767.0))

    if ([Math]::Abs($rx) -lt [Math]::Abs($lx)) { $ux = $lx } else { $ux = $rx }
    if ([Math]::Abs($ry) -lt [Math]::Abs($ly)) { $uy = $ly } else { $uy = $ry }

    if ([Math]::Abs($ux) -gt $deadzone -or [Math]::Abs($uy) -gt $deadzone) {
        $pos = [System.Windows.Forms.Cursor]::Position
        $nx = [int]($pos.X + $ux * $speed)
        $ny = [int]($pos.Y - $uy * $speed)
        if ($nx -lt $minX) { $nx = $minX }
        if ($ny -lt $minY) { $ny = $minY }
        if ($nx -gt $maxX) { $nx = $maxX }
        if ($ny -gt $maxY) { $ny = $maxY }
        [PadMouse]::SetCursorPos($nx, $ny) | Out-Null
    }

    $btns = [int]$gp.wButtons

    # 记录输入（便于排查；只在有变化时写）
    if ($btns -ne $prevButtons[$slot]) {
        Log ("槽位$slot 按键=$btns 摇杆=({0:N2},{1:N2})" -f $ux, $uy)
    }

    # A 左键（按下瞬间）
    if (($btns -band $BTN_A) -and -not ($prevButtons[$slot] -band $BTN_A)) {
        [PadMouse]::mouse_event([PadMouse]::LEFTDOWN, 0, 0, 0, [UIntPtr]::Zero)
        [PadMouse]::mouse_event([PadMouse]::LEFTUP, 0, 0, 0, [UIntPtr]::Zero)
    }
    # B 右键
    if (($btns -band $BTN_B) -and -not ($prevButtons[$slot] -band $BTN_B)) {
        [PadMouse]::mouse_event([PadMouse]::RIGHTDOWN, 0, 0, 0, [UIntPtr]::Zero)
        [PadMouse]::mouse_event([PadMouse]::RIGHTUP, 0, 0, 0, [UIntPtr]::Zero)
    }
    # X 双击
    if (($btns -band $BTN_X) -and -not ($prevButtons[$slot] -band $BTN_X)) {
        [PadMouse]::mouse_event([PadMouse]::LEFTDOWN, 0, 0, 0, [UIntPtr]::Zero)
        [PadMouse]::mouse_event([PadMouse]::LEFTUP, 0, 0, 0, [UIntPtr]::Zero)
        Start-Sleep -Milliseconds 60
        [PadMouse]::mouse_event([PadMouse]::LEFTDOWN, 0, 0, 0, [UIntPtr]::Zero)
        [PadMouse]::mouse_event([PadMouse]::LEFTUP, 0, 0, 0, [UIntPtr]::Zero)
    }
    # 十字上下 -> 滚轮
    if (($btns -band $BTN_UP) -and -not ($prevButtons[$slot] -band $BTN_UP)) {
        [PadMouse]::mouse_event([PadMouse]::WHEEL, 0, 0, $scrollStep, [UIntPtr]::Zero)
    }
    if (($btns -band $BTN_DOWN) -and -not ($prevButtons[$slot] -band $BTN_DOWN)) {
        [PadMouse]::mouse_event([PadMouse]::WHEEL, 0, 0, (-$scrollStep), [UIntPtr]::Zero)
    }

    $prevButtons[$slot] = $btns
    }

    if ($activeCount -eq 0) {
        $tick++
        if (($tick % 10) -eq 0) { Log '槽位状态：无手柄' }
        Start-Sleep -Milliseconds 200
    } else {
        Start-Sleep -Milliseconds 16
    }
}

