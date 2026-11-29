param(
    [Parameter(Mandatory=$true)][ValidateSet('A','B')][string]$Mode
)

$ErrorActionPreference = 'Continue'

# 脚本所在目录，不写死路径（别人 clone 到任何位置都能跑）
$base = $PSScriptRoot
if ([string]::IsNullOrEmpty($base)) { $base = Split-Path -Parent $MyInvocation.MyCommand.Path }
if ([string]::IsNullOrEmpty($base)) { $base = (Get-Location).Path }

$log  = Join-Path $base 'switch-log.txt'
$lock = Join-Path $base 'switching.lock'

function Log($msg) {
    try { Add-Content -Path $log -Value ("[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $msg) -Encoding UTF8 } catch { }
}

# ---------- log rotation ----------
# 超过 256KB 就滚一份，只留上一代，避免日志无限长
try {
    if ((Test-Path $log) -and ((Get-Item $log).Length -gt 262144)) {
        Move-Item -Path $log -Destination (Join-Path $base 'switch-log.1.txt') -Force
    }
} catch { }

# ---------- configuration ----------
# 内置默认值；同目录下有 config.json 时逐项覆盖（不需要全部重写）
$cfg = @{
    mods = @(
        @{ id = 'windows-11-taskbar-styler';        onA = $true;  onB = $false },
        @{ id = 'taskbar-auto-hide-when-maximized'; onA = $true;  onB = $false },
        @{ id = 'taskbar-icon-size';                onA = $true;  onB = $false },
        @{ id = 'taskbar-dock-animation';           onA = $true;  onB = $true  }
    )
    transition        = 'fade'
    hideIconsInA            = $true
    enableAutoHideToggle    = $true
    enableDesktopIconToggle = $true
    restoreExplorerWindows  = $true
    verboseLog        = $false
    autoHideByteA     = 3
    autoHideByteB     = 2
    overlayColor      = @(0, 0, 0)
    fadeInSteps       = 20
    fadeInDelayMs     = 25
    holdMs            = 250
    fadeOutSteps      = 12
    fadeOutDelayMs    = 25
    wallpaperSettleMs = 700
    readyTimeoutMs    = 8000
    readyStableMs     = 300
}

$cfgPath = Join-Path $base 'config.json'
if (Test-Path $cfgPath) {
    try {
        $fileCfg = Get-Content $cfgPath -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($key in @($cfg.Keys)) {
            $prop = $fileCfg.PSObject.Properties[$key]
            if ($null -ne $prop) { $cfg[$key] = $prop.Value }
        }
    } catch {
        Log ('config.json 读取失败，改用内置默认值: ' + $_.Exception.Message)
    }
}

# 默认只记关键节点。排障时把 config.json 的 verboseLog 改成 true，
# 才会输出"saved/restored/post-switch focus"这类诊断细节。
$script:verboseLog = [bool]$cfg.verboseLog

function LogV($msg) {
    if ($script:verboseLog) { Log $msg }
}

# 提前加载 WinForms：即使后面要中止，也能弹框告诉用户（而不是静默失败）
try { Add-Type -AssemblyName System.Windows.Forms } catch { }
try { Add-Type -AssemblyName System.Drawing } catch { }

# ---------- elevation check ----------
# 后面要写 HKLM 和杀 explorer，没有管理员权限就趁早退出，别让用户看一场黑屏
$isAdmin = $false
try {
    $idn = [Security.Principal.WindowsIdentity]::GetCurrent()
    $isAdmin = (New-Object Security.Principal.WindowsPrincipal -ArgumentList $idn).IsInRole(
        [Security.Principal.WindowsBuiltInRole]::Administrator)
} catch { }
if (-not $isAdmin) {
    Log 'not elevated, aborting'
    try {
        [System.Windows.Forms.MessageBox]::Show(
            "需要管理员权限才能切换任务栏模式。`r`n`r`n请通过桌面快捷方式启动（它会自动提权）。",
            'TaskbarMode', 'OK', 'Warning') | Out-Null
    } catch { }
    exit 1
}

# ---------- concurrency guard ----------
# 防止双击 / 连按热键时两个切换并行跑。锁里记 PID，靠"那个进程还在不在"判断，
# 而不是纯靠时间——走回退路径时单次切换可能超过 25 秒。
if (Test-Path $lock) {
    $busy = $false
    try {
        $raw = Get-Content -Path $lock -Raw -ErrorAction Stop
        $ownerPid = 0
        if ([int]::TryParse((($raw -split '\|')[0]).Trim(), [ref]$ownerPid)) {
            if (Get-Process -Id $ownerPid -ErrorAction SilentlyContinue) { $busy = $true }
        }
    } catch { }
    # 解析不出来（旧格式 / 空文件）时退回按时间判断
    if (-not $busy) {
        try {
            $age = ((Get-Date) - (Get-Item $lock).CreationTime).TotalSeconds
            if ($age -lt 5) { $busy = $true }
        } catch { }
    }
    if ($busy) {
        Log "skip $Mode : another switch still running"
        exit 0
    }
    Remove-Item $lock -Force -ErrorAction SilentlyContinue
}
$curPid = $PID
try { [System.IO.File]::WriteAllText($lock, ('{0}|{1}' -f $curPid, (Get-Date).ToString('o'))) } catch { }

# ---------- transition (covers the explorer-restart black flash) ----------
# 遮罩的实现被拆到 transitions\<name>.ps1，由 config.json 的 transition 指定。
# 契约只有三个函数：Cover-Begin / Cover-Pump / Cover-End（详见 README 二创一节）。
$transitionName = [string]$cfg.transition
if ([string]::IsNullOrEmpty($transitionName)) { $transitionName = 'fade' }
$transitionPath = Join-Path $base ('transitions\' + $transitionName + '.ps1')
if (-not (Test-Path $transitionPath)) {
    Log ("transition '$transitionName' not found, falling back to fade")
    $transitionName = 'fade'
    $transitionPath = Join-Path $base 'transitions\fade.ps1'
}
. $transitionPath
LogV ("transition loaded: $transitionName")

# 转场之间传递状态的唯一载体。Overlay 由转场自己填，State 给转场自己用。
$cover = @{
    Base    = $base
    Config  = $cfg
    Overlay = $null
    State   = @{}
}

# 泵消息的同时等待：直接 Start-Sleep 会把整个界面冻结
function Pump-Ms([int]$ms) {
    $e = 0
    while ($e -lt $ms) {
        Cover-Pump $cover
        Start-Sleep -Milliseconds 15
        $e += 15
    }
}

try {

# 遮罩必须在动注册表之前完全盖住，否则用户会先看到任务栏消失
try { Cover-Begin $cover } catch { Log ('cover begin failed: ' + $_.Exception.Message) }
LogV 'cover up'

Log "=== switch to $Mode ==="

$whModeErr = $null
# 杀软 AMSI 可能整个拦掉内嵌 C#，必须兜住，否则后面 [WhMode] 全部失效
try {
Add-Type -TypeDefinition @'
using System;
using System.Text;
using System.Runtime.InteropServices;

public class WhMode {
    public delegate bool EnumProc(IntPtr hWnd, IntPtr lParam);

    [DllImport("user32.dll")]
    public static extern bool EnumWindows(EnumProc cb, IntPtr lParam);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern int GetClassName(IntPtr hWnd, StringBuilder sb, int max);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern IntPtr FindWindowEx(IntPtr parent, IntPtr after, string cls, string win);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern IntPtr FindWindow(string cls, string win);

    [DllImport("user32.dll")]
    public static extern IntPtr GetForegroundWindow();

    [DllImport("user32.dll")]
    public static extern bool SetForegroundWindow(IntPtr hWnd);

    [DllImport("user32.dll")]
    public static extern IntPtr SendMessage(IntPtr hWnd, uint msg, IntPtr wParam, IntPtr lParam);

    public static IntPtr FindDefView() {
        IntPtr result = IntPtr.Zero;
        EnumWindows(delegate(IntPtr h, IntPtr l) {
            StringBuilder sb = new StringBuilder(256);
            GetClassName(h, sb, 256);
            string cls = sb.ToString();
            if (cls == "Progman" || cls == "WorkerW") {
                IntPtr dv = FindWindowEx(h, IntPtr.Zero, "SHELLDLL_DefView", null);
                if (dv != IntPtr.Zero) { result = dv; return false; }
            }
            return true;
        }, IntPtr.Zero);
        return result;
    }

    public static void ToggleIcons() {
        IntPtr dv = FindDefView();
        if (dv != IntPtr.Zero) SendMessage(dv, 0x111, (IntPtr)0x7402, IntPtr.Zero);
    }

    // EnumChildWindows recursively - Wallpaper Engine's window sits under a
    // WorkerW that is itself a child of Progman (two levels deep).
    public delegate bool EnumProc2(IntPtr hWnd, IntPtr lParam);
    [DllImport("user32.dll")]
    public static extern bool EnumChildWindows(IntPtr parent, EnumProc2 cb, IntPtr lParam);

    public static IntPtr FindInDesktop(string cls) {
        IntPtr result = IntPtr.Zero;
        EnumWindows(delegate(IntPtr h, IntPtr l) {
            StringBuilder cb = new StringBuilder(256);
            GetClassName(h, cb, 256);
            if (cb.ToString() == "Progman") {
                EnumChildWindows(h, delegate(IntPtr ch, IntPtr l2) {
                    StringBuilder cc = new StringBuilder(256);
                    GetClassName(ch, cc, 256);
                    if (cc.ToString() == cls) { result = ch; return false; }
                    return true;
                }, IntPtr.Zero);
                return result == IntPtr.Zero;
            }
            return true;
        }, IntPtr.Zero);
        return result;
    }

    // SysListView32 under SHELLDLL_DefView = desktop icon layer has been drawn
    public static bool DesktopReady() {
        IntPtr dv = FindDefView();
        if (dv == IntPtr.Zero) return false;
        return FindWindowEx(dv, IntPtr.Zero, "SysListView32", null) != IntPtr.Zero;
    }

    // Wallpaper Engine re-overlaid the desktop (its video wallpaper window is back)
    public static bool WallpaperReady() {
        return FindInDesktop("WPEVideoWallpaper") != IntPtr.Zero;
    }

    // explorer 重启后任务栏会重新拿到前台焦点，而它内部第一个可聚焦元素就是
    // 开始按钮，于是开始按钮会显示成"被选中"的高亮。这里只在任务栏确实是前台
    // 窗口时才动手，把焦点交给桌面，避免干扰其它情况。
    public static string ClearTaskbarFocus() {
        IntPtr fg = GetForegroundWindow();
        if (fg == IntPtr.Zero) return "no-foreground";

        StringBuilder sb = new StringBuilder(256);
        GetClassName(fg, sb, 256);
        string cls = sb.ToString();

        if (cls != "Shell_TrayWnd" && cls != "Shell_SecondaryTrayWnd") {
            return "foreground is " + cls + " (left alone)";
        }

        IntPtr prog = FindWindow("Progman", null);
        if (prog == IntPtr.Zero) return "taskbar focused, but Progman not found";

        bool ok = SetForegroundWindow(prog);
        return "taskbar focused -> desktop, cleared=" + ok;
    }
}
'@
    if (-not ([System.Management.Automation.PSTypeName]'WhMode').Type) { throw 'WhMode type not registered' }
} catch {
    $whModeErr = $_.Exception.Message
}
if ($null -ne $whModeErr) {
    Log ('Add-Type FAILED: ' + $whModeErr)
    try { if ($null -ne $cover.Overlay) { $cover.Overlay.Hide() } } catch { }
    try {
        [System.Windows.Forms.MessageBox]::Show(
            ("切换已取消：脚本内嵌组件无法编译。`r`n`r`n最常见原因是杀毒软件拦截了内嵌代码（AMSI）。`r`n`r`n把脚本所在目录加入杀软白名单后重试。`r`n`r`n" + $whModeErr),
            'TaskbarMode', 'OK', 'Error') | Out-Null
    } catch { }
    throw 'WhMode unavailable'
}


$adv   = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
$stuck = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StuckRects3'

function Get-HideIcons {
    $v = (Get-ItemProperty -Path $adv -Name 'HideIcons' -ErrorAction SilentlyContinue).HideIcons
    if ($null -eq $v) { 0 } else { [int]$v }
}

function Get-AutoHideByte {
    $s = (Get-Item $stuck -ErrorAction SilentlyContinue).GetValue('Settings')
    if ($null -eq $s) { return $null }
    return [int]$s[8]
}

# ---------- 1. mod switches ----------
# 从 config.json 的 onA / onB 展开成本次要写的开关
$mods = @()
foreach ($m in @($cfg.mods)) {
    $on = if ($Mode -eq 'A') { [bool]$m.onA } else { [bool]$m.onB }
    $mods += @{ id = [string]$m.id; on = $on }
}

# Check whether every mod that should be active has its DLL injected in explorer,
# and no mod that should be off is still loaded.
function Get-ModsState {
    $loaded = @()
    $ex = Get-Process -Name explorer -ErrorAction SilentlyContinue
    if ($ex) {
        try { $loaded = @($ex.Modules | ForEach-Object { $_.ModuleName }) } catch { }
    }
    $ok = $true
    $detail = @()
    foreach ($m in $mods) {
        $prefix = $m.id + '_'
        $present = [bool]($loaded | Where-Object { $_ -like "$prefix*" } | Select-Object -First 1)
        $should = [bool]$m.on
        if ($present -ne $should) { $ok = $false }
        $detail += ("{0}={1}/{2}" -f $m.id, $(if($present){'in'}else{'out'}), $(if($should){'want-in'}else{'want-out'}))
    }
    return @{ ok = $ok; detail = ($detail -join ', ') }
}

# Wait until mods are injected AND the desktop icon layer is drawn.
# Keeps the cover opaque while waiting. Returns after stable for $stableMs.
function Wait-UntilReady($cover, $maxMs, $stableMs, $needWallpaper, $wallpaperSettleMs) {
    $elapsed = 0
    $stable = 0
    $lastDetail = ''
    $desk = $false
    $wp = $true
    # when a wallpaper layer exists, keep the cover longer so its video can
    # finish the post-restart hiccup and play smoothly before we fade out
    $target = if ($needWallpaper) { $wallpaperSettleMs } else { $stableMs }

    while ($elapsed -lt $maxMs) {
        # 泵消息 + 保持置顶（节流在转场内部，避免每帧全屏重合成）
        Cover-Pump $cover

        # 便宜的信号（找窗口）每 100ms 采一次：桌面图标层 + 壁纸层
        if ($elapsed % 100 -lt 15) {
            $desk = $false
            try { $desk = [WhMode]::DesktopReady() } catch { }
            $wp = $true
            if ($needWallpaper) {
                $wp = $false
                try { $wp = [WhMode]::WallpaperReady() } catch { }
            }
            if ($desk -and $wp) { $stable += 100 } else { $stable = 0 }
        }

        # 稳定够了再做那次很重的检查（枚举 explorer 的全部模块，一次上百毫秒）
        if ($stable -ge $target) {
            $ms = Get-ModsState
            $lastDetail = $ms.detail
            if ($ms.ok) {
                Log ("ready: mods OK, desktop drawn, wallpaper={0}, stable {1}ms (target {2}) ({3})" -f $wp, $stable, $target, $lastDetail)
                return $true
            }
            $stable = 0
        }

        Start-Sleep -Milliseconds 15
        $elapsed += 15
    }
    Log ("ready TIMEOUT after {0}ms, last: {1} (desk={2} wp={3} need={4})" -f $elapsed, $lastDetail, $desk, $wp, $needWallpaper)
    return $false
}

# ---------- 记住并恢复打开的文件夹窗口 ----------
# 重启 explorer 会关掉所有文件夹窗口。切换前把路径记下来，切换完成后原样打开。
$script:savedFolders = $null
# 区分"真的没开窗口"和"读不到窗口列表"——后者必须报出来，否则用户会以为功能没生效
$script:folderEnumOk = $false

function Get-OpenExplorerFolders {
    $list = @()
    $shell = $null
    try {
        $shell = New-Object -ComObject Shell.Application
        $script:folderEnumOk = $true
        foreach ($w in @($shell.Windows())) {
            try {
                $url = [string]$w.LocationURL
                if ([string]::IsNullOrEmpty($url)) { continue }
                $u = New-Object System.Uri -ArgumentList @($url)
                if (-not $u.IsFile) { continue }
                $p = $u.LocalPath
                if (-not [string]::IsNullOrEmpty($p) -and (Test-Path -LiteralPath $p)) { $list += $p }
            } catch { }
        }
    } catch {
        $script:folderEnumOk = $false
    }
    if ($null -ne $shell) {
        try { [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($shell) } catch { }
    }
    return @($list | Select-Object -Unique)
}

function Restore-ExplorerFolders($folders) {
    if ($null -eq $folders) { return 0 }
    $n = 0
    foreach ($f in @($folders)) {
        # 切换期间路径可能被删掉/断开，再确认一次，免得 explorer 弹错误框
        if (-not (Test-Path -LiteralPath $f)) { continue }
        try {
            Start-Process -FilePath 'explorer.exe' -ArgumentList ('"' + $f + '"')
            $n++
            Start-Sleep -Milliseconds 120
        } catch { }
    }
    return $n
}

# Kill explorer and wait for Windows to resurrect it.
function Restart-ExplorerShell($cover) {
    # 第一次进来时记下打开的文件夹；回退路径会再调一次，不能覆盖第一次的记录
    if ($null -eq $script:savedFolders) {
        $script:savedFolders = Get-OpenExplorerFolders
        LogV ("saved {0} open folder(s)" -f @($script:savedFolders).Count)
        if (-not $script:folderEnumOk) {
            Log 'WARN: 读不到窗口列表（Shell COM 不可用），切换后不会恢复文件夹窗口'
        }
    }

    Log 'restart explorer (wait for auto-restart)'
    Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue

    $ready = $false
    for ($i = 0; $i -lt 16; $i++) {
        # 这 300ms 里持续泵消息，遮罩上的动画才不会僵住
        for ($j = 0; $j -lt 15; $j++) {
            Cover-Pump $cover
            Start-Sleep -Milliseconds 20
        }
        $ex2 = Get-Process -Name explorer -ErrorAction SilentlyContinue
        if ($ex2 -and [WhMode]::FindDefView() -ne [IntPtr]::Zero) { $ready = $true; break }
    }
    LogV ("explorer auto-restarted={0}" -f $ready)

    if (-not $ready) {
        # 只有 explorer 真的没起来才手动拉。它已经在跑的时候再 Start 一次，
        # 会在你桌面上多开一个文件夹窗口 —— 这正是"我明明没开、它却自己弹出来"的原因。
        if (Get-Process -Name explorer -ErrorAction SilentlyContinue) {
            Log 'explorer running but desktop not ready yet, keep waiting'
        } else {
            Log 'shell not running, starting explorer'
            try { Start-Process -FilePath 'explorer.exe' } catch { }
        }
        for ($i = 0; $i -lt 20; $i++) {
            for ($j = 0; $j -lt 15; $j++) {
                Cover-Pump $cover
                Start-Sleep -Milliseconds 20
            }
            if ([WhMode]::FindDefView() -ne [IntPtr]::Zero) { $ready = $true; break }
        }
        LogV ("explorer manual ready={0}" -f $ready)
    }
    return $ready
}

# remember whether a third-party wallpaper layer (Wallpaper Engine) is active
# before we restart explorer, so we can wait for it to come back
$needWallpaper = $false
try { $needWallpaper = [WhMode]::WallpaperReady() } catch { }
LogV ("wallpaper layer active before switch: {0}" -f $needWallpaper)

# how long everything must stay stable before we dare to fade out
$wallpaperSettleS = [int]$cfg.wallpaperSettleMs

Log 'write mod state (service left running)'

foreach ($m in $mods) {
    $val = if ($m.on) { 0 } else { 1 }
    try {
        Set-ItemProperty -Path "HKLM:\SOFTWARE\Windhawk\Engine\Mods\$($m.id)" -Name 'Disabled' -Value $val -Type DWord -ErrorAction Stop
        Log ("{0} -> Disabled={1}" -f $m.id, $val)
    } catch {
        Log ("FAILED {0}: {1}" -f $m.id, $_.Exception.Message)
    }
}

# ---------- 2. native auto-hide (optional, taskbar only) ----------
$needRestart = $false
if ([bool]$cfg.enableAutoHideToggle) {
    $wantByte = if ($Mode -eq 'A') { [int]$cfg.autoHideByteA } else { [int]$cfg.autoHideByteB }
    $curByte = Get-AutoHideByte
    if ($null -ne $curByte -and $curByte -ne $wantByte) {
        try {
            $s = (Get-Item $stuck).GetValue('Settings')
            $s[8] = [byte]$wantByte
            Set-ItemProperty -Path $stuck -Name 'Settings' -Value $s -Type Binary -ErrorAction Stop
            Log ("autohide byte 0x{0:X2} -> 0x{1:X2}" -f $curByte, $wantByte)
            $needRestart = $true
        } catch {
            Log ("autohide write FAILED: " + $_.Exception.Message)
        }
    } else {
        if ($null -eq $curByte) {
            Log 'autohide byte not found (StuckRects3 missing?)'
        } else {
            Log ("autohide byte already 0x{0:X2}" -f $curByte)
        }
    }
} else {
    LogV 'auto-hide toggle disabled by config'
}

# 服务没重启，给它一点时间把注册表的新状态读进去
Pump-Ms 120

# ---------- 3. did the mod state apply without restart? ----------
# 用全体 mod 的实际注入状态判断，而不是写死某一个任务栏 mod。
$stateBefore = Get-ModsState
LogV ("mods before restart: " + $stateBefore.detail)
if (-not $stateBefore.ok) { $needRestart = $true }

# ---------- 4. one restart if necessary ----------
if ($needRestart) {
    Restart-ExplorerShell $cover | Out-Null
    # wait until mods are injected + desktop icons drawn, instead of a blind fixed delay
    Log 'waiting for mods + desktop to be ready'
    Wait-UntilReady $cover $cfg.readyTimeoutMs $cfg.readyStableMs $needWallpaper $wallpaperSettleS | Out-Null
}

# 服务没停，mod 有可能根本没被重新读取。用真实注入状态验证一次，
# 只有确认失败才退回老办法（停服务 → 重写 → 启服务 → 再重启 explorer）。
$stateNow = $null
if ($needRestart) { $stateNow = Get-ModsState }
if ($needRestart -and -not $stateNow.ok) {
    Log ('mods NOT applied, fallback to service restart (' + $stateNow.detail + ')')
    try {
        Stop-Service -Name 'Windhawk' -Force -ErrorAction SilentlyContinue
        Pump-Ms 600
        foreach ($m in $mods) {
            $val = if ($m.on) { 0 } else { 1 }
            Set-ItemProperty -Path "HKLM:\SOFTWARE\Windhawk\Engine\Mods\$($m.id)" -Name 'Disabled' -Value $val -Type DWord -ErrorAction SilentlyContinue
        }
        Start-Service -Name 'Windhawk' -ErrorAction SilentlyContinue
        Pump-Ms 1200
        Restart-ExplorerShell $cover | Out-Null
        Wait-UntilReady $cover $cfg.readyTimeoutMs $cfg.readyStableMs $needWallpaper $wallpaperSettleS | Out-Null
    } catch {
        Log ('fallback failed: ' + $_.Exception.Message)
    }
}

# ---------- 5. desktop icons (optional) ----------
if ([bool]$cfg.enableDesktopIconToggle) {
    $wantHideA = if ([bool]$cfg.hideIconsInA) { 1 } else { 0 }
    $wantHide  = if ($Mode -eq 'A') { $wantHideA } else { 1 - $wantHideA }
    $cur = Get-HideIcons
    if ($cur -ne $wantHide) {
        [WhMode]::ToggleIcons()
        Pump-Ms 350
        $now = Get-HideIcons
        if ($now -ne $wantHide) {
            [WhMode]::ToggleIcons()
            Pump-Ms 300
            $now = Get-HideIcons
        }
        Log ("icons {0} -> {1} (want {2})" -f $cur, $now, $wantHide)
    } else {
        Log ("icons already ok ({0})" -f $cur)
    }
} else {
    LogV 'desktop icon toggle disabled by config'
}

# ---------- 5b. 把切换前打开的文件夹恢复回来 ----------
# 放在遮罩还盖着的时候做，这样揭幕时窗口已经在了，不会看见它们一个个弹出来。
if ([bool]$cfg.restoreExplorerWindows -and $null -ne $script:savedFolders) {
    $saved = @($script:savedFolders)
    if ($saved.Count -gt 0) {
        $n = Restore-ExplorerFolders $saved
        LogV ("restored {0} folder window(s)" -f $n)
    } else {
        LogV 'no folder windows to restore'
    }
}

# ---------- 6. persist ----------
try { [System.IO.File]::WriteAllText((Join-Path $base 'mode.state'), $Mode) } catch { }
Log "=== done $Mode ==="

} finally {
    # 遮罩的收尾全部交给转场：停留、淡出、关窗、把光标还回来
    try { Cover-End $cover } catch { Log ('cover end failed: ' + $_.Exception.Message) }

    # explorer 重启后任务栏会重新拿到前台焦点，开始按钮因此显示成"被选中"。
    # 只在任务栏确实是前台窗口时才把焦点交还桌面，其它情况不动。
    try { LogV ('post-switch focus: ' + [WhMode]::ClearTaskbarFocus()) } catch { }

    Remove-Item $lock -Force -ErrorAction SilentlyContinue
}
