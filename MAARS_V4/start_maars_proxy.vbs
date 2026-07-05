' MAARS AI Council proxy - hidden auto-start launcher.
' Put this file in the Windows Startup folder if you want the proxy to
' start automatically (with no visible window) every time you log in.
' Logs go to MAARS_Logs\maars_proxy.log next to the script.
Dim sh, fso, base
Set sh = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")
base = fso.GetParentFolderName(WScript.ScriptFullName)
sh.CurrentDirectory = base
sh.Run """C:\Users\Yaleena Yara\AppData\Local\Programs\Python\Python311\python.exe"" """ & base & "\maars_ai_proxy.py"" --headless", 0, False
