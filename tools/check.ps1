# 只读环境自检：不写注册表、不重启 explorer、不创建遮罩。
# 用来确认「这台机器能不能跑这个工具」，以及排查切换失败的原因。
$ErrorActionPreference = 'Continue'

$root = Split-Path -Parent $PSScriptRoot          # tools\ 的上一级
if ([string]::IsNullOrEmpty($root)) { $root = Split-Path -Parent $MyInvocation.MyCommand.Path }
if ([string]::IsNullOrEmpty($root)) { $root = (Get-Location).Path }

$out = New-Object System.Collections.ArrayList
$fails = 0
$warns = 0

function Line([string]$s) { [void]$out.Add($s) }
function Item([string]$level, [string]$text) {
    switch ($level) {
        'OK'   { [void]$out.Add('  [OK]   ' + $text) }
        'WARN' { [void]$out.Add('  [ ! ]  ' + $text); $script:warns++ }
        'FAIL' { [void]$out.Add('  [ X ]  ' + $text); $script:fails++ }
        default { [void]$out.Add('         ' + $text) }
    }
}

Line 'TaskbarMode 环境自检'
Line ('=' * 52)
Line ('时间: ' + (Get-Date).ToString('yyyy-MM-dd HH:mm:ss'))
Line ''

# ---------- 系统 ----------
Line '[系统]'
try {
    $cv = Get-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction Stop
    # ProductName 在从 Win10 升级上来的机器上仍然是 "Windows 10 ..."，只能靠 build 号判断
    $osName = if ([int]$cv.CurrentBuild -ge 22000) { 'Windows 11' } else { [string]$cv.ProductName }
    Item 'OK' ("{0} {1} (build {2})" -f $osName, $cv.DisplayVersion, $cv.CurrentBuild)
} catch {
    Item 'WARN' '无法读取 Windows 版本信息'
}

$isAdmin = $false
try {
    $idn = [Security.Principal.WindowsIdentity]::GetCurrent()
    $isAdmin = (New-Object Security.Principal.WindowsPrincipal -ArgumentList $idn).IsInRole(
        [Security.Principal.WindowsBuiltInRole]::Administrator)
} catch { }
if ($isAdmin) { Item 'OK' '当前已是管理员权限' } else { Item 'WARN' '当前不是管理员（切换时会自动提权）' }

Item 'INFO' ('项目目录: ' + $root)

foreach ($f in @('apply-mode.ps1', 'toggle-mode.vbs', 'logo.ico', 'config.json',
                 'presets\mod-settings.json', 'transitions\fade.ps1', 'tools\create-shortcut.vbs')) {
    if (Test-Path (Join-Path $root $f)) { Item 'OK' ('存在: ' + $f) }
    else { Item 'FAIL' ('缺失: ' + $f) }
}
Line ''

# ---------- 配置 ----------
Line '[配置]'
$cfg = @{
    mods = @(
        @{ id = 'windows-11-taskbar-styler';        onA = $true;  onB = $false },
        @{ id = 'taskbar-auto-hide-when-maximized'; onA = $true;  onB = $false },
        @{ id = 'taskbar-icon-size';                onA = $true;  onB = $false },
        @{ id = 'taskbar-dock-animation';           onA = $true;  onB = $true  }
    )
    hideIconsInA  = $true
    autoHideByteA = 3
    autoHideByteB = 2
}
$cfgPath = Join-Path $root 'config.json'
if (Test-Path $cfgPath) {
    try {
        $fileCfg = Get-Content $cfgPath -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($key in @($cfg.Keys)) {
            $prop = $fileCfg.PSObject.Properties[$key]
            if ($null -ne $prop) { $cfg[$key] = $prop.Value }
        }
        Item 'OK' 'config.json 解析成功'
    } catch {
        Item 'FAIL' ('config.json 解析失败: ' + $_.Exception.Message)
    }
} else {
    Item 'WARN' '没有 config.json，将使用内置默认值'
}

