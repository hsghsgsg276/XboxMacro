# 手柄读数检测 —— 直接调用 Windows XInput，看到的就是游戏看到的东西
# 用法：双击 checkpad.bat，或 powershell -ExecutionPolicy Bypass -File scripts\checkpad.ps1

Add-Type -Language CSharp @"
using System;
using System.Runtime.InteropServices;
public class XI {
    [StructLayout(LayoutKind.Sequential)]
    public struct GAMEPAD {
        public ushort wButtons;
        public byte bLeftTrigger;
        public byte bRightTrigger;
        public short sThumbLX;
        public short sThumbLY;
        public short sThumbRX;
        public short sThumbRY;
    }
    [StructLayout(LayoutKind.Sequential)]
    public struct STATE {
        public uint dwPacketNumber;
        public GAMEPAD Gamepad;
    }
    [DllImport("xinput1_4.dll")]
    public static extern uint XInputGetState(uint dwUserIndex, ref STATE pState);
}
"@

$names = @{
    0x0001='十字上'; 0x0002='十字下'; 0x0004='十字左'; 0x0008='十字右'
    0x0010='START'; 0x0020='BACK'; 0x0040='L3'; 0x0080='R3'
    0x0100='LB'; 0x0200='RB'; 0x1000='A'; 0x2000='B'; 0x4000='X'; 0x8000='Y'
}

Write-Host "按 Ctrl+C 退出`n"
$st = New-Object XI+STATE
while ($true) {
    $r = [XI]::XInputGetState(0, [ref]$st)
    if ($r -eq 0) {
        $b = $st.Gamepad.wButtons
        $pressed = ($names.Keys | Where-Object { $b -band $_ } | ForEach-Object { $names[$_] }) -join '+'
        if (-not $pressed) { $pressed = '-' }
        $line = "包号 {0,7}  按键 {1,-16} LT {2,3} RT {3,3}  左摇杆 {4,6},{5,6}  右摇杆 {6,6},{7,6}" -f `
            $st.dwPacketNumber, $pressed, $st.Gamepad.bLeftTrigger, $st.Gamepad.bRightTrigger, `
            $st.Gamepad.sThumbLX, $st.Gamepad.sThumbLY, $st.Gamepad.sThumbRX, $st.Gamepad.sThumbRY
        Write-Host "`r$line" -NoNewline
    } else {
        Write-Host "`r[XInput 0] 没检测到手柄（错误码 $r），换一个 USB 口或看看设备管理器  " -NoNewline
    }
    Start-Sleep -Milliseconds 60
}
