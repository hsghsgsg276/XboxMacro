<#
  prepare-ascii-env.ps1 —— 让中文/空格路径也能编译（纯英文访问路径 + GCC 桥接）

  背景：
    xPack arm-none-eabi-gcc 用自身可执行文件路径推导库搜索目录；工具链在中文路径下时
    这条路径会被按本地代码页误读，链接时报 cannot find -lgcc / -lc。
    CMake/Ninja 在中文路径下生成构建规则也会出现正斜杠中文路径、嵌套 cmd 等问题。

  方案（项目路径为纯 ASCII 时直接返回原路径，不做任何额外操作）：
    1) 在 %LOCALAPPDATA%\XboxMacro\proj-<hash> 建目录联接（Junction）指向项目根，
       让 CMake 全程只看到纯英文路径；若 %LOCALAPPDATA% 自身含中文（中文用户名），
       依次回退到 %PUBLIC%\XboxMacro 与 %ProgramData%\XboxMacro；
    2) 在同一根目录的 gcc-bridge\<hash> 建 GCC 纯英文前缀：
       bin\ 复制可执行文件（约 105 MB），其余目录用联接指向 tools\gcc，
       使 gcc.exe 推导出的 install 前缀为纯英文。

  输出（每行 KEY=VALUE，供 build.bat 解析）：
    PROJ_ROOT=<CMake 使用的项目根>
    GCC_ROOT=<PICO_TOOLCHAIN_PATH 使用的工具链根>
#>
param([string]$Root)

$ErrorActionPreference = 'Stop'

