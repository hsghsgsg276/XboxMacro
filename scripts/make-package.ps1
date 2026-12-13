<#
  make-package.ps1 —— 把项目打成"别人解压就能用"的便携包
  · 去掉本机专属、可再生的东西：tools\git、.git、build 目录、docs\diag、flash_count.txt、macro_config.h
  · 保留 tools\ 里的 cmake / ninja / gcc / pico-sdk（离线可用，不联网也能编译）
  · 产物：项目目录旁边生成 XboxMacro_便携包_v<版本>.zip（顶层是 XboxMacro 文件夹）
  用法：powershell -NoProfile -ExecutionPolicy Bypass -File scripts\make-package.ps1
#>
param([string]$OutDir = '')

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$ver = '0.0.0'
$vf = Join-Path $root 'VERSION'
if (Test-Path $vf) { $ver = (Get-Content $vf -Raw).Trim() }
if (-not $OutDir) { $OutDir = Split-Path -Parent $root }

$stageParent = Join-Path $env:TEMP ('xmpkg_' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$stage = Join-Path $stageParent 'XboxMacro'
New-Item -ItemType Directory -Path $stage -Force | Out-Null

Write-Host "[1/4] 复制项目文件（跳过 tools\git、.git、build 等）..."

# robocopy 退出码 0~7 都算成功
$xd = @('git', '.git', 'build', 'diag', '.vs', '.vscode', '__pycache__')
# 注意：不要排除 *.o / *.obj —— gcc 运行库里的 crt0.o、crtbegin.o 就是 .o，排掉会链接失败
$xf = @('flash_count.txt', 'macro_config.h', '*.log', '*.err', '*.uf2', '*.bin', '*.elf')
$rcArgs = @($root, $stage, '/E', '/NFL', '/NDL', '/NJH', '/NJS', '/NP', '/R:2', '/W:1')
foreach ($d in $xd) { $rcArgs += '/XD'; $rcArgs += $d }
foreach ($f in $xf) { $rcArgs += '/XF'; $rcArgs += $f }
$rc = Start-Process -FilePath 'robocopy.exe' -ArgumentList $rcArgs -Wait -PassThru -WindowStyle Hidden
if ($rc.ExitCode -ge 8) { throw "robocopy 复制失败（退出码 $($rc.ExitCode)）" }

# 明确补回被 /XD git 误伤的 tinyusb 等（robocopy 的 /XD 是按目录名匹配，tools\git 之外的 git 目录也会被跳过）
$need = @(
    'tools\pico-sdk\lib\tinyusb\src',
    'tools\pico-sdk\pico_sdk_init.cmake',
    'tools\pico-sdk\external\CMakeLists.txt'
)
foreach ($n in $need) {
    $src = Join-Path $root $n
    $dst = Join-Path $stage $n
    if ((Test-Path $src) -and (-not (Test-Path $dst))) {
        Write-Host "  补回 $n"
        if ((Get-Item $src) -is [System.IO.DirectoryInfo]) {
            Copy-Item $src $dst -Recurse -Force
        } else {
            New-Item -ItemType Directory -Path (Split-Path -Parent $dst) -Force | Out-Null
            Copy-Item $src $dst -Force
        }
    }
}

Write-Host "[2/4] 检查关键文件..."
$must = @(
    'XboxMacro.bat', 'build.bat', 'flash.bat', 'README.md',
    'tools\cmake\bin\cmake.exe',
    'tools\ninja\ninja.exe',
    'tools\gcc\bin\arm-none-eabi-gcc.exe',
    'tools\pico-sdk\pico_sdk_init.cmake',
    'tools\pio_usb\src\pio_usb.c',
    'tools\tusb_xinput'
)
$miss = @()
foreach ($m in $must) { if (-not (Test-Path (Join-Path $stage $m))) { $miss += $m } }
if ($miss.Count) { throw ("便携包缺少关键文件：" + ($miss -join ', ')) }

# 不能带出去的：写死本机路径的构建缓存
if (Test-Path (Join-Path $stage 'firmware\build\CMakeCache.txt')) { throw '便携包里混进了 firmware\build\CMakeCache.txt（含本机绝对路径）' }

Write-Host "[3/4] 压缩（这一步最慢，1~3 分钟）..."
$zip = Join-Path $OutDir ("XboxMacro_便携包_v$ver.zip")
if (Test-Path $zip) { Remove-Item $zip -Force }
$sevenZip = @(
    'C:\Program Files\7-Zip\7z.exe',
    'C:\Program Files (x86)\7-Zip\7z.exe'
) | Where-Object { Test-Path $_ } | Select-Object -First 1

if ($sevenZip) {
    # 7z 打 zip：顶层是 XboxMacro 文件夹，收件人解压即得到一个干净目录
    $p = Start-Process -FilePath $sevenZip -ArgumentList @('a', '-tzip', '-mx=5', '-mmt=on', '-bso0', '-bsp0', $zip, 'XboxMacro') -Wait -PassThru -WindowStyle Hidden -WorkingDirectory $stageParent
    if ($p.ExitCode -ne 0) { throw "7z 压缩失败（退出码 $($p.ExitCode)）" }
} else {
    Compress-Archive -Path $stage -DestinationPath $zip -CompressionLevel Optimal
}

Write-Host "[4/4] 清理临时目录..."
Remove-Item $stageParent -Recurse -Force -ErrorAction SilentlyContinue

$mb = [math]::Round((Get-Item $zip).Length / 1MB, 1)
Write-Host ""
Write-Host "完成：$zip"
Write-Host "体积：$mb MB（解压后约 1.4 GB，含完整离线工具链）"
Write-Host "对方拿到后：解压到纯英文路径（如 D:\XboxMacro）→ 双击 XboxMacro.bat"
