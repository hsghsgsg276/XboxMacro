#Requires -Version 5.1
<#
    Xbox 宏盒子 —— 设置界面
    · 深色扁平风格，按系统 DPI 等比缩放（150% 屏也不会被裁）
    · 技能数量可增删（1~20 条）
    · 「编译并烧录」自动等待 BOOTSEL 盘并写入
#>
param([string]$Root)

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

Add-Type -Language CSharp -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public class XIPad {
    [StructLayout(LayoutKind.Sequential)] public struct GP { public ushort b; public byte lt; public byte rt; public short lx; public short ly; public short rx; public short ry; }
    [StructLayout(LayoutKind.Sequential)] public struct ST { public uint pn; public GP g; }
    [DllImport("xinput1_4.dll")] public static extern uint XInputGetState(uint i, ref ST s);
}
'@ -ErrorAction SilentlyContinue

$rootDir = $Root
if (-not $rootDir) { $rootDir = Split-Path -Parent $PSScriptRoot }
# 容错：批处理传参时结尾的 \" 会变成一个字面引号，这里统一清掉
$rootDir = $rootDir.Trim()
$rootDir = $rootDir.Replace('"', '').Replace("'", '')
$rootDir = $rootDir.TrimEnd('\')
try { $rootDir = [System.IO.Path]::GetFullPath($rootDir) } catch { }
if (-not $rootDir -or -not (Test-Path (Join-Path $rootDir 'build.bat'))) {
    $alt = Split-Path -Parent $PSScriptRoot
    if (Test-Path (Join-Path $alt 'build.bat')) { $rootDir = $alt }
}
$cfgPath  = Join-Path $rootDir 'config\skills.txt'
$buildBat = Join-Path $rootDir 'build.bat'
$uf2Path  = Join-Path $rootDir 'firmware\build\xbox_macro.uf2'
$logPath  = Join-Path $env:TEMP 'xboxmacro_build.log'
$errPath  = Join-Path $env:TEMP 'xboxmacro_build.err.log'

$version = '1.3.0'

# 公共函数：盘符探测、写盘重试（scripts\common.ps1）
. (Join-Path $PSScriptRoot 'common.ps1')
$vFile = Join-Path $rootDir 'VERSION'
if (Test-Path $vFile) { $version = (Get-Content $vFile -TotalCount 1).Trim() }
$script:rootDir = $rootDir
$script:cfgPath = $cfgPath
$script:W = 900

$BUTTONS = @('A','B','X','Y','LB','RB','LT','RT','DPAD_UP','DPAD_DOWN','DPAD_LEFT','DPAD_RIGHT','LS','RS','START','BACK')

# ---------------- DPI 缩放 ----------------
Add-Type -Language CSharp -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public class Dpi {
    [DllImport("user32.dll")] static extern bool SetProcessDpiAwarenessContext(IntPtr ctx);
    [DllImport("user32.dll")] static extern uint GetDpiForSystem();
    [DllImport("user32.dll")] static extern int GetDeviceCaps(IntPtr hdc, int index);
    [DllImport("user32.dll")] static extern IntPtr GetDC(IntPtr hwnd);
    [DllImport("user32.dll")] static extern int ReleaseDC(IntPtr hwnd, IntPtr hdc);
    public static uint Init() {
        try { SetProcessDpiAwarenessContext(new IntPtr(-4)); } catch { }
        try { return GetDpiForSystem(); } catch { }
        try {
            IntPtr dc = GetDC(IntPtr.Zero);
            int d = GetDeviceCaps(dc, 88); /* LOGPIXELSX */
            ReleaseDC(IntPtr.Zero, dc);
            if (d > 0) return (uint)d;
        } catch { }
        return 96;
    }
}
'@ -ErrorAction SilentlyContinue

$dpi = 96
try { $dpi = [Dpi]::Init() } catch { $dpi = 96 }
$sc = [double]$dpi / 96.0
if ($sc -lt 1) { $sc = 1 }
if ($sc -gt 2.5) { $sc = 2.5 }
$script:sc = $sc

function S([double]$v) { [int][math]::Round($v * $script:sc) }

# ---------------- 配色 ----------------
function C([int]$r, [int]$g, [int]$b) { [System.Drawing.Color]::FromArgb($r, $g, $b) }
$C_BG      = C 22 24 29
$C_PANEL   = C 33 36 43
$C_PANEL2  = C 44 48 58
$C_INPUT   = C 50 55 66
$C_FG      = C 233 236 241
$C_MUTED   = C 140 147 160
$C_ACCENT  = C 124 92 255
$C_OK      = C 48 209 88
$C_WARN    = C 255 159 10
$C_ERR     = C 255 90 78

$fontUI    = New-Object System.Drawing.Font('Microsoft YaHei UI', [single](9 * $sc))
$fontBold  = New-Object System.Drawing.Font('Microsoft YaHei UI', [single](9 * $sc), [System.Drawing.FontStyle]::Bold)
$fontTitle = New-Object System.Drawing.Font('Microsoft YaHei UI', [single](15 * $sc), [System.Drawing.FontStyle]::Bold)
$fontSmall = New-Object System.Drawing.Font('Microsoft YaHei UI', [single](8 * $sc))
$fontMono  = New-Object System.Drawing.Font('Consolas', [single](8.5 * $sc))

# ---------------- 配置读写 ----------------
$script:cfgTrigger = 'DPAD_LEFT'
$script:cfgMode    = 'toggle'
$script:cfgGap     = 40
$script:cfgHold    = 60

function Load-Config {
    $script:cfgTrigger = 'DPAD_LEFT'; $script:cfgMode = 'toggle'
    $script:cfgGap = 40; $script:cfgHold = 60
    $list = New-Object System.Collections.ArrayList

    if (Test-Path $script:cfgPath) {
        foreach ($line in Get-Content $script:cfgPath -Encoding UTF8) {
            $t = $line.Trim()
            if (-not $t -or $t.StartsWith('#')) { continue }
            $t = $t -replace '\s+#.*$', ''
            if     ($t -match '^TRIGGER\s*=\s*(\S+)') { $script:cfgTrigger = $Matches[1].ToUpper() }
            elseif ($t -match '^MODE\s*=\s*(\S+)')    { $script:cfgMode = $Matches[1].ToLower() }
            elseif ($t -match '^GAP_MS\s*=\s*(\d+)')  { $script:cfgGap = [int]$Matches[1] }
            elseif ($t -match '^HOLD_MS\s*=\s*(\d+)') { $script:cfgHold = [int]$Matches[1] }
            elseif ($t -match '^SKILL\s+(\S+)\s+(\S+)\s+(\d+)\s+(\d+)') {
                [void]$list.Add([pscustomobject]@{
                    Name = $Matches[1]; Btn = $Matches[2].ToUpper()
                    Cd = [int]$Matches[3]; Jit = [int]$Matches[4]
                })
            }
        }
    }

    if ($list.Count -eq 0) {
        $d = @(
            @('技能1','Y',8000,120), @('技能2','B',12000,150), @('技能3','X',6000,80),
            @('技能4','RB',20000,200), @('技能5','LB',15000,180)
        )
        foreach ($x in $d) {
            [void]$list.Add([pscustomobject]@{ Name=$x[0]; Btn=$x[1]; Cd=$x[2]; Jit=$x[3] })
        }
    }
    $script:cfgSkills = $list
}
Load-Config

# ---------------- 窗体 ----------------
$form = New-Object System.Windows.Forms.Form
$form.Text = "Xbox 宏盒子 · v$version"
$form.AutoScaleMode = 'None'
$form.ClientSize = New-Object System.Drawing.Size((S 900), (S 880))
$form.StartPosition = 'Manual'
$form.BackColor = $C_BG
$form.ForeColor = $C_FG
$form.Font = $fontUI
$form.FormBorderStyle = 'FixedSingle'
$form.MaximizeBox = $false

# ---- 顶栏 ----
$header = New-Object System.Windows.Forms.Panel
$header.Location = New-Object System.Drawing.Point(0, 0)
$header.Size = New-Object System.Drawing.Size((S 900), (S 78))
$header.BackColor = $C_PANEL
$form.Controls.Add($header)

$bar = New-Object System.Windows.Forms.Panel
$bar.Location = New-Object System.Drawing.Point(0, 0)
$bar.Size = New-Object System.Drawing.Size((S 4), (S 78))
$bar.BackColor = $C_ACCENT
$header.Controls.Add($bar)

$lblTitle = New-Object System.Windows.Forms.Label
$lblTitle.Text = 'XBOX 宏盒子'
$lblTitle.Font = $fontTitle
$lblTitle.ForeColor = $C_FG
$lblTitle.AutoSize = $true
$lblTitle.BackColor = $C_PANEL
$lblTitle.Location = New-Object System.Drawing.Point((S 22), (S 6))
$header.Controls.Add($lblTitle)

$lblSub = New-Object System.Windows.Forms.Label
$lblSub.Text = "RP2350 · 硬件级手柄宏 · 电脑侧零软件 · v$version"
$lblSub.Font = $fontSmall
$lblSub.ForeColor = $C_MUTED
$lblSub.AutoSize = $true
$lblSub.BackColor = $C_PANEL
$lblSub.Location = New-Object System.Drawing.Point((S 24), (S 48))
$header.Controls.Add($lblSub)

$dot = New-Object System.Windows.Forms.Panel
$dot.Size = New-Object System.Drawing.Size((S 9), (S 9))
$dot.Location = New-Object System.Drawing.Point((S 690), (S 20))
$dot.BackColor = $C_MUTED
$header.Controls.Add($dot)

$lblPad = New-Object System.Windows.Forms.Label
$lblPad.Text = '手柄未连接'
$lblPad.Font = $fontBold
$lblPad.ForeColor = $C_MUTED
$lblPad.AutoSize = $true
$lblPad.BackColor = $C_PANEL
$lblPad.Location = New-Object System.Drawing.Point((S 706), (S 15))
$header.Controls.Add($lblPad)

$lblPadInfo = New-Object System.Windows.Forms.Label
$lblPadInfo.Text = ''
$lblPadInfo.Font = $fontSmall
$lblPadInfo.ForeColor = $C_MUTED
$lblPadInfo.AutoSize = $true
$lblPadInfo.BackColor = $C_PANEL
$lblPadInfo.Location = New-Object System.Drawing.Point((S 706), (S 38))
$header.Controls.Add($lblPadInfo)

# ---- 通用控件工厂 ----
function New-Section([string]$title, [int]$y, [int]$h) {
    $p = New-Object System.Windows.Forms.Panel
    $p.Location = New-Object System.Drawing.Point((S 16), $y)
    $p.Size = New-Object System.Drawing.Size((S 868), $h)
    $p.BackColor = $C_PANEL
    $form.Controls.Add($p)
    $l = New-Object System.Windows.Forms.Label
    $l.Text = $title
    $l.Font = $fontBold
    $l.ForeColor = $C_ACCENT
    $l.AutoSize = $true
    $l.BackColor = $C_PANEL
    $l.Location = New-Object System.Drawing.Point((S 14), (S 9))
    $p.Controls.Add($l)
    return $p
}

function New-Label($parent, [string]$text, [int]$x, [int]$y, [int]$w, $color) {
    $l = New-Object System.Windows.Forms.Label
    $l.Text = $text
    $l.Location = New-Object System.Drawing.Point($x, $y)
    $l.Size = New-Object System.Drawing.Size($w, (S 20))
    $l.ForeColor = $color
    $l.Font = $fontSmall
    $l.BackColor = $parent.BackColor
    $parent.Controls.Add($l)
    return $l
}

function New-Combo($parent, [int]$x, [int]$y, [int]$w, $items) {
    $c = New-Object System.Windows.Forms.ComboBox
    $c.DropDownStyle = 'DropDownList'
    $c.FlatStyle = 'Flat'
    $c.Location = New-Object System.Drawing.Point($x, $y)
    $c.Size = New-Object System.Drawing.Size($w, (S 24))
    $c.BackColor = $C_INPUT
    $c.ForeColor = $C_FG
    $c.Items.AddRange($items)
    $parent.Controls.Add($c)
    return $c
}

function New-Num($parent, [int]$x, [int]$y, [int]$w, [int]$min, [int]$max, [int]$step, [int]$val) {
    $n = New-Object System.Windows.Forms.NumericUpDown
    $n.Location = New-Object System.Drawing.Point($x, $y)
    $n.Size = New-Object System.Drawing.Size($w, (S 24))
    $n.Minimum = $min; $n.Maximum = $max; $n.Increment = $step; $n.Value = $val
    $n.BackColor = $C_INPUT; $n.ForeColor = $C_FG; $n.BorderStyle = 'FixedSingle'
    $parent.Controls.Add($n)
    return $n
}

function New-Button($parent, [string]$text, [int]$x, [int]$y, [int]$w, [int]$h, $bg, $fg) {
    $b = New-Object System.Windows.Forms.Button
    $b.Text = $text
    $b.Location = New-Object System.Drawing.Point($x, $y)
    $b.Size = New-Object System.Drawing.Size($w, $h)
    $b.FlatStyle = 'Flat'
    $b.FlatAppearance.BorderSize = 0
    $b.BackColor = $bg
    $b.ForeColor = $fg
    $b.Font = $fontBold
    $b.Cursor = [System.Windows.Forms.Cursors]::Hand
    $hv = [System.Drawing.Color]::FromArgb(
        [math]::Min(255, $bg.R + 18), [math]::Min(255, $bg.G + 18), [math]::Min(255, $bg.B + 18))
    $dn = [System.Drawing.Color]::FromArgb(
        [math]::Max(0, $bg.R - 14), [math]::Max(0, $bg.G - 14), [math]::Max(0, $bg.B - 14))
    $b.FlatAppearance.MouseOverBackColor = $hv
    $b.FlatAppearance.MouseDownBackColor = $dn
    $parent.Controls.Add($b)
    return $b
}

# ---- 触发设置 ----
$secTrig = New-Section '触发设置' (S 84) (S 100)

New-Label $secTrig '触发键' (S 16) (S 38) (S 56) $C_MUTED | Out-Null
$cbTrig = New-Combo $secTrig (S 74) (S 34) (S 132) $BUTTONS
$cbTrig.SelectedItem = $script:cfgTrigger
if (-not $cbTrig.SelectedItem) { $cbTrig.SelectedIndex = 0 }

New-Label $secTrig '触发方式' (S 218) (S 38) (S 80) $C_MUTED | Out-Null
$cbMode = New-Combo $secTrig (S 300) (S 34) (S 238) @('toggle · 按一下开 / 再按停','hold · 按住才放')
$cbMode.SelectedIndex = 0
if ($script:cfgMode -eq 'hold') { $cbMode.SelectedIndex = 1 }

New-Label $secTrig '单次按下(ms)' (S 16) (S 70) (S 124) $C_MUTED | Out-Null
$numHold = New-Num $secTrig (S 146) (S 66) (S 84) 10 2000 10 $script:cfgHold

New-Label $secTrig '技能间隔(ms)' (S 246) (S 70) (S 124) $C_MUTED | Out-Null
$numGap = New-Num $secTrig (S 376) (S 66) (S 84) 0 1000 5 $script:cfgGap

New-Label $secTrig '蓄力类技能建议 200~400ms' (S 478) (S 70) (S 380) $C_MUTED | Out-Null

# ---- 技能表 ----
$secSkill = New-Section '技能表' (S 192) (S 352)

New-Label $secSkill '#'          (S 16)  (S 38) (S 24)  $C_MUTED | Out-Null
New-Label $secSkill '名称'       (S 44)  (S 38) (S 130) $C_MUTED | Out-Null
New-Label $secSkill '按键'       (S 196) (S 38) (S 100) $C_MUTED | Out-Null
New-Label $secSkill '冷却(ms)'   (S 312) (S 38) (S 110) $C_MUTED | Out-Null
New-Label $secSkill '抖动±(ms)'  (S 434) (S 38) (S 100) $C_MUTED | Out-Null
New-Label $secSkill '删除'       (S 526) (S 38) (S 46)  $C_MUTED | Out-Null
New-Label $secSkill '按各自冷却独立循环' (S 596) (S 38) (S 240) $C_MUTED | Out-Null

$flow = New-Object System.Windows.Forms.FlowLayoutPanel
$flow.Location = New-Object System.Drawing.Point((S 12), (S 60))
$flow.Size = New-Object System.Drawing.Size((S 842), (S 216))
$flow.FlowDirection = 'TopDown'
$flow.WrapContents = $false
$flow.AutoScroll = $true
$flow.BackColor = $C_PANEL
$secSkill.Controls.Add($flow)

$btnAdd = New-Button $secSkill '+ 添加技能' (S 14) (S 288) (S 112) (S 30) $C_PANEL2 $C_FG
$lblCount = New-Label $secSkill '' (S 136) (S 294) (S 240) $C_MUTED

$script:rows = New-Object System.Collections.ArrayList

function Reindex-Rows {
    $i = 1
    foreach ($r in $script:rows) {
        $r.Idx.Text = "$i"
        $i++
    }
    $lblCount.Text = "共 $($script:rows.Count) 个技能（最多 20 个）"
}

function New-SkillRow($def) {
    $p = New-Object System.Windows.Forms.Panel
    $p.Size = New-Object System.Drawing.Size((S 800), (S 32))
    $p.BackColor = $C_PANEL
    $p.Margin = New-Object System.Windows.Forms.Padding(0, 0, 0, 3)

    $idx = New-Object System.Windows.Forms.Label
    $idx.Text = '1'; $idx.Location = New-Object System.Drawing.Point((S 6), (S 8))
    $idx.Size = New-Object System.Drawing.Size((S 24), (S 18)); $idx.ForeColor = $C_MUTED
    $p.Controls.Add($idx)

    $tb = New-Object System.Windows.Forms.TextBox
    $tb.Text = $def.Name; $tb.Location = New-Object System.Drawing.Point((S 34), (S 5))
    $tb.Size = New-Object System.Drawing.Size((S 144), (S 23))
    $tb.BorderStyle = 'FixedSingle'; $tb.BackColor = $C_INPUT; $tb.ForeColor = $C_FG
    $p.Controls.Add($tb)

    $cb = New-Combo $p (S 186) (S 5) (S 98) $BUTTONS
    $cb.SelectedItem = $def.Btn
    if (-not $cb.SelectedItem) { $cb.SelectedIndex = 0 }

    $ncd = New-Num $p (S 290) (S 5) (S 112) 100 600000 500 ([int]$def.Cd)
    $njt = New-Num $p (S 408) (S 5) (S 104) 0 2000 10 ([int]$def.Jit)

    $row = [pscustomobject]@{ Panel = $p; Idx = $idx; Name = $tb; Btn = $cb; Cd = $ncd; Jit = $njt }
    $script:rows.Add($row) | Out-Null
    $flow.Controls.Add($p)

    $del = New-Button $p '✕' (S 522) (S 4) (S 32) (S 24) $C_PANEL2 $C_MUTED
    $del.Font = $fontUI
    $del.Add_Click({
        $script:rows.Remove($row) | Out-Null
        $flow.Controls.Remove($row.Panel)
        $row.Panel.Dispose()
        Reindex-Rows
    }.GetNewClosure())

    Reindex-Rows
}

foreach ($s in $script:cfgSkills) { New-SkillRow $s }

$btnAdd.Add_Click({
    if ($script:rows.Count -ge 20) { return }
    New-SkillRow ([pscustomobject]@{ Name = "技能$($script:rows.Count + 1)"; Btn = 'A'; Cd = 10000; Jit = 100 })
}.GetNewClosure())

# ---- 操作条 ----
$secAct = New-Section '编译与烧录' (S 552) (S 82)
$btnSave  = New-Button $secAct '保存配置'     (S 12)  (S 38) (S 106) (S 30) $C_PANEL2 $C_FG
$btnBuild = New-Button $secAct '编译固件'     (S 126) (S 38) (S 106) (S 30) $C_PANEL2 $C_FG
$btnFlash = New-Button $secAct '编译并烧录'   (S 240) (S 38) (S 132) (S 30) $C_ACCENT ([System.Drawing.Color]::White)
$btnOpen  = New-Button $secAct '打开项目目录' (S 380) (S 38) (S 132) (S 30) $C_PANEL2 $C_FG
$btnClear = New-Button $secAct '清空日志' (S 524) (S 38) (S 90) (S 30) $C_PANEL2 $C_MUTED
$lblActTip = New-Label $secAct '按住 BOOT 插 USB 自动烧录' (S 626) (S 45) (S 236) $C_MUTED

# ---- 日志 ----
$txtLog = New-Object System.Windows.Forms.TextBox
$txtLog.Location = New-Object System.Drawing.Point((S 16), (S 644))
$txtLog.Size = New-Object System.Drawing.Size((S 868), (S 222))
$txtLog.Multiline = $true
$txtLog.ReadOnly = $true
$txtLog.ScrollBars = 'Vertical'
$txtLog.BackColor = C 16 17 21
$txtLog.ForeColor = C 165 173 186
$txtLog.BorderStyle = 'FixedSingle'
$txtLog.Font = $fontMono
$txtLog.WordWrap = $true
$txtLog.Text = '就绪。'
$form.Controls.Add($txtLog)

function Log([string]$msg) {
    $line = "[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $msg
    $txtLog.AppendText($line + "`r`n") | Out-Null
    $txtLog.SelectionStart = $txtLog.TextLength
    $txtLog.ScrollToCaret()
}

# ---------------- 保存配置 ----------------
$btnSave.Add_Click({ "$(Get-Date -Format HH:mm:ss.fff) click=保存" | Out-File "$env:TEMP\dbg2.txt" -Append -Encoding utf8

    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine('# ---------------------------------------------------------')
    [void]$sb.AppendLine('# Xbox 宏盒子 · 技能配置（界面读写，也可手改）')
    [void]$sb.AppendLine('# TRIGGER  触发键：A B X Y LB RB LT RT DPAD_* LS RS START BACK')
    [void]$sb.AppendLine('# MODE     toggle（按一下开/再按停）| hold（按住才放）')
    [void]$sb.AppendLine('# GAP_MS   两个技能之间最小间隔')
    [void]$sb.AppendLine('# HOLD_MS  每个技能按下保持时间')
    [void]$sb.AppendLine('# SKILL    名称  按键  冷却毫秒  抖动±毫秒   ← 行数不限')
    [void]$sb.AppendLine('# ---------------------------------------------------------')
    [void]$sb.AppendLine("TRIGGER = $($cbTrig.SelectedItem)")
    $m = 'toggle'; if ($cbMode.SelectedIndex -eq 1) { $m = 'hold' }
    [void]$sb.AppendLine("MODE    = $m")
    [void]$sb.AppendLine("GAP_MS  = $([int]$numGap.Value)")
    [void]$sb.AppendLine("HOLD_MS = $([int]$numHold.Value)")
    [void]$sb.AppendLine('')
    foreach ($r in $script:rows) {
        $nm = $r.Name.Text.Trim()
        if (-not $nm) { $nm = '技能' }
        [void]$sb.AppendLine("SKILL $nm $($r.Btn.SelectedItem) $([int]$r.Cd.Value) $([int]$r.Jit.Value)")
    }
    try {
        [System.IO.File]::WriteAllText($script:cfgPath, $sb.ToString(), (New-Object System.Text.UTF8Encoding($false)))
        Log "配置已保存：config\skills.txt（$($script:rows.Count) 个技能）"
        $lblActTip.Text = '配置已保存，点「编译并烧录」生效'
        $lblActTip.ForeColor = $C_OK
    } catch {
        Log "保存失败：$($_.Exception.Message)"
        $lblActTip.Text = '保存失败，看下面日志'
        $lblActTip.ForeColor = $C_ERR
    }
}.GetNewClosure())

# ---------------- 编译 ----------------
$script:buildProc    = $null
$script:pendingFlash = $false
$script:logLineCount = 0
$script:flashDone    = $false
$script:flashTries   = 0

function Start-Build([bool]$thenFlash) {
    if ($script:buildProc -and -not $script:buildProc.HasExited) { Log '编译正在进行，请稍候'; return }
    if (-not (Test-Path $buildBat)) { Log "找不到 build.bat：$buildBat"; return }

    $script:pendingFlash = $thenFlash
    $script:flashDone = $false
    $script:logLineCount = 0
    $script:buildStart = Get-Date
    if (Test-Path $logPath) { Remove-Item $logPath -Force -ErrorAction SilentlyContinue }

    Log '开始编译（首次约 1~2 分钟）...'
    $script:errLineCount = 0
    if (Test-Path $errPath) { Remove-Item $errPath -Force -ErrorAction SilentlyContinue }
    # 用原生重定向，避免 cmd 引号被二次解析（曾经导致找不到 build.bat）
    $script:buildProc = Start-Process -FilePath 'cmd.exe' -ArgumentList '/c', "`"$buildBat`"" -WindowStyle Hidden -PassThru -RedirectStandardOutput $logPath -RedirectStandardError $errPath
    $script:buildT.Start()
}

$script:buildT = New-Object System.Windows.Forms.Timer
$script:buildT.Interval = 250
$script:buildT.Add_Tick({
    if (-not $script:buildProc) { $script:buildT.Stop(); return }

    $all = @(Get-Content $logPath -Encoding Default -ErrorAction SilentlyContinue)
    if ($all.Count -gt $script:logLineCount) {
        $lines = $all[$script:logLineCount..($all.Count - 1)]
        foreach ($l in $lines) { if ($l.Trim()) { $txtLog.AppendText("  $l`r`n") | Out-Null } }
        $script:logLineCount = $all.Count
        $txtLog.SelectionStart = $txtLog.TextLength
        $txtLog.ScrollToCaret()
    }
    $errAll = @(Get-Content $errPath -Encoding Default -ErrorAction SilentlyContinue)
    if ($errAll.Count -gt $script:errLineCount) {
        $elines = $errAll[$script:errLineCount..($errAll.Count - 1)]
        foreach ($l in $elines) { if ($l.Trim()) { $txtLog.AppendText("  ! $l`r`n") | Out-Null } }
        $script:errLineCount = $errAll.Count
        $txtLog.SelectionStart = $txtLog.TextLength
        $txtLog.ScrollToCaret()
    }
    if ($script:buildProc.HasExited) {
        $script:buildT.Stop()
        try { $script:buildProc.WaitForExit() } catch { }
        $code = $null
        try { $code = $script:buildProc.ExitCode } catch { }
        $script:buildProc = $null

        # 退出码偶尔取不到，用「UF2 是不是刚生成」兜底判断
        $fresh = $false
        if (Test-Path $uf2Path) {
            $t = (Get-Item $uf2Path).LastWriteTime
            $fresh = ($t -ge $script:buildStart.AddSeconds(-2))
        }
        $okBuild = ($code -eq 0) -or (($null -eq $code) -and $fresh)

        if ($okBuild -and (Test-Path $uf2Path)) {
            Log '编译成功：firmware\build\xbox_macro.uf2'
            if ($script:pendingFlash) { Begin-Flash } else { Log '点「编译并烧录」可以把固件写进板子' }
        } elseif ($okBuild) {
            Log '编译返回成功但没有生成 UF2，检查 build.bat'
        } else {
            if ($null -eq $code) { Log '编译失败（进程没有返回退出码），看上面日志里的错误行' } else { Log "编译失败（返回码 $code），看上面日志里的错误行" }
        }
    }
})

# ---------------- 烧录 ----------------
$script:bootElapsed = 0
$script:flashTries = 0
$script:bootT = New-Object System.Windows.Forms.Timer
$script:bootT.Interval = 600

# 盘符探测/写盘统一走 scripts\common.ps1 里的 Get-Rp2350Drive / Copy-FirmwareToDrive

function Copy-Firmware([string]$drive) {
    try {
        Copy-FirmwareToDrive $uf2Path $drive | Out-Null
        $kb = [math]::Round((Get-Item $uf2Path).Length / 1KB)
        Log "已写入 $drive\ （$kb KB），板子会自动重启并运行新固件"
        $lblActTip.Text = '烧录完成，板子重启中…'
        $lblActTip.ForeColor = $C_OK
        $script:flashDone = $true
        $script:flashTries = 0
        return $true
    } catch {
        # 盘在写入途中消失 = 板子已经收下文件并重启，这属于成功，不是失败
        if (-not (Test-Path -LiteralPath ($drive.TrimEnd('\') + '\'))) {
            Log "写入时 $drive 盘已消失（板子正在重启），固件已经进去了"
            $lblActTip.Text = '烧录完成，板子重启中…'
            $lblActTip.ForeColor = $C_OK
            $script:flashDone = $true
            $script:flashTries = 0
            return $true
        }
        Log "写入失败（$drive 盘还在）：$(#Requires -Version 5.1
<#
    Xbox 宏盒子 —— 设置界面
    · 深色扁平风格，按系统 DPI 等比缩放（150% 屏也不会被裁）
    · 技能数量可增删（1~20 条）
    · 「编译并烧录」自动等待 BOOTSEL 盘并写入
#>
param([string]$Root)

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

Add-Type -Language CSharp -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public class XIPad {
    [StructLayout(LayoutKind.Sequential)] public struct GP { public ushort b; public byte lt; public byte rt; public short lx; public short ly; public short rx; public short ry; }
    [StructLayout(LayoutKind.Sequential)] public struct ST { public uint pn; public GP g; }
    [DllImport("xinput1_4.dll")] public static extern uint XInputGetState(uint i, ref ST s);
}
'@ -ErrorAction SilentlyContinue

$rootDir = $Root
if (-not $rootDir) { $rootDir = Split-Path -Parent $PSScriptRoot }
# 容错：批处理传参时结尾的 \" 会变成一个字面引号，这里统一清掉
$rootDir = $rootDir.Trim()
$rootDir = $rootDir.Replace('"', '').Replace("'", '')
$rootDir = $rootDir.TrimEnd('\')
try { $rootDir = [System.IO.Path]::GetFullPath($rootDir) } catch { }
if (-not $rootDir -or -not (Test-Path (Join-Path $rootDir 'build.bat'))) {
    $alt = Split-Path -Parent $PSScriptRoot
    if (Test-Path (Join-Path $alt 'build.bat')) { $rootDir = $alt }
}
$cfgPath  = Join-Path $rootDir 'config\skills.txt'
$buildBat = Join-Path $rootDir 'build.bat'
$uf2Path  = Join-Path $rootDir 'firmware\build\xbox_macro.uf2'
$logPath  = Join-Path $env:TEMP 'xboxmacro_build.log'
$errPath  = Join-Path $env:TEMP 'xboxmacro_build.err.log'

$version = '1.3.0'

# 公共函数：盘符探测、写盘重试（scripts\common.ps1）
. (Join-Path $PSScriptRoot 'common.ps1')
$vFile = Join-Path $rootDir 'VERSION'
if (Test-Path $vFile) { $version = (Get-Content $vFile -TotalCount 1).Trim() }
$script:rootDir = $rootDir
$script:cfgPath = $cfgPath
$script:W = 900

$BUTTONS = @('A','B','X','Y','LB','RB','LT','RT','DPAD_UP','DPAD_DOWN','DPAD_LEFT','DPAD_RIGHT','LS','RS','START','BACK')

# ---------------- DPI 缩放 ----------------
Add-Type -Language CSharp -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public class Dpi {
    [DllImport("user32.dll")] static extern bool SetProcessDpiAwarenessContext(IntPtr ctx);
    [DllImport("user32.dll")] static extern uint GetDpiForSystem();
    [DllImport("user32.dll")] static extern int GetDeviceCaps(IntPtr hdc, int index);
    [DllImport("user32.dll")] static extern IntPtr GetDC(IntPtr hwnd);
    [DllImport("user32.dll")] static extern int ReleaseDC(IntPtr hwnd, IntPtr hdc);
    public static uint Init() {
        try { SetProcessDpiAwarenessContext(new IntPtr(-4)); } catch { }
        try { return GetDpiForSystem(); } catch { }
        try {
            IntPtr dc = GetDC(IntPtr.Zero);
            int d = GetDeviceCaps(dc, 88); /* LOGPIXELSX */
            ReleaseDC(IntPtr.Zero, dc);
            if (d > 0) return (uint)d;
        } catch { }
        return 96;
    }
}
'@ -ErrorAction SilentlyContinue

$dpi = 96
try { $dpi = [Dpi]::Init() } catch { $dpi = 96 }
$sc = [double]$dpi / 96.0
if ($sc -lt 1) { $sc = 1 }
if ($sc -gt 2.5) { $sc = 2.5 }
$script:sc = $sc

function S([double]$v) { [int][math]::Round($v * $script:sc) }

# ---------------- 配色 ----------------
function C([int]$r, [int]$g, [int]$b) { [System.Drawing.Color]::FromArgb($r, $g, $b) }
$C_BG      = C 22 24 29
$C_PANEL   = C 33 36 43
$C_PANEL2  = C 44 48 58
$C_INPUT   = C 50 55 66
$C_FG      = C 233 236 241
$C_MUTED   = C 140 147 160
$C_ACCENT  = C 124 92 255
$C_OK      = C 48 209 88
$C_WARN    = C 255 159 10
$C_ERR     = C 255 90 78

$fontUI    = New-Object System.Drawing.Font('Microsoft YaHei UI', [single](9 * $sc))
$fontBold  = New-Object System.Drawing.Font('Microsoft YaHei UI', [single](9 * $sc), [System.Drawing.FontStyle]::Bold)
$fontTitle = New-Object System.Drawing.Font('Microsoft YaHei UI', [single](15 * $sc), [System.Drawing.FontStyle]::Bold)
$fontSmall = New-Object System.Drawing.Font('Microsoft YaHei UI', [single](8 * $sc))
$fontMono  = New-Object System.Drawing.Font('Consolas', [single](8.5 * $sc))

# ---------------- 配置读写 ----------------
$script:cfgTrigger = 'DPAD_LEFT'
$script:cfgMode    = 'toggle'
$script:cfgGap     = 40
$script:cfgHold    = 60

function Load-Config {
    $script:cfgTrigger = 'DPAD_LEFT'; $script:cfgMode = 'toggle'
    $script:cfgGap = 40; $script:cfgHold = 60
    $list = New-Object System.Collections.ArrayList

    if (Test-Path $script:cfgPath) {
        foreach ($line in Get-Content $script:cfgPath -Encoding UTF8) {
            $t = $line.Trim()
            if (-not $t -or $t.StartsWith('#')) { continue }
            $t = $t -replace '\s+#.*$', ''
            if     ($t -match '^TRIGGER\s*=\s*(\S+)') { $script:cfgTrigger = $Matches[1].ToUpper() }
            elseif ($t -match '^MODE\s*=\s*(\S+)')    { $script:cfgMode = $Matches[1].ToLower() }
            elseif ($t -match '^GAP_MS\s*=\s*(\d+)')  { $script:cfgGap = [int]$Matches[1] }
            elseif ($t -match '^HOLD_MS\s*=\s*(\d+)') { $script:cfgHold = [int]$Matches[1] }
            elseif ($t -match '^SKILL\s+(\S+)\s+(\S+)\s+(\d+)\s+(\d+)') {
                [void]$list.Add([pscustomobject]@{
                    Name = $Matches[1]; Btn = $Matches[2].ToUpper()
                    Cd = [int]$Matches[3]; Jit = [int]$Matches[4]
                })
            }
        }
    }

    if ($list.Count -eq 0) {
        $d = @(
            @('技能1','Y',8000,120), @('技能2','B',12000,150), @('技能3','X',6000,80),
            @('技能4','RB',20000,200), @('技能5','LB',15000,180)
        )
        foreach ($x in $d) {
            [void]$list.Add([pscustomobject]@{ Name=$x[0]; Btn=$x[1]; Cd=$x[2]; Jit=$x[3] })
        }
    }
    $script:cfgSkills = $list
}
Load-Config

# ---------------- 窗体 ----------------
$form = New-Object System.Windows.Forms.Form
$form.Text = "Xbox 宏盒子 · v$version"
$form.AutoScaleMode = 'None'
$form.ClientSize = New-Object System.Drawing.Size((S 900), (S 880))
$form.StartPosition = 'Manual'
$form.BackColor = $C_BG
$form.ForeColor = $C_FG
$form.Font = $fontUI
$form.FormBorderStyle = 'FixedSingle'
$form.MaximizeBox = $false

# ---- 顶栏 ----
$header = New-Object System.Windows.Forms.Panel
$header.Location = New-Object System.Drawing.Point(0, 0)
$header.Size = New-Object System.Drawing.Size((S 900), (S 78))
$header.BackColor = $C_PANEL
$form.Controls.Add($header)

$bar = New-Object System.Windows.Forms.Panel
$bar.Location = New-Object System.Drawing.Point(0, 0)
$bar.Size = New-Object System.Drawing.Size((S 4), (S 78))
$bar.BackColor = $C_ACCENT
$header.Controls.Add($bar)

$lblTitle = New-Object System.Windows.Forms.Label
$lblTitle.Text = 'XBOX 宏盒子'
$lblTitle.Font = $fontTitle
$lblTitle.ForeColor = $C_FG
$lblTitle.AutoSize = $true
$lblTitle.BackColor = $C_PANEL
$lblTitle.Location = New-Object System.Drawing.Point((S 22), (S 6))
$header.Controls.Add($lblTitle)

$lblSub = New-Object System.Windows.Forms.Label
$lblSub.Text = "RP2350 · 硬件级手柄宏 · 电脑侧零软件 · v$version"
$lblSub.Font = $fontSmall
$lblSub.ForeColor = $C_MUTED
$lblSub.AutoSize = $true
$lblSub.BackColor = $C_PANEL
$lblSub.Location = New-Object System.Drawing.Point((S 24), (S 48))
$header.Controls.Add($lblSub)

$dot = New-Object System.Windows.Forms.Panel
$dot.Size = New-Object System.Drawing.Size((S 9), (S 9))
$dot.Location = New-Object System.Drawing.Point((S 690), (S 20))
$dot.BackColor = $C_MUTED
$header.Controls.Add($dot)

$lblPad = New-Object System.Windows.Forms.Label
$lblPad.Text = '手柄未连接'
$lblPad.Font = $fontBold
$lblPad.ForeColor = $C_MUTED
$lblPad.AutoSize = $true
$lblPad.BackColor = $C_PANEL
$lblPad.Location = New-Object System.Drawing.Point((S 706), (S 15))
$header.Controls.Add($lblPad)

$lblPadInfo = New-Object System.Windows.Forms.Label
$lblPadInfo.Text = ''
$lblPadInfo.Font = $fontSmall
$lblPadInfo.ForeColor = $C_MUTED
$lblPadInfo.AutoSize = $true
$lblPadInfo.BackColor = $C_PANEL
$lblPadInfo.Location = New-Object System.Drawing.Point((S 706), (S 38))
$header.Controls.Add($lblPadInfo)

# ---- 通用控件工厂 ----
function New-Section([string]$title, [int]$y, [int]$h) {
    $p = New-Object System.Windows.Forms.Panel
    $p.Location = New-Object System.Drawing.Point((S 16), $y)
    $p.Size = New-Object System.Drawing.Size((S 868), $h)
    $p.BackColor = $C_PANEL
    $form.Controls.Add($p)
    $l = New-Object System.Windows.Forms.Label
    $l.Text = $title
    $l.Font = $fontBold
    $l.ForeColor = $C_ACCENT
    $l.AutoSize = $true
    $l.BackColor = $C_PANEL
    $l.Location = New-Object System.Drawing.Point((S 14), (S 9))
    $p.Controls.Add($l)
    return $p
}

function New-Label($parent, [string]$text, [int]$x, [int]$y, [int]$w, $color) {
    $l = New-Object System.Windows.Forms.Label
    $l.Text = $text
    $l.Location = New-Object System.Drawing.Point($x, $y)
    $l.Size = New-Object System.Drawing.Size($w, (S 20))
    $l.ForeColor = $color
    $l.Font = $fontSmall
    $l.BackColor = $parent.BackColor
    $parent.Controls.Add($l)
    return $l
}

function New-Combo($parent, [int]$x, [int]$y, [int]$w, $items) {
    $c = New-Object System.Windows.Forms.ComboBox
    $c.DropDownStyle = 'DropDownList'
    $c.FlatStyle = 'Flat'
    $c.Location = New-Object System.Drawing.Point($x, $y)
    $c.Size = New-Object System.Drawing.Size($w, (S 24))
    $c.BackColor = $C_INPUT
    $c.ForeColor = $C_FG
    $c.Items.AddRange($items)
    $parent.Controls.Add($c)
    return $c
}

function New-Num($parent, [int]$x, [int]$y, [int]$w, [int]$min, [int]$max, [int]$step, [int]$val) {
    $n = New-Object System.Windows.Forms.NumericUpDown
    $n.Location = New-Object System.Drawing.Point($x, $y)
    $n.Size = New-Object System.Drawing.Size($w, (S 24))
    $n.Minimum = $min; $n.Maximum = $max; $n.Increment = $step; $n.Value = $val
    $n.BackColor = $C_INPUT; $n.ForeColor = $C_FG; $n.BorderStyle = 'FixedSingle'
    $parent.Controls.Add($n)
    return $n
}

function New-Button($parent, [string]$text, [int]$x, [int]$y, [int]$w, [int]$h, $bg, $fg) {
    $b = New-Object System.Windows.Forms.Button
    $b.Text = $text
    $b.Location = New-Object System.Drawing.Point($x, $y)
    $b.Size = New-Object System.Drawing.Size($w, $h)
    $b.FlatStyle = 'Flat'
    $b.FlatAppearance.BorderSize = 0
    $b.BackColor = $bg
    $b.ForeColor = $fg
    $b.Font = $fontBold
    $b.Cursor = [System.Windows.Forms.Cursors]::Hand
    $hv = [System.Drawing.Color]::FromArgb(
        [math]::Min(255, $bg.R + 18), [math]::Min(255, $bg.G + 18), [math]::Min(255, $bg.B + 18))
    $dn = [System.Drawing.Color]::FromArgb(
        [math]::Max(0, $bg.R - 14), [math]::Max(0, $bg.G - 14), [math]::Max(0, $bg.B - 14))
    $b.FlatAppearance.MouseOverBackColor = $hv
    $b.FlatAppearance.MouseDownBackColor = $dn
    $parent.Controls.Add($b)
    return $b
}

# ---- 触发设置 ----
$secTrig = New-Section '触发设置' (S 84) (S 100)

New-Label $secTrig '触发键' (S 16) (S 38) (S 56) $C_MUTED | Out-Null
$cbTrig = New-Combo $secTrig (S 74) (S 34) (S 132) $BUTTONS
$cbTrig.SelectedItem = $script:cfgTrigger
if (-not $cbTrig.SelectedItem) { $cbTrig.SelectedIndex = 0 }

New-Label $secTrig '触发方式' (S 218) (S 38) (S 80) $C_MUTED | Out-Null
$cbMode = New-Combo $secTrig (S 300) (S 34) (S 238) @('toggle · 按一下开 / 再按停','hold · 按住才放')
$cbMode.SelectedIndex = 0
if ($script:cfgMode -eq 'hold') { $cbMode.SelectedIndex = 1 }

New-Label $secTrig '单次按下(ms)' (S 16) (S 70) (S 124) $C_MUTED | Out-Null
$numHold = New-Num $secTrig (S 146) (S 66) (S 84) 10 2000 10 $script:cfgHold

New-Label $secTrig '技能间隔(ms)' (S 246) (S 70) (S 124) $C_MUTED | Out-Null
$numGap = New-Num $secTrig (S 376) (S 66) (S 84) 0 1000 5 $script:cfgGap

New-Label $secTrig '蓄力类技能建议 200~400ms' (S 478) (S 70) (S 380) $C_MUTED | Out-Null

# ---- 技能表 ----
$secSkill = New-Section '技能表' (S 192) (S 352)

New-Label $secSkill '#'          (S 16)  (S 38) (S 24)  $C_MUTED | Out-Null
New-Label $secSkill '名称'       (S 44)  (S 38) (S 130) $C_MUTED | Out-Null
New-Label $secSkill '按键'       (S 196) (S 38) (S 100) $C_MUTED | Out-Null
New-Label $secSkill '冷却(ms)'   (S 312) (S 38) (S 110) $C_MUTED | Out-Null
New-Label $secSkill '抖动±(ms)'  (S 434) (S 38) (S 100) $C_MUTED | Out-Null
New-Label $secSkill '删除'       (S 526) (S 38) (S 46)  $C_MUTED | Out-Null
New-Label $secSkill '按各自冷却独立循环' (S 596) (S 38) (S 240) $C_MUTED | Out-Null

$flow = New-Object System.Windows.Forms.FlowLayoutPanel
$flow.Location = New-Object System.Drawing.Point((S 12), (S 60))
$flow.Size = New-Object System.Drawing.Size((S 842), (S 216))
$flow.FlowDirection = 'TopDown'
$flow.WrapContents = $false
$flow.AutoScroll = $true
$flow.BackColor = $C_PANEL
$secSkill.Controls.Add($flow)

$btnAdd = New-Button $secSkill '+ 添加技能' (S 14) (S 288) (S 112) (S 30) $C_PANEL2 $C_FG
$lblCount = New-Label $secSkill '' (S 136) (S 294) (S 240) $C_MUTED

$script:rows = New-Object System.Collections.ArrayList

function Reindex-Rows {
    $i = 1
    foreach ($r in $script:rows) {
        $r.Idx.Text = "$i"
        $i++
    }
    $lblCount.Text = "共 $($script:rows.Count) 个技能（最多 20 个）"
}

function New-SkillRow($def) {
    $p = New-Object System.Windows.Forms.Panel
    $p.Size = New-Object System.Drawing.Size((S 800), (S 32))
    $p.BackColor = $C_PANEL
    $p.Margin = New-Object System.Windows.Forms.Padding(0, 0, 0, 3)

    $idx = New-Object System.Windows.Forms.Label
    $idx.Text = '1'; $idx.Location = New-Object System.Drawing.Point((S 6), (S 8))
    $idx.Size = New-Object System.Drawing.Size((S 24), (S 18)); $idx.ForeColor = $C_MUTED
    $p.Controls.Add($idx)

    $tb = New-Object System.Windows.Forms.TextBox
    $tb.Text = $def.Name; $tb.Location = New-Object System.Drawing.Point((S 34), (S 5))
    $tb.Size = New-Object System.Drawing.Size((S 144), (S 23))
    $tb.BorderStyle = 'FixedSingle'; $tb.BackColor = $C_INPUT; $tb.ForeColor = $C_FG
    $p.Controls.Add($tb)

    $cb = New-Combo $p (S 186) (S 5) (S 98) $BUTTONS
    $cb.SelectedItem = $def.Btn
    if (-not $cb.SelectedItem) { $cb.SelectedIndex = 0 }

    $ncd = New-Num $p (S 290) (S 5) (S 112) 100 600000 500 ([int]$def.Cd)
    $njt = New-Num $p (S 408) (S 5) (S 104) 0 2000 10 ([int]$def.Jit)

    $row = [pscustomobject]@{ Panel = $p; Idx = $idx; Name = $tb; Btn = $cb; Cd = $ncd; Jit = $njt }
    $script:rows.Add($row) | Out-Null
    $flow.Controls.Add($p)

    $del = New-Button $p '✕' (S 522) (S 4) (S 32) (S 24) $C_PANEL2 $C_MUTED
    $del.Font = $fontUI
    $del.Add_Click({
        $script:rows.Remove($row) | Out-Null
        $flow.Controls.Remove($row.Panel)
        $row.Panel.Dispose()
        Reindex-Rows
    }.GetNewClosure())

    Reindex-Rows
}

foreach ($s in $script:cfgSkills) { New-SkillRow $s }

$btnAdd.Add_Click({
    if ($script:rows.Count -ge 20) { return }
    New-SkillRow ([pscustomobject]@{ Name = "技能$($script:rows.Count + 1)"; Btn = 'A'; Cd = 10000; Jit = 100 })
}.GetNewClosure())

# ---- 操作条 ----
$secAct = New-Section '编译与烧录' (S 552) (S 82)
$btnSave  = New-Button $secAct '保存配置'     (S 12)  (S 38) (S 106) (S 30) $C_PANEL2 $C_FG
$btnBuild = New-Button $secAct '编译固件'     (S 126) (S 38) (S 106) (S 30) $C_PANEL2 $C_FG
$btnFlash = New-Button $secAct '编译并烧录'   (S 240) (S 38) (S 132) (S 30) $C_ACCENT ([System.Drawing.Color]::White)
$btnOpen  = New-Button $secAct '打开项目目录' (S 380) (S 38) (S 132) (S 30) $C_PANEL2 $C_FG
$btnClear = New-Button $secAct '清空日志' (S 524) (S 38) (S 90) (S 30) $C_PANEL2 $C_MUTED
$lblActTip = New-Label $secAct '按住 BOOT 插 USB 自动烧录' (S 626) (S 45) (S 236) $C_MUTED

# ---- 日志 ----
$txtLog = New-Object System.Windows.Forms.TextBox
$txtLog.Location = New-Object System.Drawing.Point((S 16), (S 644))
$txtLog.Size = New-Object System.Drawing.Size((S 868), (S 222))
$txtLog.Multiline = $true
$txtLog.ReadOnly = $true
$txtLog.ScrollBars = 'Vertical'
$txtLog.BackColor = C 16 17 21
$txtLog.ForeColor = C 165 173 186
$txtLog.BorderStyle = 'FixedSingle'
$txtLog.Font = $fontMono
$txtLog.WordWrap = $true
$txtLog.Text = '就绪。'
$form.Controls.Add($txtLog)

function Log([string]$msg) {
    $line = "[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $msg
    $txtLog.AppendText($line + "`r`n") | Out-Null
    $txtLog.SelectionStart = $txtLog.TextLength
    $txtLog.ScrollToCaret()
}

# ---------------- 保存配置 ----------------
$btnSave.Add_Click({ "$(Get-Date -Format HH:mm:ss.fff) click=保存" | Out-File "$env:TEMP\dbg2.txt" -Append -Encoding utf8

    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine('# ---------------------------------------------------------')
    [void]$sb.AppendLine('# Xbox 宏盒子 · 技能配置（界面读写，也可手改）')
    [void]$sb.AppendLine('# TRIGGER  触发键：A B X Y LB RB LT RT DPAD_* LS RS START BACK')
    [void]$sb.AppendLine('# MODE     toggle（按一下开/再按停）| hold（按住才放）')
    [void]$sb.AppendLine('# GAP_MS   两个技能之间最小间隔')
    [void]$sb.AppendLine('# HOLD_MS  每个技能按下保持时间')
    [void]$sb.AppendLine('# SKILL    名称  按键  冷却毫秒  抖动±毫秒   ← 行数不限')
    [void]$sb.AppendLine('# ---------------------------------------------------------')
    [void]$sb.AppendLine("TRIGGER = $($cbTrig.SelectedItem)")
    $m = 'toggle'; if ($cbMode.SelectedIndex -eq 1) { $m = 'hold' }
    [void]$sb.AppendLine("MODE    = $m")
    [void]$sb.AppendLine("GAP_MS  = $([int]$numGap.Value)")
    [void]$sb.AppendLine("HOLD_MS = $([int]$numHold.Value)")
    [void]$sb.AppendLine('')
    foreach ($r in $script:rows) {
        $nm = $r.Name.Text.Trim()
        if (-not $nm) { $nm = '技能' }
        [void]$sb.AppendLine("SKILL $nm $($r.Btn.SelectedItem) $([int]$r.Cd.Value) $([int]$r.Jit.Value)")
    }
    try {
        [System.IO.File]::WriteAllText($script:cfgPath, $sb.ToString(), (New-Object System.Text.UTF8Encoding($false)))
        Log "配置已保存：config\skills.txt（$($script:rows.Count) 个技能）"
        $lblActTip.Text = '配置已保存，点「编译并烧录」生效'
        $lblActTip.ForeColor = $C_OK
    } catch {
        Log "保存失败：$($_.Exception.Message)"
        $lblActTip.Text = '保存失败，看下面日志'
        $lblActTip.ForeColor = $C_ERR
    }
}.GetNewClosure())

# ---------------- 编译 ----------------
$script:buildProc    = $null
$script:pendingFlash = $false
$script:logLineCount = 0
$script:flashDone    = $false
$script:flashTries   = 0

function Start-Build([bool]$thenFlash) {
    if ($script:buildProc -and -not $script:buildProc.HasExited) { Log '编译正在进行，请稍候'; return }
    if (-not (Test-Path $buildBat)) { Log "找不到 build.bat：$buildBat"; return }

    $script:pendingFlash = $thenFlash
    $script:flashDone = $false
    $script:logLineCount = 0
    $script:buildStart = Get-Date
    if (Test-Path $logPath) { Remove-Item $logPath -Force -ErrorAction SilentlyContinue }

    Log '开始编译（首次约 1~2 分钟）...'
    $script:errLineCount = 0
    if (Test-Path $errPath) { Remove-Item $errPath -Force -ErrorAction SilentlyContinue }
    # 用原生重定向，避免 cmd 引号被二次解析（曾经导致找不到 build.bat）
    $script:buildProc = Start-Process -FilePath 'cmd.exe' -ArgumentList '/c', "`"$buildBat`"" -WindowStyle Hidden -PassThru -RedirectStandardOutput $logPath -RedirectStandardError $errPath
    $script:buildT.Start()
}

$script:buildT = New-Object System.Windows.Forms.Timer
$script:buildT.Interval = 250
$script:buildT.Add_Tick({
    if (-not $script:buildProc) { $script:buildT.Stop(); return }

    $all = @(Get-Content $logPath -Encoding Default -ErrorAction SilentlyContinue)
    if ($all.Count -gt $script:logLineCount) {
        $lines = $all[$script:logLineCount..($all.Count - 1)]
        foreach ($l in $lines) { if ($l.Trim()) { $txtLog.AppendText("  $l`r`n") | Out-Null } }
        $script:logLineCount = $all.Count
        $txtLog.SelectionStart = $txtLog.TextLength
        $txtLog.ScrollToCaret()
    }
    $errAll = @(Get-Content $errPath -Encoding Default -ErrorAction SilentlyContinue)
    if ($errAll.Count -gt $script:errLineCount) {
        $elines = $errAll[$script:errLineCount..($errAll.Count - 1)]
        foreach ($l in $elines) { if ($l.Trim()) { $txtLog.AppendText("  ! $l`r`n") | Out-Null } }
        $script:errLineCount = $errAll.Count
        $txtLog.SelectionStart = $txtLog.TextLength
        $txtLog.ScrollToCaret()
    }
    if ($script:buildProc.HasExited) {
        $script:buildT.Stop()
        try { $script:buildProc.WaitForExit() } catch { }
        $code = $null
        try { $code = $script:buildProc.ExitCode } catch { }
        $script:buildProc = $null

        # 退出码偶尔取不到，用「UF2 是不是刚生成」兜底判断
        $fresh = $false
        if (Test-Path $uf2Path) {
            $t = (Get-Item $uf2Path).LastWriteTime
            $fresh = ($t -ge $script:buildStart.AddSeconds(-2))
        }
        $okBuild = ($code -eq 0) -or (($null -eq $code) -and $fresh)

        if ($okBuild -and (Test-Path $uf2Path)) {
            Log '编译成功：firmware\build\xbox_macro.uf2'
            if ($script:pendingFlash) { Begin-Flash } else { Log '点「编译并烧录」可以把固件写进板子' }
        } elseif ($okBuild) {
            Log '编译返回成功但没有生成 UF2，检查 build.bat'
        } else {
            if ($null -eq $code) { Log '编译失败（进程没有返回退出码），看上面日志里的错误行' } else { Log "编译失败（返回码 $code），看上面日志里的错误行" }
        }
    }
})

# ---------------- 烧录 ----------------
$script:bootElapsed = 0
$script:flashTries = 0
$script:bootT = New-Object System.Windows.Forms.Timer
$script:bootT.Interval = 600

# 盘符探测/写盘统一走 scripts\common.ps1 里的 Get-Rp2350Drive / Copy-FirmwareToDrive

function Copy-Firmware([string]$drive) {
    try {
        Copy-FirmwareToDrive $uf2Path $drive | Out-Null
        $kb = [math]::Round((Get-Item $uf2Path).Length / 1KB)
        Log "已写入 $drive\ （$kb KB），板子会自动重启并运行新固件"
        $lblActTip.Text = '烧录完成，板子重启中…'
        $lblActTip.ForeColor = $C_OK
        $script:flashDone = $true
        $script:flashTries = 0
        return $true
    } catch {
        Log "写入失败：$($_.Exception.Message)"
        $lblActTip.Text = '写入失败，拔插一次再试'
        $lblActTip.ForeColor = $C_ERR
    }
    return $false
}function Begin-Flash {
    if (-not (Test-Path $uf2Path)) { Log '找不到 UF2，请先编译'; return }
    $d = Get-Rp2350Drive
    if ($d) { Copy-Firmware $d; $script:bootT.Start(); return }
    $script:bootElapsed = 0
    $lblActTip.Text = '等待 BOOTSEL 盘…'
    $lblActTip.ForeColor = $C_WARN
    Log '请按住板子 BOOT 键，再把 USB 插上（60 秒内检测到会自动烧录）'
    $script:bootT.Start()
}

$script:bootT.Add_Tick({
    $script:bootElapsed += 0.6
    $d = Get-Rp2350Drive

    if ($script:flashDone) {
        if (-not $d) {
            $script:bootT.Stop()
            Log '板子已重启，正在等电脑重新认出手柄（最多 10 秒）...'
            $lblActTip.Text = '等电脑重新识别手柄…'
            $lblActTip.ForeColor = $C_WARN
            $script:verifyLeft = 66   # 66 × 150ms ≈ 10 秒
        }
        return
    }

    if ($d) {
        $script:bootT.Stop()
        $script:flashTries = [int]$script:flashTries + 1
        if ($script:flashTries -gt 6) {
            Log '多次写入失败：请拔掉 USB，按住 BOOT 重新插上，再点一次「编译并烧录」'
            return
        }
        if ($script:flashTries -eq 1) { Log "检测到 BOOTSEL 盘 $d，开始写入..." }
        Copy-Firmware $d
        if (-not $script:flashDone) { $script:bootT.Start() }
        return
    }

    if ($script:bootElapsed -ge 60) {
        $script:bootT.Stop()
        Log '60 秒内没检测到 BOOT 盘，重新点一次「编译并烧录」'
        $lblActTip.Text = '未检测到 BOOTSEL 盘'
        $lblActTip.ForeColor = $C_ERR
    }
})

$btnBuild.Add_Click({ Start-Build $false }.GetNewClosure())
$btnFlash.Add_Click({ Start-Build $true }.GetNewClosure())
$btnOpen.Add_Click({ Start-Process explorer.exe $script:rootDir }.GetNewClosure())
$btnClear.Add_Click({ $txtLog.Text = ''; Log '日志已清空' }.GetNewClosure())

# ---------------- 手柄状态 ----------------
$script:st = New-Object XIPad+ST
$script:padMiss = 0      # 连续失败次数，避免烧录重启瞬间闪一下"未连接"
$script:verifyLeft = 0   # 烧录后等电脑重新认出手柄的倒计时
$timerPad = New-Object System.Windows.Forms.Timer
$timerPad.Interval = 150
$timerPad.Add_Tick({
    $r = [XIPad]::XInputGetState(0, [ref]$script:st)

    # 刚烧完：等板子重启后电脑重新枚举，这段时间不报"未连接"
    if ($script:verifyLeft -gt 0) {
        if ($r -eq 0) {
            $script:verifyLeft = 0
            $lblActTip.Text = '烧录完成，固件已生效'
            $lblActTip.ForeColor = $C_OK
            Log '电脑已重新认出手柄，固件生效'
        } else {
            $script:verifyLeft--
            if ($script:verifyLeft -eq 0) {
                $lblActTip.Text = '板子重启了但没认出手柄'
                $lblActTip.ForeColor = $C_ERR
                Log '板子重启后电脑没认出手柄：先拔插一次 Type-C；不行换一根能传数据的线；再不行重新点「编译并烧录」'
            }
        }
    }

    if ($r -eq 0) {
        $script:padMiss = 0
        $dot.BackColor = $C_OK
        $lblPad.Text = '手柄在线'
        $lblPad.ForeColor = $C_OK
        $b = $script:st.g.b
        $tips = @()
        if ($b -band 0x0001) { $tips += '上' }
        if ($b -band 0x0002) { $tips += '下' }
        if ($b -band 0x0004) { $tips += '左' }
        if ($b -band 0x0008) { $tips += '右' }
        if ($b -band 0x0010) { $tips += 'START' }
        if ($b -band 0x0020) { $tips += 'BACK' }
        if ($b -band 0x0040) { $tips += 'LS' }
        if ($b -band 0x0080) { $tips += 'RS' }
        if ($b -band 0x0100) { $tips += 'LB' }
        if ($b -band 0x0200) { $tips += 'RB' }
        if ($b -band 0x1000) { $tips += 'A' }
        if ($b -band 0x2000) { $tips += 'B' }
        if ($b -band 0x4000) { $tips += 'X' }
        if ($b -band 0x8000) { $tips += 'Y' }
        $info = "LT $($script:st.g.lt)  RT $($script:st.g.rt)"
        if ($tips.Count -gt 0) { $info = ($tips -join ' ') + '   ' + $info }
        $lblPadInfo.Text = $info
        $lblPadInfo.ForeColor = $C_MUTED
    } else {
        $script:padMiss = [int]$script:padMiss + 1
        if ($script:padMiss -lt 8) { return }        # 1.2 秒内保持上次显示，不闪
        if ($script:verifyLeft -gt 0) { return }     # 烧录重启窗口内不报未连接
        $dot.BackColor = $C_MUTED
        $lblPad.Text = '手柄未连接'
        $lblPad.ForeColor = $C_MUTED
        $lblPadInfo.Text = ''
    }
})

$form.Add_Shown({
    $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    $x = [int](($wa.Width - $form.Width) / 2)
    $y = [int](($wa.Height - $form.Height) / 2)
    if ($x -lt 0) { $x = 0 }
    if ($y -lt 0) { $y = 0 }
    if (($y + $form.Height) -gt $wa.Height) { $y = [math]::Max(0, $wa.Height - $form.Height) }
    $form.Location = New-Object System.Drawing.Point($x, $y)
    $timerPad.Start()
})
$form.Add_FormClosing({ $timerPad.Stop(); $script:buildT.Stop(); $script:bootT.Stop() })

Log "项目目录：$script:rootDir"
Log "配置：$script:cfgPath"
if (-not (Test-Path $script:cfgPath)) { Log '提示：还没有 config\skills.txt，点「保存配置」会新建' }

[void]$form.ShowDialog()
.Exception.Message)"
        $lblActTip.Text = '写入失败，拔插一次再试'
        $lblActTip.ForeColor = $C_ERR
    }
    return $false
}

