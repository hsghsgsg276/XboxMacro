<#
  check_cache.ps1 —— 构建缓存是否还能用（换电脑 / 换目录 / 时钟回拨之后必须重建）
  CMakeCache.txt 与 ninja 文件里都是绝对路径；只要目录变过，cmake --build 就会报
  "The current CMakeCache.txt directory ... is different than the directory ... where
   CMakeCache.txt was created"，随后 make 失败。
  这里直接判死：只要记录和当前不一致（或者缓存里出现非 ASCII 字符，说明来自中文路径），
  就删掉整个 firmware\build 重新配置，不留半污染状态。
  另外处理“未来时间”的文件：如果编辑这些文件时系统时钟比现在快（例如重启后
  CMOS/RTC 时间被校回），源文件的修改时间会晚于当前时间。ninja 会认为刚生成的
  build.ninja 仍然过期，于是无限重跑 CMake，重写出来的 build.ninja 依旧早于那些
  “未来”输入，100 次后报：
    ninja: error: manifest 'build.ninja' still dirty after 100 tries, perhaps system time is not set
  这里把这些文件的修改时间校正为当前时间，并强制丢弃旧构建缓存后重新配置。
  退出码：0 = 缓存可用或清理成功；1 = 拒绝清理非项目目录，或缓存清理失败
#>
param([string]$Root)

if (-not $Root) { $Root = Split-Path -Parent $PSScriptRoot }

$build = Join-Path $Root 'firmware\build'
$cache = Join-Path $build 'CMakeCache.txt'

# 只允许清理真实项目内的 firmware\build，防止 Root 异常时误删其它目录。
# Root 可能是指向项目的纯英文目录联接（中文路径构建时由 prepare-ascii-env.ps1 创建），
# 所以通过项目特征文件校验，而不是与脚本自身路径做字符串比较。
$markers = @('build.bat', 'firmware\CMakeLists.txt', 'firmware\src\main.c', 'tools\pico-sdk\pico_sdk_init.cmake')
$okRoot = $true
foreach ($mk in $markers) {
    if (-not (Test-Path -LiteralPath (Join-Path $Root $mk))) { $okRoot = $false; break }
}
if (-not $okRoot) {
    Write-Host "  拒绝清理非项目构建目录：$build"
    exit 1
}

# ---- 时钟回拨保护：把晚于当前时间的文件修改时间夹回当前时间 ----
# 容差 2 秒，避免刚写出的文件与 Get-Date 之间的正常毫秒级误差被误判。
$nowUtc = [DateTime]::UtcNow
$cutoff = $nowUtc.AddSeconds(2)
$future = New-Object System.Collections.ArrayList
try {
    $allFiles = Get-ChildItem -LiteralPath $Root -Recurse -Force -File -ErrorAction SilentlyContinue
    foreach ($f in $allFiles) {
        if ($f.LastWriteTimeUtc -gt $cutoff) { [void]$future.Add($f) }
    }
} catch { }

$fixedFuture = 0
$maxFuture = $null
if ($future.Count -gt 0) {
    foreach ($f in $future) {
        if ($null -eq $maxFuture -or $f.LastWriteTime -gt $maxFuture) { $maxFuture = $f.LastWriteTime }
        try {
            $f.LastWriteTimeUtc = $nowUtc
            $fixedFuture++
        } catch { }
    }
    Write-Host "  [提示] 检测到 $($future.Count) 个文件的修改时间晚于系统时间（最新：$($maxFuture.ToString('yyyy-MM-dd HH:mm:ss'))，当前：$($nowUtc.ToLocalTime().ToString('yyyy-MM-dd HH:mm:ss'))）。"
    Write-Host "         系统时钟被回拨过：ninja 会因此无限重跑 CMake，并报 'still dirty after 100 tries'。"
    Write-Host "         已把 $fixedFuture / $($future.Count) 个文件的时间校正为当前时间，并重建构建缓存。"
}

if (-not (Test-Path -LiteralPath $cache)) { exit 0 }

$old = $null
try {
    $m = Select-String -Path $cache -Pattern '^CMAKE_CACHEFILE_DIR:INTERNAL=(.+)$' -Encoding UTF8 | Select-Object -First 1
    if ($m) { $old = $m.Matches[0].Groups[1].Value.Trim() }
} catch { $old = $null }

