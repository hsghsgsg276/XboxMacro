<#
  check_path.ps1 —— 路径兼容性预检（中文/空格路径由纯英文访问路径与 GCC 桥接自动处理）
  因 xPack arm-none-eabi-gcc 以自身路径推导库目录，中文路径下会报
  "cannot find -lgcc / -lc"；build.bat 会先调用 prepare-ascii-env.ps1
  在 %LOCALAPPDATA%\XboxMacro\ 建立项目目录联接（纯英文访问路径）与 GCC 桥接，
  因此这里只做提示与目录校验。
  退出码：0 = 可以继续；2 = 路径异常（不存在）
#>
param([string]$Root)

if (-not $Root) { $Root = Split-Path -Parent $PSScriptRoot }
$Root = $Root.Trim().Trim('"')
if (-not (Test-Path -LiteralPath $Root)) { exit 2 }

$nonAscii = $false
foreach ($ch in $Root.ToCharArray()) {
    if ([int]$ch -gt 127 -or $ch -eq ' ') { $nonAscii = $true; break }
}
if ($nonAscii) {
    Write-Host '  提示：项目路径含中文/空格，编译将自动使用纯英文访问路径与 GCC 桥接（无需移动目录）。'
}
exit 0
