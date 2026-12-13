<#
  check_cache.ps1 —— 检测 CMake 缓存是否来自别的目录（换电脑/换路径后必须重建）
  · CMakeCache.txt 里写着绝对路径（CMAKE_CACHEFILE_DIR、工具链路径等），
    整个文件夹拷到别的电脑后这些路径全部失效，manifest 会报找不到 crti.o 之类的怪错
  · 这里比对缓存里记的构建目录与当前实际目录，不一致就清理，让 cmake 重新配置
  用法：powershell -File scripts\check_cache.ps1 -Root "D:\XboxMacro"
#>
param([string]$Root)

if (-not $Root) { $Root = Split-Path -Parent $PSScriptRoot }

$build = Join-Path $Root 'firmware\build'
$cache = Join-Path $build 'CMakeCache.txt'
if (-not (Test-Path -LiteralPath $cache)) { exit 0 }

$m = Select-String -Path $cache -Pattern '^CMAKE_CACHEFILE_DIR:INTERNAL=(.+)$' -Encoding UTF8 | Select-Object -First 1
if (-not $m) { exit 0 }

$old = $m.Matches[0].Groups[1].Value.Trim()
$now = $build.Replace('\', '/')

# PowerShell 的 -eq 对字符串不区分大小写，正合适（Windows 路径）
if ($old -eq $now) { exit 0 }

Write-Host "  检测到构建缓存来自别的目录，需要重建："
Write-Host "    缓存记录：$old"
Write-Host "    当前目录：$now"
Write-Host "  清理旧缓存（CMakeCache.txt / CMakeFiles / build.ninja）..."

foreach ($f in @('CMakeCache.txt', 'build.ninja', 'rules.ninja')) {
    $p = Join-Path $build $f
    if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue }
}
$cf = Join-Path $build 'CMakeFiles'
if (Test-Path -LiteralPath $cf) { Remove-Item -LiteralPath $cf -Recurse -Force -ErrorAction SilentlyContinue }

Write-Host "  已清理，接下来会重新执行 CMake 配置。"
exit 0
