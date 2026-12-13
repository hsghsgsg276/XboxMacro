<#
  find-bootsel.ps1 —— 输出当前 RP2350 BOOTSEL 盘的盘符（如 E:），找不到就什么都不输出
  给 flash.bat 这类批处理调用，盘符不写死
#>
$ErrorActionPreference = 'SilentlyContinue'
. (Join-Path $PSScriptRoot 'common.ps1')

$d = Get-Rp2350Drive
if ($d) { Write-Output $d }
