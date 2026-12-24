# ============================================================
#  Xbox 宏盒子 —— 一键下载绿色工具链（免安装，全部解压即用）
#  用法：powershell -ExecutionPolicy Bypass -File scripts\setup-toolchain.ps1
#  结果：tools\ 下得到 cmake / ninja / gcc / pico-sdk / pio_usb / tusb_xinput
# ============================================================
param(
    [switch]$Force   # 重新下载已存在的包
)

$ErrorActionPreference = 'Continue'

$root = Split-Path -Parent $PSScriptRoot
$tool = Join-Path $root 'tools'
$dl   = Join-Path $tool '_dl'
$log  = Join-Path $dl 'setup.log'

New-Item -ItemType Directory -Force -Path $dl | Out-Null

function Log($m) {
    $line = "[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $m
    Add-Content -LiteralPath $log -Value $line -Encoding UTF8
    Write-Host $line
}

function Get-File($name, $url, [int]$MinBytes = 50000) {
    $out = Join-Path $dl $name
    if (-not $Force -and (Test-Path $out) -and ((Get-Item $out).Length -gt $MinBytes)) {
        Log "已存在 $name"; return $true
    }
    Log "下载 $name ..."
    $tries = @("https://ghfast.top/$url", "https://gh-proxy.com/$url", $url)
    foreach ($t in $tries) {
        if (Test-Path "$out.part") { Remove-Item -Force "$out.part" }
        & curl.exe -f -L --retry 2 --retry-delay 2 --connect-timeout 15 -s -o "$out.part" $t
        # 检查 HTTP 404 返回的 HTML 错误页，避免把错误页当成 zip
        if (Test-Path "$out.part") {
            $head = [System.IO.File]::ReadAllBytes("$out.part")[0..([math]::Min(3, (Get-Item "$out.part").Length - 1))]
            if ($head[0] -ne 0x50 -or $head[1] -ne 0x4B) {
                Remove-Item -Force "$out.part"
                continue
            }
        }
        if ((Test-Path "$out.part") -and ((Get-Item "$out.part").Length -gt $MinBytes)) {
            Move-Item -Force "$out.part" $out
            Log ("完成 $name  " + [math]::Round((Get-Item $out).Length / 1MB, 1) + " MB")
            return $true
        }
    }
    Log "失败 $name（换网络或挂代理后重跑本脚本）"
    return $false
}

function UnzipTo($zip, $dest) {
    if (-not (Test-Path $zip)) { return }
    New-Item -ItemType Directory -Force -Path $dest | Out-Null
    & tar.exe -xf $zip -C $dest 2>&1 | Out-Null
}

function UnzipSingle($zip, $tmp, $target) {
    UnzipTo $zip (Join-Path $tool $tmp)
    $d = Get-ChildItem (Join-Path $tool $tmp) -Directory | Select-Object -First 1
    if ($d) { Move-Item $d.FullName $target }
    Remove-Item -Recurse -Force (Join-Path $tool $tmp) -ErrorAction SilentlyContinue
}

Write-Host ''
Write-Host '  Xbox 宏盒子 · 工具链安装（约 1.4 GB，走 ghfast 加速）' -ForegroundColor Cyan
Write-Host ''

Log '=== 阶段 1/3：下载 ==='
Get-File 'ninja.zip'    'https://github.com/ninja-build/ninja/releases/download/v1.12.1/ninja-win.zip' | Out-Null
Get-File 'cmake.zip'    'https://github.com/Kitware/CMake/releases/download/v3.31.5/cmake-3.31.5-windows-x86_64.zip' | Out-Null
Get-File 'gcc.zip'      'https://github.com/xpack-dev-tools/arm-none-eabi-gcc-xpack/releases/download/v13.3.1-1.1/xpack-arm-none-eabi-gcc-13.3.1-1.1-win32-x64.zip' | Out-Null
Get-File 'pico-sdk.zip' 'https://github.com/raspberrypi/pico-sdk/archive/refs/tags/2.1.1.zip' | Out-Null
Get-File 'tinyusb.zip'  'https://github.com/hathach/tinyusb/archive/86ad6e56c1700e85f1c5678607a762cfe3aa2f47.zip' | Out-Null
Get-File 'pio_usb.zip'  'https://github.com/sekigon-gonnoc/Pico-PIO-USB/archive/refs/tags/0.7.3.zip' 5000 | Out-Null
Get-File 'tusb_xinput.zip' 'https://github.com/ryzee119/tusb_xinput/archive/refs/heads/master.zip' 5000 | Out-Null

