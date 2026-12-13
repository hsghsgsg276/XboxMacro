<#
  check_cache.ps1 —— 构建缓存是否还能用（换电脑 / 换目录 / 从中文路径搬过来之后必须重建）
  CMakeCache.txt 与 ninja 文件里都是绝对路径；只要目录变过，cmake --build 就会报
  "The current CMakeCache.txt directory ... is different than the directory ... where
   CMakeCache.txt was created"，随后 make 失败。
  这里直接判死：只要记录和当前不一致（或者缓存里出现非 ASCII 字符，说明来自中文路径），
  就删掉整个 firmware\build 重新配置，不留半污染状态。
  退出码永远 0（清理是副作用，不阻断编译）
#>
param([string]$Root)

if (-not $Root) { $Root = Split-Path -Parent $PSScriptRoot }

$build = Join-Path $Root 'firmware\build'
$cache = Join-Path $build 'CMakeCache.txt'
if (-not (Test-Path -LiteralPath $cache)) { exit 0 }

$old = $null
try {
    $m = Select-String -Path $cache -Pattern '^CMAKE_CACHEFILE_DIR:INTERNAL=(.+)$' -Encoding UTF8 | Select-Object -First 1
    if ($m) { $old = $m.Matches[0].Groups[1].Value.Trim() }
} catch { $old = $null }

$now = $build.Replace('\', '/')

$stale = $false
$why = ''
if (-not $old) {
    $stale = $true; $why = '缓存里读不到构建目录记录'
} elseif ($old -ne $now) {
    $stale = $true; $why = '缓存来自别的目录'
} else {
    # 缓存里只要出现非 ASCII 字节，就说明它是从中文路径生成的，一律重建
    $raw = ''
    try { $raw = [System.IO.File]::ReadAllText($cache) } catch { }
    if ($raw -match '[^\x00-\x7F]') { $stale = $true; $why = '缓存里含乱码路径（生成时项目在中文目录）' }
}

if (-not $stale) { exit 0 }

Write-Host "  构建缓存不能复用（$why），整目录重建："
if ($old) { Write-Host "    缓存记录：$old" }
Write-Host "    当前目录：$now"

$ok = $false
for ($i = 1; $i -le 3; $i++) {
    try {
        Remove-Item -LiteralPath $build -Recurse -Force -ErrorAction Stop
        $ok = $true
        break
    } catch {
        Start-Sleep -Milliseconds 400
    }
}
if (-not $ok) {
    # 删不掉（多半是 ninja/cmake 进程还占着），至少把关键文件清掉
    foreach ($f in @('CMakeCache.txt', 'build.ninja', 'rules.ninja')) {
        $p = Join-Path $build $f
        if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue }
    }
    foreach ($d in @('CMakeFiles', '.ninja_deps', '.ninja_log')) {
        $p = Join-Path $build $d
        if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Recurse -Force -ErrorAction SilentlyContinue }
    }
    Write-Host '  （有文件被占用，已清掉缓存与 ninja 文件；如果还失败，关掉界面重开一次）'
}

if (Test-Path -LiteralPath $build) {
    if (-not (Test-Path -LiteralPath (Join-Path $build 'placeholder'))) { }
} else {
    New-Item -ItemType Directory -Path $build -Force | Out-Null
}

Write-Host '  已清理，接下来重新执行 CMake 配置。'
exit 0
