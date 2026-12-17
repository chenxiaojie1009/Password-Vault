' 设备管理器 - 开机自启守护脚本
' 将此文件快捷方式放入 shell:startup 即可开机自动运行

Set WshShell = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")
scriptDir = fso.GetParentFolderName(WScript.ScriptFullName)

WshShell.CurrentDirectory = scriptDir
WshShell.Run """" & scriptDir & "\" & ChrW(&H542F) & ChrW(&H52A8) & ".vbs""", 0, True

' 持续守护：每 30 秒检测一次，挂了就重启
Do While True
    WScript.Sleep 30000
    Set wmi = GetObject("winmgmts:\\.\root\cimv2")
    Set procs = wmi.ExecQuery("SELECT Name FROM Win32_Process WHERE Name='DeviceManager.exe'")
    flagPath = fso.BuildPath(scriptDir, "upgrade_applying.flag")
    updating = False
    If fso.FileExists(flagPath) Then
        On Error Resume Next
        updating = DateDiff("s", fso.GetFile(flagPath).DateLastModified, Now) < 600
        On Error GoTo 0
    End If
    If procs.Count = 0 And Not updating Then
        WshShell.Run """" & scriptDir & "\DeviceManager.exe" & """", 0, False
    End If
Loop