if (-not $Root) { $Root = Split-Path -Parent $PSScriptRoot }
$Root = [System.IO.Path]::GetFullPath($Root.Trim().Trim('"')).TrimEnd('\')
$srcGcc = Join-Path $Root 'tools\gcc'
$srcBin = Join-Path $srcGcc 'bin'
$gccExe = Join-Path $srcBin 'arm-none-eabi-gcc.exe'

if (-not (Test-Path -LiteralPath $gccExe)) {
    Write-Host '  [X] 缺少工具链：tools\gcc\bin\arm-none-eabi-gcc.exe'
    Write-Host '      先运行：powershell -ExecutionPolicy Bypass -File scripts\setup-toolchain.ps1'
    exit 1
}

$isAscii = $true
foreach ($ch in $Root.ToCharArray()) {
    if ([int]$ch -gt 127) { $isAscii = $false; break }
}
if ($isAscii) {
    Write-Output "PROJ_ROOT=$Root"
    Write-Output "GCC_ROOT=$srcGcc"
    exit 0
}

$hash = [System.Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($Root))
$tag = ([BitConverter]::ToString($hash)).Replace('-', '').Substring(0, 12).ToLowerInvariant()
function Test-PureAscii([string]$s) {
    foreach ($ch in $s.ToCharArray()) {
        if ([int]$ch -gt 127) { return $false }
    }
    return $true
}

# 桥接根目录必须是纯英文且可写：优先 %LOCALAPPDATA%，但用户名含中文时该路径不是 ASCII，
# 依次回退到 %PUBLIC%\XboxMacro（系统 Public 目录，纯英文）与 %ProgramData%\XboxMacro。
$base = $null
$candidates = @()
if ($env:LOCALAPPDATA) { $candidates += (Join-Path $env:LOCALAPPDATA 'XboxMacro') }
if ($env:PUBLIC) { $candidates += (Join-Path $env:PUBLIC 'XboxMacro') }
$candidates += (Join-Path $env:ProgramData 'XboxMacro')
foreach ($candidate in $candidates) {
    if (-not (Test-PureAscii $candidate)) { continue }
    try {
        New-Item -ItemType Directory -Path $candidate -Force | Out-Null
        $probe = Join-Path $candidate ('.w_' + [guid]::NewGuid().ToString('N').Substring(0, 8))
        [System.IO.File]::WriteAllText($probe, 'ok')
        Remove-Item -LiteralPath $probe -Force -ErrorAction SilentlyContinue
        $base = $candidate
        break
    } catch { }
}
if (-not $base) {
    throw '无法找到可写的纯英文目录（已尝试 %LOCALAPPDATA%、%PUBLIC%、%ProgramData%），请检查目录权限'
}

$projLink = Join-Path $base ('proj-' + $tag)
$gccBridge = Join-Path $base ('gcc-bridge\' + $tag)

function New-DirJunction([string]$Link, [string]$Target) {
    if (Test-Path -LiteralPath $Link) { return }
    $out = & cmd.exe /c mklink /J "$Link" "$Target" 2>&1
    if ($LASTEXITCODE -ne 0) { throw "创建目录联接失败：$Link -> $Target ($out)" }
}

function Remove-DirJunction([string]$Link) {
    if (-not (Test-Path -LiteralPath $Link)) { return }
    try {
        $it = Get-Item -LiteralPath $Link -Force
        if ($it.LinkType) { [System.IO.Directory]::Delete($Link, $false); return }   # 只删联接本身，不动目标目录
    } catch { }
    & cmd.exe /c "rmdir "$Link"" 2>$null | Out-Null
}
function Test-JunctionTarget([string]$Link, [string]$Target) {
    if (-not (Test-Path -LiteralPath $Link)) { return $false }
    try {
        $cur = (Get-Item -LiteralPath $Link -Force).Target
        if (-not $cur) { return $false }
        $curPath = [System.IO.Path]::GetFullPath($cur).TrimEnd('\')
        $tgtPath = [System.IO.Path]::GetFullPath($Target).TrimEnd('\')
        return ($curPath -ieq $tgtPath)
    } catch { return $false }
}

# 1) 项目纯英文访问路径
if (-not (Test-JunctionTarget $projLink $Root)) {
    Write-Host '  中文路径：正在创建纯英文项目访问路径（目录联接，不复制文件）...'
    Remove-DirJunction $projLink
    New-DirJunction $projLink $Root
}
if (-not (Test-Path -LiteralPath (Join-Path $projLink 'tools\gcc\bin\arm-none-eabi-gcc.exe'))) {
    throw "项目联接不可用：$projLink"
}

# 2) GCC 纯英文前缀
$srcDirs = @(Get-ChildItem -LiteralPath $srcGcc -Directory | ForEach-Object { $_.Name })
$bridgeOk = (Test-Path -LiteralPath (Join-Path $gccBridge 'bin\arm-none-eabi-gcc.exe'))
if ($bridgeOk) {
    foreach ($d in $srcDirs) {
        if ($d -eq 'bin') { continue }
        if (-not (Test-JunctionTarget (Join-Path $gccBridge $d) (Join-Path $srcGcc $d))) { $bridgeOk = $false; break }
    }
}
if (-not $bridgeOk) {
    Write-Host '  中文路径：正在准备纯英文 GCC 桥接（仅复制约 105 MB 可执行文件）...'
    if (Test-Path -LiteralPath $gccBridge) {
        # 桥接目录里除 bin 外都是指向 tools\gcc 的目录联接：只删联接本身，绝不递归进目标目录
        foreach ($child in @(Get-ChildItem -LiteralPath $gccBridge -Force -ErrorAction SilentlyContinue)) {
            if ($child.LinkType) { Remove-DirJunction $child.FullName }
            else { try { [System.IO.Directory]::Delete($child.FullName, $true) } catch { } }
        }
        try { [System.IO.Directory]::Delete($gccBridge, $false) } catch { }
    }
    New-Item -ItemType Directory -Path (Join-Path $gccBridge 'bin') -Force | Out-Null
    foreach ($f in (Get-ChildItem -LiteralPath $srcBin -File)) {
        Copy-Item -LiteralPath $f.FullName -Destination (Join-Path $gccBridge ('bin\' + $f.Name)) -Force
    }
    foreach ($d in $srcDirs) {
        if ($d -eq 'bin') { continue }
        New-DirJunction (Join-Path $gccBridge $d) (Join-Path $srcGcc $d)
    }
}

# 自检：GCC 的 install 前缀必须是纯英文，且 libgcc.a 存在
$install = & (Join-Path $gccBridge 'bin\arm-none-eabi-gcc.exe') -print-search-dirs 2>&1 | Select-Object -First 1
$installDir = ($install -replace '^install:\s*', '').Trim().TrimEnd('/')
foreach ($ch in $installDir.ToCharArray()) {
    if ([int]$ch -gt 127) { throw "GCC 桥接 install 路径仍含非 ASCII 字符：$installDir" }
}
if (-not (Test-Path -LiteralPath (Join-Path $installDir 'libgcc.a'))) {
    throw "GCC 桥接自检失败：找不到 $(Join-Path $installDir 'libgcc.a')"
}

Write-Output "PROJ_ROOT=$projLink"
Write-Output "GCC_ROOT=$gccBridge"
exit 0