function Begin-Flash {
    if (-not (Test-Path $uf2Path)) { Log '找不到 UF2，请先编译'; return }
    $d = Get-Rp2350Drive
    if ($d) { Copy-Firmware $d; $script:bootT.Start(); return }
    $script:bootElapsed = 0
    $lblActTip.Text = '等待 BOOTSEL 盘…'
    $lblActTip.ForeColor = $C_WARN
    Log '请按住板子 BOOT 键，再把 USB 插上（60 秒内检测到会自动烧录）'
    $script:bootT.Start()
}

$script:bootT.Add_Tick({
    $script:bootElapsed += 0.6
    $d = Get-Rp2350Drive

    if ($script:flashDone) {
        if (-not $d) {
            $script:bootT.Stop()
            Log '板子已重启，正在等电脑重新认出手柄（最多 10 秒）...'
            $lblActTip.Text = '等电脑重新识别手柄…'
            $lblActTip.ForeColor = $C_WARN
            $script:verifyLeft = 66   # 66 × 150ms ≈ 10 秒
        }
        return
    }

    if ($d) {
        $script:bootT.Stop()
        $script:flashTries = [int]$script:flashTries + 1
        if ($script:flashTries -gt 6) {
            Log '多次写入失败：请拔掉 USB，按住 BOOT 重新插上，再点一次「编译并烧录」'
            return
        }
        if ($script:flashTries -eq 1) { Log "检测到 BOOTSEL 盘 $d，开始写入..." }
        Copy-Firmware $d
        if (-not $script:flashDone) { $script:bootT.Start() }
        return
    }

    if ($script:bootElapsed -ge 60) {
        $script:bootT.Stop()
        Log '60 秒内没检测到 BOOT 盘，重新点一次「编译并烧录」'
        $lblActTip.Text = '未检测到 BOOTSEL 盘'
        $lblActTip.ForeColor = $C_ERR
    }
})

