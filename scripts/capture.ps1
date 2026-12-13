# 诊断固件串口抓日志（先跑本脚本，再让手柄拔插，日志在 docs\diag_log.txt）
# 用法：powershell -ExecutionPolicy Bypass -File scripts\capture.ps1 -Sec 60
param(
    [int]$Sec = 60,
    [string]$Out = ''
)

$ErrorActionPreference = 'Continue'
$root = Split-Path -Parent $PSScriptRoot
if (-not $Out) { $Out = Join-Path $root 'docs\diag_log.txt' }

# 自动找诊断固件的串口：VID CAFE / PID 4001
$com = $null
foreach ($d in Get-CimInstance Win32_PnPEntity | Where-Object { $_.Name -match '\(COM\d+\)' }) {
    if ($d.DeviceID -match 'VID_CAFE&PID_4001') { $com = [regex]::Match($d.Name, 'COM\d+').Value; break }
}
if (-not $com) {
    Write-Host '没有找到诊断固件串口（VID_CAFE/PID_4001），请先执行 Flash 诊断固件：flash.bat diag' -ForegroundColor Yellow
    Get-CimInstance Win32_PnPEntity | Where-Object { $_.Name -match '\(COM\d+\)' } |
        Select-Object Name, DeviceID | Format-Table -AutoSize
    exit 1
}

$p = New-Object System.IO.Ports.SerialPort $com, 115200, 'None', 8, 'One'
$p.ReadTimeout = 300
$p.DtrEnable = $true
try { $p.Open() } catch { Write-Host "打开 $com 失败：$($_.Exception.Message)" -ForegroundColor Red; exit 1 }

Remove-Item $Out -ErrorAction SilentlyContinue
$fs = New-Object System.IO.StreamWriter($Out, $true, [Text.Encoding]::UTF8)
Write-Host "采集 $com → $Out （$Sec 秒），现在请拔插手柄并按键…" -ForegroundColor Cyan

$sw = [Diagnostics.Stopwatch]::StartNew()
while ($sw.Elapsed.TotalSeconds -lt $Sec) {
    try {
        $s = $p.ReadExisting()
        if ($s) { $fs.Write($s); $fs.Flush(); Write-Host $s -NoNewline }
    } catch { }
    Start-Sleep -Milliseconds 25
}
try { $p.Close() } catch { }
$fs.Close()
Write-Host ''
Write-Host "完成，日志：$Out" -ForegroundColor Green
