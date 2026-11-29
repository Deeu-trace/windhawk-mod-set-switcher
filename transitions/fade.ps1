# 默认转场：全屏纯色遮罩 + 淡入 / 停留 / 淡出
#
# 契约（apply-mode.ps1 会 dot-source 本文件并调用这三个函数）：
#   Cover-Begin $ctx   创建并显示遮罩。返回时屏幕必须已经被完全盖住。
#   Cover-Pump  $ctx   等待期间被反复调用：泵消息 + 维持置顶。必须很快返回。
#   Cover-End   $ctx   撤掉遮罩、释放资源、把光标还回去。
#
# $ctx 是 hashtable：
#   Base     项目根目录
#   Config   $cfg 配置表（含时间参数、overlayColor 等）
#   Overlay  本转场创建的顶层窗体；没有就留 $null
#   State    本转场自己用的状态
#
# 硬性要求：遮罩窗体必须属于 PowerShell 进程，不能是 explorer 的子窗口，
# 否则 explorer 重启时它会跟着一起消失，盖住的意义就没了。

function Nudge-Cursor {
    # ShowCursor()/Hide() 只改内部计数，指针要等下一次刷新才变。
    # 把指针挪 1px 再挪回来强制刷新；走两遍，因为窗体刚出现时
    # 第一遍可能还没落到它身上（指针仍在旧窗口）。
    for ($n = 0; $n -lt 2; $n++) {
        try {
            $p = [System.Windows.Forms.Cursor]::Position
            $r = [System.Windows.Forms.SystemInformation]::VirtualScreen
            $dx = 1
            if ($p.X -ge ($r.Right - 1)) { $dx = -1 }
            $nx = $p.X + $dx
            [System.Windows.Forms.Cursor]::Position = New-Object System.Drawing.Point($nx, $p.Y)
            [System.Windows.Forms.Application]::DoEvents()
            [System.Windows.Forms.Cursor]::Position = $p
            [System.Windows.Forms.Application]::DoEvents()
        } catch { }
        if ($n -eq 0) { Start-Sleep -Milliseconds 25 }
    }
}

function Cover-Begin($ctx) {
    $cfg = $ctx.Config

    $form = New-Object System.Windows.Forms.Form
    $form.FormBorderStyle = 'None'
    $form.StartPosition = 'Manual'
    $vs = [System.Windows.Forms.SystemInformation]::VirtualScreen
    $form.Bounds = New-Object System.Drawing.Rectangle($vs.X, $vs.Y, $vs.Width, $vs.Height)
    $oc = $cfg.overlayColor
    $form.BackColor = [System.Drawing.Color]::FromArgb([int]$oc[0], [int]$oc[1], [int]$oc[2])
    $form.TopMost = $true
    $form.ShowInTaskbar = $false
    $form.Opacity = 0

    $ctx.Overlay = $form
    $ctx.State = @{
        Sw           = [System.Diagnostics.Stopwatch]::StartNew()
        NextFront    = 0
        CursorHidden = $false
    }

    # 先藏光标再显示窗体：反过来的话，窗体出现时那一次 WM_SETCURSOR
    # 用的还是旧计数（光标可见），要等下一次刷新才消失，看着就是慢半拍。
    try { [System.Windows.Forms.Cursor]::Hide(); $ctx.State.CursorHidden = $true } catch { }
    $form.Show()
    Nudge-Cursor

    # 淡入。不要每帧 BringToFront：那是 SetWindowPos，会让整块全屏窗口
    # 重新合成，20 帧等于 20 次全屏刷新，淡入会一顿一顿的。
    $form.BringToFront()
    $steps = [int]$cfg.fadeInSteps
    if ($steps -lt 1) { $steps = 1 }
    $delay = [int]$cfg.fadeInDelayMs
    for ($i = 0; $i -le $steps; $i++) {
        $form.Opacity = $i / $steps
        [System.Windows.Forms.Application]::DoEvents()
        Start-Sleep -Milliseconds $delay
    }
    $form.Opacity = 1
}

function Cover-Pump($ctx) {
    $form = $ctx.Overlay
    if ($null -ne $form -and $null -ne $ctx.State -and $null -ne $ctx.State.Sw) {
        $now = $ctx.State.Sw.ElapsedMilliseconds
        if ($now -ge [int]$ctx.State.NextFront) {
            $ctx.State.NextFront = $now + 400
            try {
                $form.BringToFront()
                if ($form.Opacity -ne 1) { $form.Opacity = 1 }
            } catch { }
        }
    }
    try { [System.Windows.Forms.Application]::DoEvents() } catch { }
}

function Cover-End($ctx) {
    $form = $ctx.Overlay
    $cfg = $ctx.Config

    if ($null -ne $form) {
        try {
            if ($form.Visible) {
                # 不再 Activate()：窗体本来就是 TopMost，Activate 只是又一次抢焦点，
                # 关了窗之后焦点更容易落回任务栏，开始按钮就会显示成"被选中"。
                try { $form.BringToFront() } catch { }

                $hold = 0
                $holdMs = [int]$cfg.holdMs
                while ($hold -lt $holdMs) {
                    [System.Windows.Forms.Application]::DoEvents()
                    Start-Sleep -Milliseconds 20
                    $hold += 20
                }

                $steps = [int]$cfg.fadeOutSteps
                if ($steps -lt 1) { $steps = 1 }
                $delay = [int]$cfg.fadeOutDelayMs
                for ($i = 1; $i -le $steps; $i++) {
                    $form.Opacity = 1 - ($i / $steps)
                    [System.Windows.Forms.Application]::DoEvents()
                    Start-Sleep -Milliseconds $delay
                }
            }
            $form.Close()
            $form.Dispose()
        } catch { }
        $ctx.Overlay = $null
    }

    # 谁藏的光标谁负责还回去
    if ($ctx.State -and $ctx.State.CursorHidden) {
        try { [System.Windows.Forms.Cursor]::Show(); Nudge-Cursor } catch { }
        $ctx.State.CursorHidden = $false
    }
}
