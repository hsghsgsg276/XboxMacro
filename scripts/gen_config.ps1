<#
  gen_config.ps1 —— 把 config\skills.txt 生成固件用的 firmware\src\macro_config.h
  纯 PowerShell 实现，不需要 Python。由 build.bat / 界面自动调用。

  按键分两类：
    数码键（A/B/X/Y/LB/RB/十字/摇杆按下/START/BACK）→ 占一个按键位
    模拟扳机（LT/RT）→ 占一个 0~255 的模拟量，宏按下时给满值 255
#>
param(
    [string]$Config,
    [string]$OutFile
)

$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
if (-not $Config)  { $Config  = Join-Path $Root 'config\skills.txt' }
if (-not $OutFile) { $OutFile = Join-Path $Root 'firmware\src\macro_config.h' }

$BIT = @{
    'DPAD_UP' = 0x0001; 'DPAD_DOWN' = 0x0002; 'DPAD_LEFT' = 0x0004; 'DPAD_RIGHT' = 0x0008
    'START'   = 0x0010; 'BACK'      = 0x0020; 'LS'        = 0x0040; 'LTHUMB'     = 0x0040
    'RS'      = 0x0080; 'RTHUMB'    = 0x0080; 'LB'        = 0x0100; 'RB'         = 0x0200
    'A'       = 0x1000; 'B'         = 0x2000; 'X'         = 0x4000; 'Y'          = 0x8000
}
$ANA = @{ 'LT' = 1; 'LTRIGGER' = 1; 'RT' = 2; 'RTRIGGER' = 2 }
$ANA_FULL = 255

$trigger = 'DPAD_LEFT'
$mode    = 'toggle'
$gap     = 40
$hold    = 60
$skills  = New-Object System.Collections.ArrayList
$mute    = New-Object System.Collections.ArrayList

if (Test-Path -LiteralPath $Config) {
    $raw = Get-Content -LiteralPath $Config -Encoding UTF8
    foreach ($line in $raw) {
        if ($null -eq $line) { continue }
        $line = $line.Trim().TrimStart([char]0xFEFF)
        if (-not $line -or $line.StartsWith('#')) { continue }
        $line = [regex]::Replace($line, '\s+#.*$', '')

        $m = [regex]::Match($line, '^TRIGGER\s*=\s*(\S+)\s*$', 'IgnoreCase')
        if ($m.Success) { $trigger = $m.Groups[1].Value.ToUpper(); continue }

        $m = [regex]::Match($line, '^MODE\s*=\s*(\S+)\s*$', 'IgnoreCase')
        if ($m.Success) { $mode = $m.Groups[1].Value.ToLower(); continue }

        $m = [regex]::Match($line, '^GAP_MS\s*=\s*(\d+)\s*$', 'IgnoreCase')
        if ($m.Success) { $gap = [int]$m.Groups[1].Value; continue }

        $m = [regex]::Match($line, '^HOLD_MS\s*=\s*(\d+)\s*$', 'IgnoreCase')
        if ($m.Success) { $hold = [int]$m.Groups[1].Value; continue }

        $m = [regex]::Match($line, '^MUTE\s*=\s*(.+)$', 'IgnoreCase')
        if ($m.Success) {
            foreach ($tok in ($m.Groups[1].Value -split '[,\s]+')) {
                $tok = $tok.Trim().ToUpper()
                if ($tok -and $BIT.ContainsKey($tok)) { [void]$mute.Add($tok) }
            }
            continue
        }
        $m = [regex]::Match($line, '^SKILL\s+(\S+)\s+(\S+)\s+(\d+)\s+(\d+)\s*$', 'IgnoreCase')
        if ($m.Success) {
            [void]$skills.Add(@{
                Name = $m.Groups[1].Value
                Key  = $m.Groups[2].Value.ToUpper()
                Cd   = [int64]$m.Groups[3].Value
                Jit  = [int64]$m.Groups[4].Value
            })
            continue
        }
        # 配置行写错时明确报错，避免静默忽略导致"改了技能不生效"
        if ($line -match '^(TRIGGER|MODE|GAP_MS|HOLD_MS|MUTE|SKILL)\b') {
            Write-Error "配置项格式错误，请检查：$line"
            exit 1
        }
    }
}

# 校验数值上限，防止生成非法 C 代码或整型溢出
if ($gap -gt 60000 -or $hold -gt 60000) {
    Write-Error 'GAP_MS / HOLD_MS 不能超过 60000ms'
    exit 1
}
foreach ($s in $skills) {
    if ($s.Cd -gt 3600000 -or $s.Jit -gt 60000) {
        Write-Error "技能 $($s.Name) 的冷却或抖动超出范围（冷却 <= 3600000ms，抖动 <= 60000ms）"
        exit 1
    }
}
if ($skills.Count -gt 255) {
    Write-Error '技能数量不能超过 255 个'
    exit 1
}

