' Device Manager launcher (ASCII only: wscript reads .vbs as ANSI without BOM)
' Desktop always opens plain HTTP on the loopback port; LAN/phone uses HTTPS.
Set WshShell = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")
scriptDir = fso.GetParentFolderName(WScript.ScriptFullName)

port = WshShell.ExpandEnvironmentStrings("%DM_PORT%")
If port = "%DM_PORT%" Then port = "8000"

WshShell.CurrentDirectory = scriptDir
url = "http://127.0.0.1:" & port & "/"
flagPath = fso.BuildPath(scriptDir, "upgrade_applying.flag")

Function IsReady()
    On Error Resume Next
    IsReady = False
    Set http = CreateObject("WinHttp.WinHttpRequest.5.1")
    http.SetProxy 1
    http.SetTimeouts 500, 500, 500, 800
    http.Open "GET", url, False
    http.Send
    If Err.Number = 0 Then IsReady = (http.Status = 200)
    On Error GoTo 0
End Function

If Not IsReady() Then
    updating = False
    If fso.FileExists(flagPath) Then
        On Error Resume Next
        updating = DateDiff("s", fso.GetFile(flagPath).DateLastModified, Now) < 600
        On Error GoTo 0
    End If
    If Not updating Then WshShell.Run """" & scriptDir & "\DeviceManager.exe""", 0, False
    For attempt = 1 To 45
        WScript.Sleep 500
        If IsReady() Then Exit For
    Next
End If
WshShell.Run url
