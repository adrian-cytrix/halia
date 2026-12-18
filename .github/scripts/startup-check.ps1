# Starts the built Windows app and fails if it exits within 20 seconds.
# A crash while plugins register (as in 2.5.0 to 2.6.1) ends the process
# before its window opens, with no message.
param([string]$Exe = "build/windows/x64/runner/Release/halia.exe")
$p = Start-Process -FilePath $Exe -PassThru
Start-Sleep -Seconds 20
if ($p.HasExited) {
  Write-Error ("halia.exe exited on start-up with code 0x{0:X8}" -f $p.ExitCode)
  exit 1
}
Write-Host "halia.exe is still running after 20 s"
Stop-Process -Id $p.Id -Force