$btnBuild.Add_Click({ Start-Build $false }.GetNewClosure())
$btnFlash.Add_Click({ Start-Build $true }.GetNewClosure())
$btnOpen.Add_Click({ Start-Process explorer.exe $script:rootDir }.GetNewClosure())
$btnClear.Add_Click({ $txtLog.Text = ''; Log '日志已清空' }.GetNewClosure())

# ---------------- 手柄状态 ----------------
$script:st = New-Object XIPad+ST
$script:padMiss = 0      # 连续失败次数，避免烧录重启瞬间闪一下"未连接"
$script:verifyLeft = 0   # 烧录后等电脑重新认出手柄的倒计时
$timerPad = New-Object System.Windows.Forms.Timer
$timerPad.Interval = 150
$timerPad.Add_Tick({
    $r = [XIPad]::XInputGetState(0, [ref]$script:st)

    # 刚烧完：等板子重启后电脑重新枚举，这段时间不报"未连接"
    if ($script:verifyLeft -gt 0) {
        if ($r -eq 0) {
            $script:verifyLeft = 0
            $lblActTip.Text = '烧录完成，固件已生效'
            $lblActTip.ForeColor = $C_OK
            Log '电脑已重新认出手柄，固件生效'
        } else {
            $script:verifyLeft--
            if ($script:verifyLeft -eq 0) {
                $lblActTip.Text = '板子重启了但没认出手柄'
                $lblActTip.ForeColor = $C_ERR
                Log '板子重启后电脑没认出手柄：先拔插一次 Type-C；不行换一根能传数据的线；再不行重新点「编译并烧录」'
            }
        }
    }

    if ($r -eq 0) {
        $script:padMiss = 0
        $dot.BackColor = $C_OK
        $lblPad.Text = '手柄在线'
        $lblPad.ForeColor = $C_OK
        $b = $script:st.g.b
        $tips = @()
        if ($b -band 0x0001) { $tips += '上' }
        if ($b -band 0x0002) { $tips += '下' }
        if ($b -band 0x0004) { $tips += '左' }
        if ($b -band 0x0008) { $tips += '右' }
        if ($b -band 0x0010) { $tips += 'START' }
        if ($b -band 0x0020) { $tips += 'BACK' }
        if ($b -band 0x0040) { $tips += 'LS' }
        if ($b -band 0x0080) { $tips += 'RS' }
        if ($b -band 0x0100) { $tips += 'LB' }
        if ($b -band 0x0200) { $tips += 'RB' }
        if ($b -band 0x1000) { $tips += 'A' }
        if ($b -band 0x2000) { $tips += 'B' }
        if ($b -band 0x4000) { $tips += 'X' }
        if ($b -band 0x8000) { $tips += 'Y' }
        $info = "LT $($script:st.g.lt)  RT $($script:st.g.rt)"
        if ($tips.Count -gt 0) { $info = ($tips -join ' ') + '   ' + $info }
        $lblPadInfo.Text = $info
        $lblPadInfo.ForeColor = $C_MUTED
    } else {
        $script:padMiss = [int]$script:padMiss + 1
        if ($script:padMiss -lt 8) { return }        # 1.2 秒内保持上次显示，不闪
        if ($script:verifyLeft -gt 0) { return }     # 烧录重启窗口内不报未连接
        $dot.BackColor = $C_MUTED
        $lblPad.Text = '手柄未连接'
        $lblPad.ForeColor = $C_MUTED
        $lblPadInfo.Text = ''
    }
})

$form.Add_Shown({
    $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    $x = [int](($wa.Width - $form.Width) / 2)
    $y = [int](($wa.Height - $form.Height) / 2)
    if ($x -lt 0) { $x = 0 }
    if ($y -lt 0) { $y = 0 }
    if (($y + $form.Height) -gt $wa.Height) { $y = [math]::Max(0, $wa.Height - $form.Height) }
    $form.Location = New-Object System.Drawing.Point($x, $y)
    $timerPad.Start()
})
$form.Add_FormClosing({ $timerPad.Stop(); $script:buildT.Stop(); $script:bootT.Stop() })

Log "项目目录：$script:rootDir"
Log "配置：$script:cfgPath"
if (-not (Test-Path $script:cfgPath)) { Log '提示：还没有 config\skills.txt，点「保存配置」会新建' }

[void]$form.ShowDialog()