if ($skills.Count -eq 0) {
    $skills = @(
        @{ Name = '技能1'; Key = 'Y';  Cd = 8000;  Jit = 120 },
        @{ Name = '技能2'; Key = 'B';  Cd = 12000; Jit = 150 },
        @{ Name = '技能3'; Key = 'X';  Cd = 6000;  Jit = 80  },
        @{ Name = '技能4'; Key = 'RB'; Cd = 20000; Jit = 200 },
        @{ Name = '技能5'; Key = 'LB'; Cd = 15000; Jit = 180 }
    )
}

$isKey = { param($k) $BIT.ContainsKey($k) -or $ANA.ContainsKey($k) }

$bad = @()
foreach ($s in $skills) { if (-not (& $isKey $s.Key)) { $bad += "$($s.Name)=$($s.Key)" } }
if ($bad.Count -gt 0 -or -not (& $isKey $trigger)) {
    Write-Host ("配置里有不认识的按键: {0} / TRIGGER={1}" -f ($bad -join ','), $trigger)
    Write-Host ("可用：{0}, LT, RT" -f (($BIT.Keys | Sort-Object) -join ', '))
    exit 1
}

if ($ANA.ContainsKey($trigger)) { $trigBtn = 0; $trigAna = $ANA[$trigger] }
else { $trigBtn = $BIT[$trigger]; $trigAna = 0 }

$L = New-Object System.Collections.ArrayList
[void]$L.Add('/* 本文件由 scripts/gen_config.ps1 从 config/skills.txt 自动生成，不要手改 */')
[void]$L.Add('#ifndef _MACRO_CONFIG_H_')
[void]$L.Add('#define _MACRO_CONFIG_H_')
[void]$L.Add('')
[void]$L.Add(('#define MACRO_TRIGGER_BTN 0x{0:X4}u' -f $trigBtn))
[void]$L.Add(('#define MACRO_TRIGGER_ANA {0}' -f $trigAna))
[void]$L.Add('#define MACRO_TRIGGER_THR 60u   /* 扳机触发阈值 0~255 */')
[void]$L.Add(('#define MACRO_MODE_HOLD   {0}' -f $(if ($mode -eq 'hold') { 1 } else { 0 })))
[void]$L.Add(('#define MACRO_GAP_MS      {0}u' -f [math]::Max(0, $gap)))
[void]$L.Add(('#define MACRO_HOLD_MS     {0}u' -f [math]::Max(10, $hold)))
$muteMask = 0
foreach ($k in $mute) { $muteMask = $muteMask -bor $BIT[$k] }
[void]$L.Add(('#define MACRO_MUTE_MASK   0x{0:X4}u  /* 独占键：只给宏用，不发给电脑 */' -f $muteMask))
[void]$L.Add(('#define MACRO_SKILL_COUNT {0}' -f $skills.Count))
[void]$L.Add('')
[void]$L.Add('static const struct { uint16_t btn; uint8_t ana; uint8_t ana_val; uint32_t cd_ms; uint32_t jit_ms; }')
[void]$L.Add('MACRO_SKILLS[MACRO_SKILL_COUNT] = {')

foreach ($s in $skills) {
    if ($ANA.ContainsKey($s.Key)) { $btnV = 0; $anaV = $ANA[$s.Key] }
    else { $btnV = $BIT[$s.Key]; $anaV = 0 }
    $anaVal = if ($anaV) { $ANA_FULL } else { 0 }
    [void]$L.Add(('    {{ 0x{0:X4}u, {1}, {2}u, {3}u, {4}u }},  /* {5} = {6} */' -f $btnV, $anaV, $anaVal, [uint32]$s.Cd, [uint32]$s.Jit, $s.Name, $s.Key))
}
[void]$L.Add('};')
[void]$L.Add('')
[void]$L.Add('#endif')
[void]$L.Add('')

$dir = Split-Path -Parent $OutFile
if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
[System.IO.File]::WriteAllText($OutFile, ($L -join "`n"), (New-Object System.Text.UTF8Encoding($false)))

$desc = ($skills | ForEach-Object { "$($_.Name)($($_.Key),$($_.Cd)ms)" }) -join ', '
Write-Host ("macro_config.h: trigger={0} mode={1} gap={2} hold={3} skills={4}" -f $trigger, $mode, $gap, $hold, $desc)
