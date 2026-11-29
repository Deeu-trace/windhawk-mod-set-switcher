' Import the bundled Windhawk mod settings (the author's look).
' Needs administrator rights, so it elevates itself.
Option Explicit
Dim sh, sa, fso, dir, args
Set fso = CreateObject("Scripting.FileSystemObject")
Set sa = CreateObject("Shell.Application")
dir = fso.GetParentFolderName(WScript.ScriptFullName)
args = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & dir & "\import-mod-settings.ps1"""
sa.ShellExecute "powershell.exe", args, dir, "runas", 0