Log '=== 阶段 2/3：解压 ==='
if (-not (Test-Path (Join-Path $tool 'ninja\ninja.exe'))) {
    UnzipTo (Join-Path $dl 'ninja.zip') (Join-Path $tool 'ninja'); Log 'ninja OK'
}
if (-not (Test-Path (Join-Path $tool 'cmake\bin\cmake.exe'))) {
    UnzipSingle (Join-Path $dl 'cmake.zip') '_t1' (Join-Path $tool 'cmake'); Log 'cmake OK'
}
if (-not (Test-Path (Join-Path $tool 'gcc\bin\arm-none-eabi-gcc.exe'))) {
    UnzipSingle (Join-Path $dl 'gcc.zip') '_t2' (Join-Path $tool 'gcc'); Log 'arm-gcc OK'
}
if (-not (Test-Path (Join-Path $tool 'pico-sdk\pico_sdk_init.cmake'))) {
    UnzipSingle (Join-Path $dl 'pico-sdk.zip') '_t3' (Join-Path $tool 'pico-sdk'); Log 'pico-sdk OK'
}
if (-not (Test-Path (Join-Path $tool 'pico-sdk\lib\tinyusb\tinyusb.cmake'))) {
    UnzipTo (Join-Path $dl 'tinyusb.zip') (Join-Path $tool '_t4')
    $d = Get-ChildItem (Join-Path $tool '_t4') -Directory | Select-Object -First 1
    if ($d) {
        New-Item -ItemType Directory -Force -Path (Join-Path $tool 'pico-sdk\lib') | Out-Null
        Move-Item $d.FullName (Join-Path $tool 'pico-sdk\lib\tinyusb')
    }
    Remove-Item -Recurse -Force (Join-Path $tool '_t4') -ErrorAction SilentlyContinue
    Log 'tinyusb OK'
}
if (-not (Test-Path (Join-Path $tool 'pio_usb\src\pio_usb.h'))) {
    UnzipSingle (Join-Path $dl 'pio_usb.zip') '_t5' (Join-Path $tool 'pio_usb'); Log 'pio_usb OK'
}
if (-not (Test-Path (Join-Path $tool 'tusb_xinput\xinput_host.c'))) {
    UnzipTo (Join-Path $dl 'tusb_xinput.zip') (Join-Path $tool '_t6')
    $d = Get-ChildItem (Join-Path $tool '_t6') -Directory | Select-Object -First 1
    if ($d) { Move-Item $d.FullName (Join-Path $tool 'tusb_xinput') }
    Remove-Item -Recurse -Force (Join-Path $tool '_t6') -ErrorAction SilentlyContinue
    Log 'tusb_xinput OK'
}

Log '=== 阶段 3/3：检查 ==='
$checks = @(
    'ninja\ninja.exe',
    'cmake\bin\cmake.exe',
    'gcc\bin\arm-none-eabi-gcc.exe',
    'pico-sdk\pico_sdk_init.cmake',
    'pico-sdk\lib\tinyusb\tinyusb.cmake',
    'pio_usb\src\pio_usb.h',
    'tusb_xinput\xinput_host.c'
)
$bad = 0
foreach ($x in $checks) {
    if (Test-Path (Join-Path $tool $x)) { Log "OK   $x" } else { Log "缺失 $x"; $bad++ }
}

Write-Host ''
if ($bad -eq 0) {
    Write-Host '  工具链就绪，现在双击 build.bat 即可编译。' -ForegroundColor Green
} else {
    Write-Host "  有 $bad 项缺失，重跑本脚本或检查网络。" -ForegroundColor Yellow
}
Write-Host ''
