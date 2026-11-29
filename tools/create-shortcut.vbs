' Rebuild the desktop shortcut (TaskbarMode.lnk) for THIS copy of the project.
' Run it after moving the folder somewhere else, or if the shortcut was deleted.
On Error Resume Next

Set sh  = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")

' this script lives in <root>\tools, so the project root is one level up
rootDir = fso.GetParentFolderName(fso.GetParentFolderName(WScript.ScriptFullName))

If Not fso.FileExists(rootDir & "\toggle-mode.vbs") Then
    MsgBox "toggle-mode.vbs was not found in:" & vbCrLf & rootDir & vbCrLf & vbCrLf & _
           "Keep create-shortcut.vbs inside the tools folder of the project.", _
           vbCritical, "Error"
    WScript.Quit 1
End If

lnkPath = sh.SpecialFolders("Desktop") & "\TaskbarMode.lnk"

Set oShellLink = sh.CreateShortcut(lnkPath)
oShellLink.TargetPath = sh.ExpandEnvironmentStrings("%SystemRoot%") & "\System32\wscript.exe"
oShellLink.Arguments = """" & rootDir & "\toggle-mode.vbs"""
oShellLink.WorkingDirectory = rootDir
oShellLink.Description = "Switch taskbar mode"
oShellLink.IconLocation = rootDir & "\logo.ico, 0"
oShellLink.Hotkey = "CTRL+ALT+M"
oShellLink.Save

If Err.Number <> 0 Then
    MsgBox "Failed: " & Err.Description, vbCritical, "Error"
Else
    MsgBox "Desktop shortcut created." & vbCrLf & vbCrLf & _
           "Hotkey: Ctrl + Alt + M" & vbCrLf & _
           "If the hotkey does not respond, sign out and back in once." & vbCrLf & _
           "Double-clicking the shortcut always works.", vbInformation, "Done"
End If
