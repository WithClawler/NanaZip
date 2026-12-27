# Installs an earlier build and then the new one over it the way a user does, on
# a PC without developer mode.
param([Parameter(Mandatory)][string]$EarlierRoot, [Parameter(Mandatory)][string]$SetupRoot)
$ErrorActionPreference = 'Stop'
$Unlock = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock'
New-Item -Force $Unlock | Out-Null
Set-ItemProperty $Unlock AllowDevelopmentWithoutDevLicense 0 -Type DWord

$Moved = Join-Path $env:TEMP 'LalaZip setup'
foreach ($Root in $EarlierRoot, $SetupRoot) {
  $Round = Split-Path $Root -Leaf
  Copy-Item $Root $Moved -Recurse
  & "$Moved\Install.cmd"
  if ($LASTEXITCODE) { throw "Installing failed ($Round)" }
  # The folder is not needed after installing.
  Remove-Item $Moved -Recurse
  $Deadline = (Get-Date).AddSeconds(20)
  do {
    Start-Sleep -Milliseconds 300
    $Window = Get-Process NanaZip.Modern.FileManager -ErrorAction SilentlyContinue | Where-Object MainWindowHandle -ne 0
  } until ($Window -or (Get-Date) -gt $Deadline)
  if (-not $Window) { throw "No window after installing ($Round)" }
  "$Round`: $($Window.MainWindowTitle), $($Window.Path)"
}
$Trusted = @(Get-ChildItem Cert:\LocalMachine\TrustedPeople | Where-Object Subject -eq (Get-AppxPackage LalaZip).Publisher)
if ($Trusted.Count -ne 1) { throw "$($Trusted.Count) certificates are trusted" }
Get-AppxPackage LalaZip | Select-Object Name, Publisher, Version, SignatureKind, InstallLocation | Format-List
