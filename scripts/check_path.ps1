<#
  check_path.ps1 —— 检查项目路径是否纯英文
  CMake 遇到非 ASCII 路径会崩（0xE06D7363），或者把乱码路径写进 CMakeCache.txt，
  之后即使改回英文目录也会一直报 "CMakeCache.txt directory ... is different"。
  所以编译前先拦一道，给出明确提示，而不是让用户去猜。
  退出码：0 = 路径正常；2 = 路径含中文/全角字符
#>
param([string]$Root)

if (-not $Root) { $Root = Split-Path -Parent $PSScriptRoot }

$bad = @()
foreach ($ch in $Root.ToCharArray()) {
    if ([int]$ch -gt 127) { $bad += $ch }
}

if ($bad.Count -eq 0) { exit 0 }

Write-Host ''
Write-Host '  [X] 项目路径里有中文/全角字符，CMake 无法处理：'
Write-Host "      $Root"
Write-Host '      症状：编译报 0xE06D7363，或缓存里写成乱码路径，改回英文目录后也一直报错。'
Write-Host '      处理：把整个 XboxMacro 文件夹移到纯英文路径，例如 D:\XboxMacro，再点编译。'
Write-Host ''
exit 2