Line ''
Line '[要管理的 mod]'
foreach ($m in @($cfg.mods)) {
    $id = [string]$m.id
    $key = "HKLM:\SOFTWARE\Windhawk\Engine\Mods\$id"
    if (-not (Test-Path $key)) {
        Item 'FAIL' ("$id  未安装（注册表里没有这个 mod）")
        continue
    }
    $dis = (Get-ItemProperty -Path $key -Name 'Disabled' -ErrorAction SilentlyContinue).Disabled
    $cur = if ($null -eq $dis) { '未设置' } elseif ([int]$dis -eq 0) { '启用' } else { '禁用' }
    $a = if ([bool]$m.onA) { '开' } else { '关' }
    $b = if ([bool]$m.onB) { '开' } else { '关' }
    Item 'OK' ("{0,-42} A={1} B={2}  当前={3}" -f $id, $a, $b, $cur)
}
Line ''

# ---------- 依赖 ----------
Line '[依赖]'
$svc = Get-Service -Name 'Windhawk' -ErrorAction SilentlyContinue
if ($null -eq $svc) { Item 'FAIL' 'Windhawk 服务未安装' }
elseif ($svc.Status -eq 'Running') { Item 'OK' 'Windhawk 服务: 运行中' }
else { Item 'WARN' ('Windhawk 服务: ' + $svc.Status) }

$ex = Get-Process -Name explorer -ErrorAction SilentlyContinue
if ($ex) { Item 'OK' 'explorer.exe: 运行中' } else { Item 'FAIL' 'explorer.exe: 没有运行' }

$we = Get-Process -Name 'wallpaper32', 'wallpaper64' -ErrorAction SilentlyContinue
if ($we) { Item 'OK' 'Wallpaper Engine: 运行中（会多等一会儿壁纸层）' }
else { Item 'INFO' 'Wallpaper Engine: 未运行（跳过壁纸等待）' }
Line ''

# ---------- 当前状态 ----------
Line '[当前状态]'
$stuck = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StuckRects3'
$byte = $null
try {
    $s = (Get-Item $stuck -ErrorAction Stop).GetValue('Settings')
    if ($null -ne $s) { $byte = [int]$s[8] }
} catch { }
if ($null -eq $byte) { Item 'WARN' '自动隐藏字节: 读不到（StuckRects3 不存在）' }
else {
    $txt = switch ($byte) { 2 { '关闭' } 3 { '开启' } default { '未知' } }
    Item 'INFO' ("自动隐藏字节: 0x{0:X2} ({1})" -f $byte, $txt)
}

try {
    $hi = (Get-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -Name 'HideIcons' -ErrorAction SilentlyContinue).HideIcons
    if ($null -eq $hi) { Item 'INFO' '桌面图标: 未设置（默认显示）' }
    elseif ([int]$hi -eq 1) { Item 'INFO' '桌面图标: 隐藏' }
    else { Item 'INFO' '桌面图标: 显示' }
} catch { Item 'WARN' '读不到桌面图标状态' }
Line ''

# ---------- 内嵌组件 ----------
Line '[内嵌组件]'
# 主脚本靠 Add-Type 现场编译 P/Invoke 辅助类，被杀软 AMSI 拦截时整条流程都会失效。
# 这里只验证「编译机制本身可用」，不代表完整脚本一定不被拦。
try {
    Add-Type -TypeDefinition 'public class TmcProbe { public static int V = 1; }' -ErrorAction Stop
    Item 'OK' '可以现场编译 C#（AMSI 未拦截）'
} catch {
    Item 'FAIL' ('现场编译被拒绝: ' + $_.Exception.Message)
}
Line ''

# ---------- 结论 ----------
Line ('=' * 52)
if ($fails -eq 0 -and $warns -eq 0) {
    Line '结论: 一切正常，可以直接切换。'
} elseif ($fails -eq 0) {
    Line ("结论: 可以切换，但有 {0} 项需要注意（见上面的 [ ! ]）。" -f $warns)
} else {
    Line ("结论: 发现 {0} 个会导致失败的问题（见上面的 [ X ]），先把它们解决再切换。" -f $fails)
}
Line ''
Line '提示：这份报告只读取状态，没有修改任何设置。'

$reportPath = Join-Path $root 'check-report.txt'
try {
    ($out -join "`r`n") | Out-File -FilePath $reportPath -Encoding utf8
    Start-Process -FilePath 'notepad.exe' -ArgumentList ('"' + $reportPath + '"')
} catch {
    # 写不了文件就直接打印到控制台
    $out | ForEach-Object { Write-Output $_ }
}
