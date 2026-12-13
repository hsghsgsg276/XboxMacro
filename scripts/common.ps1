<#
  common.ps1 —— 公共函数（界面、烧录脚本共用，避免各处各写一套）
  用法：在脚本里 . "$PSScriptRoot\common.ps1"
#>

# 判断某个盘符是不是 RP2350 的 BOOTSEL 盘
# 依据：根目录有 INFO_UF2.TXT，且内容里带 RP2350 / RP2 字样
# 注意：盘符不存在时 Join-Path / Test-Path 会抛 DriveNotFoundException，
#       所以先用 [System.IO.Directory]::Exists 静默判断，绝不往外抛错误
function Test-Rp2350Drive([string]$Drive) {
    if (-not $Drive) { return $false }
    $root = $Drive.TrimEnd('\') + '\'

    $ok = $false
    try { $ok = [System.IO.Directory]::Exists($root) } catch { $ok = $false }
    if (-not $ok) { return $false }

    $info = $root + 'INFO_UF2.TXT'
    try {
        if (-not [System.IO.File]::Exists($info)) { return $false }
    } catch { return $false }

    try {
        $txt = [System.IO.File]::ReadAllText($info)
    } catch {
        # 盘刚插上时可能读不出来，先认为它是（后续拷贝会重试）
        return $true
    }
    if ($txt -match 'RP2350|RP2|Board-ID|UF2') { return $true }
    return $false
}

# 找 BOOTSEL 盘，返回 "E:" 这样的盘符，找不到返回 $null
# 不写死盘符：D~Z 全扫一遍，最后补 A、B（虚拟盘/软驱位）
function Get-Rp2350Drive {
    $found = @()
    foreach ($ch in [char[]]'DEFGHIJKLMNOPQRSTUVWXYZAB') {
        try {
            if (Test-Rp2350Drive "$($ch):") { $found += "$($ch):" }
        } catch { }
    }
    if ($found.Count -eq 0) { return $null }
    if ($found.Count -eq 1) { return $found[0] }

    # 同时插了多块板子：优先卷标是 RP2350 的那个
    foreach ($d in $found) {
        try {
            $vol = Get-WmiObject Win32_LogicalDisk -Filter "DeviceID='$d'" -ErrorAction Stop
            if ($vol.VolumeName -and $vol.VolumeName -match 'RP2350|RPI-RP2|RP2') { return $d }
        } catch { }
    }
    return $found[0]
}

# 把固件写进 BOOTSEL 盘（U 盘刚挂载时目录未就绪，重试几次）
function Copy-FirmwareToDrive([string]$Uf2Path, [string]$Drive) {
    $dest = ($Drive.TrimEnd('\')) + '\' + (Split-Path -Leaf $Uf2Path)
    $last = $null
    for ($i = 1; $i -le 6; $i++) {
        try {
            [System.IO.File]::Copy($Uf2Path, $dest, $true)
            return $true
        } catch {
            $last = $_.Exception.Message
            Start-Sleep -Milliseconds 400
        }
    }
    throw "写入 $dest 失败：$last"
}