$now = $build.Replace('\', '/').TrimEnd('/').ToLowerInvariant()

$stale = $false
$why = ''
if ($fixedFuture -gt 0) {
    $stale = $true; $why = '检测到未来时间的文件（系统时钟回拨），已校正时间'
} elseif (-not $old) {
    $stale = $true; $why = '缓存里读不到构建目录记录'
} elseif ($old.TrimEnd('/').ToLowerInvariant() -ne $now) {
    $stale = $true; $why = '缓存来自别的目录'
} elseif ($now -match '[^\x00-\x7F]') {
    # 构建目录自身含非 ASCII 字符（未走纯英文目录联接）时一律重建
    $stale = $true; $why = '构建目录路径含非 ASCII 字符'
}
# 注意：不再检查 CMakeCache 全文是否含非 ASCII —— 中文项目经纯英文目录联接构建时，
# 缓存里记录的工具路径（cmake.exe 等）仍可能是工具链的真实中文路径，属正常现象。

if (-not $stale) { exit 0 }

Write-Host "  构建缓存不能复用（$why），整目录重建："
if ($old) { Write-Host "    缓存记录：$old" }
Write-Host "    当前目录：$now"

# 删除必须走真实路径：Root 可能是目录联接（中文路径构建时），
# 经联接删目录在部分 Windows / PowerShell 5.1 组合下会报“目录不是空的”或静默失败，
# 留下半清状态的 CMakeCache.txt / build.ninja，ninja 就会继续用旧缓存。
$realRoot = $Root
try {
    $rootItem = Get-Item -LiteralPath $Root -Force
    if ($rootItem.LinkType -and $rootItem.Target) {
        $tgt = @($rootItem.Target)[0]
        if ($tgt) { $realRoot = [System.IO.Path]::GetFullPath($tgt).TrimEnd('\') }
    }
} catch { $realRoot = $Root }
if (-not (Test-Path -LiteralPath (Join-Path $realRoot 'build.bat'))) { $realRoot = $Root }
$delBuild = Join-Path $realRoot 'firmware\build'
# 二次保险：待删目录必须真的是 <root>\firmware\build
if ($delBuild -notmatch '\\firmware\\build$') {
    Write-Host "  [X] 拒绝清理异常路径：$delBuild"
    exit 1
}

$ok = $false
for ($i = 1; $i -le 5; $i++) {
    try {
        if (Test-Path -LiteralPath $delBuild) {
            [System.IO.Directory]::Delete($delBuild, $true)
        }
        if (-not (Test-Path -LiteralPath $delBuild)) { $ok = $true; break }
    } catch { Start-Sleep -Milliseconds 400 }
}
if (-not $ok) {
    # 退路一：cmd rd 再试（不经过 PowerShell 的递归删除）
    & cmd.exe /c "rd /s /q `"$delBuild`"" 2>$null | Out-Null
    if (-not (Test-Path -LiteralPath $delBuild)) { $ok = $true }
}
if (-not $ok) {
    # 退路二：至少删掉关键文件，让 build.bat 重新走 CMake 配置
    foreach ($f in @('CMakeCache.txt', 'build.ninja', 'rules.ninja')) {
        $p = Join-Path $delBuild $f
        if (Test-Path -LiteralPath $p) { try { [System.IO.File]::Delete($p) } catch { } }
    }
    foreach ($d in @('CMakeFiles', '.ninja_deps', '.ninja_log')) {
        $p = Join-Path $delBuild $d
        if (Test-Path -LiteralPath $p) { try { [System.IO.Directory]::Delete($p, $true) } catch { } }
    }
    $cacheGone = -not (Test-Path -LiteralPath (Join-Path $delBuild 'CMakeCache.txt'))
    $ninjaGone = -not (Test-Path -LiteralPath (Join-Path $delBuild 'build.ninja'))
    if (-not ($cacheGone -and $ninjaGone)) {
        Write-Host "  [X] 构建缓存清理失败：$delBuild"
        Write-Host "      请关闭正在占用 firmware\build 的程序（界面窗口、编辑器、杀毒软件）后重试。"
        exit 1
    }
    Write-Host '  （整目录删除失败，已清掉 CMakeCache.txt / build.ninja / CMakeFiles，接下来重新配置）'
}

if (-not (Test-Path -LiteralPath $build)) {
    New-Item -ItemType Directory -Path $build -Force | Out-Null
}

Write-Host '  已清理，接下来重新执行 CMake 配置。'
exit 0