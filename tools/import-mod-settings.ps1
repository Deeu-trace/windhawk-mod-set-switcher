# 导入预置的 mod 设置（也就是作者那套外观）
#
# 为什么需要这一步：仓库里的"默认组合"不只是"装哪几个 mod"，还包括这些 mod
# 的**具体设置**。直接装完 mod 是默认外观，和作者的成品不一样。
#
# 由 tools\import-mod-settings.vbs 提权后调用。需要管理员权限。
#
# 注意：这里用 .NET 的 Registry API 而不是 Set-ItemProperty，因为 mod 的设置名里
# 有 controlStyles[0].target 这种带方括号的名字，PowerShell 会把它当通配符。
$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
if ([string]::IsNullOrEmpty($root)) { $root = (Get-Location).Path }
$preset = Join-Path $root 'presets\mod-settings.json'
$report = Join-Path $root 'import-report.txt'

$out = New-Object System.Collections.ArrayList
function Line([string]$s) { [void]$out.Add($s) }

Line 'Mod 设置导入'
Line ('=' * 52)
Line ('时间: ' + (Get-Date).ToString('yyyy-MM-dd HH:mm:ss'))
Line ''

if (-not (Test-Path $preset)) {
    Line ('找不到设置文件: ' + $preset)
    Line '仓库可能不完整，请重新下载。'
} else {
    $cfgData = $null
    try {
        $cfgData = Get-Content $preset -Raw -Encoding UTF8 | ConvertFrom-Json
        Line ('[OK] 读取 ' + $preset)
    } catch {
        Line ('[X] 设置文件解析失败: ' + $_.Exception.Message)
    }

    if ($null -ne $cfgData) {
        $applied = 0
        $failed  = 0
        $skipped = 0
        Line ''

        foreach ($mod in $cfgData.mods.PSObject.Properties) {
            $id  = $mod.Name
            $sub = "SOFTWARE\Windhawk\Engine\Mods\$id\Settings"

            # 先只读打开确认存在，再要写权限——否则没提权时会被误报成"没装"
            $exists = $false
            try {
                $probe = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($sub, $false)
                if ($null -ne $probe) { $exists = $true; $probe.Close() }
            } catch { }

            if (-not $exists) {
                Line ("  [skip] {0} —— 这个 mod 还没装，先跳过" -f $id)
                $skipped++
                continue
            }

            $key = $null
            try {
                $key = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($sub, $true)
            } catch { }
            if ($null -eq $key) {
                Line ("  [X] {0} —— 打不开设置键，多半是没以管理员身份运行" -f $id)
                $failed++
                continue
            }

            $modOk   = 0
            $modFail = 0
            foreach ($v in @($mod.Value)) {
                try {
                    $val = $v.value
                    switch ([string]$v.kind) {
                        'DWord'        { $val = [int]$val }
                        'QWord'        { $val = [long]$val }
                        'Binary'       { $val = [byte[]][Convert]::FromBase64String([string]$val) }
                        'MultiString'  { $val = [string[]]$val }
                    }
                    $kindObj = switch ([string]$v.kind) {
                        'ExpandString' { [Microsoft.Win32.RegistryValueKind]::ExpandString }
                        'Binary'       { [Microsoft.Win32.RegistryValueKind]::Binary }
                        'DWord'        { [Microsoft.Win32.RegistryValueKind]::DWord }
                        'MultiString'  { [Microsoft.Win32.RegistryValueKind]::MultiString }
                        'QWord'        { [Microsoft.Win32.RegistryValueKind]::QWord }
                        default        { [Microsoft.Win32.RegistryValueKind]::String }
                    }
                    $key.SetValue([string]$v.name, $val, $kindObj)
                    $modOk++
                    $applied++
                } catch {
                    $modFail++
                    $failed++
                    Line ("  [X] {0}\{1}: {2}" -f $id, $v.name, $_.Exception.Message)
                }
            }
            try { $key.Close() } catch { }

            if ($modFail -eq 0) {
                Line ("  [OK] {0} —— 写入 {1} 项" -f $id, $modOk)
            } else {
                Line ("  [!] {0} —— 成功 {1} 项，失败 {2} 项" -f $id, $modOk, $modFail)
            }
        }

        Line ''
        Line ('=' * 52)
        Line ("写入成功 {0} 项，失败 {1} 项，跳过 {2} 个未安装的 mod。" -f $applied, $failed, $skipped)
        Line ''
        if ($failed -gt 0) {
            Line '有写入失败，通常是权限问题——确认这个脚本是以管理员身份运行的。'
        }
        Line '⚠ 这些设置要等 explorer 重启后才生效。'
        Line '   最省事的做法：直接切一次任务栏模式（双击桌面快捷方式），'
        Line '   它内部就会重启 explorer，顺便把外观也带上来。'
    }
}

try {
    ($out -join "`r`n") | Out-File -FilePath $report -Encoding utf8
    Start-Process -FilePath 'notepad.exe' -ArgumentList ('"' + $report + '"')
} catch {
    $out | ForEach-Object { Write-Output $_ }
    Start-Sleep -Seconds 3
}
