' Switch taskbar mode between A and B, silently (no console window).
' Launched by the desktop shortcut / hotkey. It only decides the target mode
' and hands off to apply-mode.ps1 with administrator rights.
On Error Resume Next

Set fso = CreateObject("Scripting.FileSystemObject")
base = fso.GetParentFolderName(WScript.ScriptFullName)
stateFile = base & "\mode.state"

Set sh = CreateObject("WScript.Shell")

' --- Primary: read the real mod state (styler enabled = mode A) ---
isA = False
got = False
v = sh.RegRead("HKLM\SOFTWARE\Windhawk\Engine\Mods\windows-11-taskbar-styler\Disabled")
If Err.Number = 0 Then
    got = True
    If CStr(v) = "0" Then isA = True
End If
Err.Clear

' --- Fallback: state file (strip CR/LF properly, Trim alone does not) ---
If Not got Then
    cur = "B"
    If fso.FileExists(stateFile) Then
        Set f = fso.OpenTextFile(stateFile, 1, False)
        cur = f.ReadAll
        f.Close
        cur = Replace(Replace(cur, vbCr, ""), vbLf, "")
        cur = Trim(cur)
    End If
    If UCase(cur) = "A" Then isA = True
End If

If isA Then
    target = "B"
Else
    target = "A"
End If

Set sa = CreateObject("Shell.Application")
sa.ShellExecute "powershell.exe", _
    "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & base & "\apply-mode.ps1"" -Mode " & target, _
    base, "runas", 0
