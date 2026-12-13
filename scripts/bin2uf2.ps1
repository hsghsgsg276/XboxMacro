<#
  bin2uf2.ps1 —— 把固件 .bin 打包成 RP2350 能直接拖进去的 .uf2
  纯 PowerShell 实现，不依赖 picotool，也不需要 Python

  用法：
    powershell -File scripts\bin2uf2.ps1 -In a.bin -Out a.uf2
    powershell -File scripts\bin2uf2.ps1 -In a.bin -Out a.uf2 -Family E48BFF59
#>
param(
    [Parameter(Mandatory = $true)][string]$In,
    [Parameter(Mandatory = $true)][string]$Out,
    [string]$Family = 'E48BFF59'   # RP2350 ARM-S 的 family id
)

$ErrorActionPreference = 'Stop'

$MAGIC0     = [Convert]::ToUInt32('0A324655', 16)
$MAGIC1     = [Convert]::ToUInt32('9E5D5157', 16)
$MAGIC_END  = [Convert]::ToUInt32('0AB16F30', 16)
$FLAG_FAMILY = [Convert]::ToUInt32('00002000', 16)
$BASE       = [Convert]::ToUInt32('10000000', 16)
$BLOCK      = 512
$CHUNK      = 256

$inPath = (Resolve-Path -LiteralPath $In).Path
$data = [System.IO.File]::ReadAllBytes($inPath)
$fam = [Convert]::ToUInt32($Family, 16)
$n = [int][math]::Ceiling($data.Length / [double]$CHUNK)
if ($n -eq 0) { throw "输入文件是空的：$inPath" }

$outBytes = New-Object 'byte[]' ($n * $BLOCK)

for ($i = 0; $i -lt $n; $i++) {
    $off = $i * $BLOCK

    # 32 字节块头：magic0 / magic1 / flags / 目标地址 / 块大小 / 块序号 / 总块数 / family
    [Array]::Copy([BitConverter]::GetBytes([uint32]$MAGIC0), 0, $outBytes, $off + 0, 4)
    [Array]::Copy([BitConverter]::GetBytes([uint32]$MAGIC1), 0, $outBytes, $off + 4, 4)
    [Array]::Copy([BitConverter]::GetBytes([uint32]$FLAG_FAMILY), 0, $outBytes, $off + 8, 4)
    [Array]::Copy([BitConverter]::GetBytes([uint32]($BASE + $i * $CHUNK)), 0, $outBytes, $off + 12, 4)
    [Array]::Copy([BitConverter]::GetBytes([uint32]$CHUNK), 0, $outBytes, $off + 16, 4)
    [Array]::Copy([BitConverter]::GetBytes([uint32]$i), 0, $outBytes, $off + 20, 4)
    [Array]::Copy([BitConverter]::GetBytes([uint32]$n), 0, $outBytes, $off + 24, 4)
    [Array]::Copy([BitConverter]::GetBytes([uint32]$fam), 0, $outBytes, $off + 28, 4)

    # 256 字节数据，不足补 0xFF
    $take = [math]::Min($CHUNK, $data.Length - $i * $CHUNK)
    if ($take -gt 0) { [Array]::Copy($data, $i * $CHUNK, $outBytes, $off + 32, $take) }
    for ($b = $take; $b -lt $CHUNK; $b++) { $outBytes[$off + 32 + $b] = 0xFF }

    # 220 字节保留（已经是 0）+ 结尾 magic
    [Array]::Copy([BitConverter]::GetBytes([uint32]$MAGIC_END), 0, $outBytes, $off + 508, 4)
}

[System.IO.File]::WriteAllBytes($Out, $outBytes)

$name = [System.IO.Path]::GetFileName($Out)
"OK  $name  $($data.Length) bytes -> $($outBytes.Length) bytes  ($n blocks)"
