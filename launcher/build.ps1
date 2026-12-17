$ErrorActionPreference='Stop'
Set-Location $PSScriptRoot
& "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /target:winexe /optimize+ /win32icon:icon.ico /out:../ForkVega8.exe /r:System.Windows.Forms.dll Launcher.cs
if($LASTEXITCODE){throw 'Launcher build failed'}
