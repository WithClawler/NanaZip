# Installs an earlier build and then the new one over it the way a user does, on
# a PC without developer mode.
param([Parameter(Mandatory)][string]$EarlierRoot, [Parameter(Mandatory)][string]$SetupRoot)
$ErrorActionPreference = 'Stop'
$Unlock = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock'
New-Item -Force $Unlock | Out-Null
Set-ItemProperty $Unlock AllowDevelopmentWithoutDevLicense 0 -Type DWord
Add-Type -AssemblyName System.IO.Compression.FileSystem

function Get-PackageVersion([string]$File) {
  $Zip = [IO.Compression.ZipFile]::OpenRead($File)
  try {
    $Reader = New-Object IO.StreamReader $Zip.GetEntry('AppxManifest.xml').Open()
    ([xml]$Reader.ReadToEnd()).Package.Identity.Version
  } finally { $Zip.Dispose() }
}
function Get-Window {
  Get-Process NanaZip.Modern.FileManager -ErrorAction SilentlyContinue | Where-Object MainWindowHandle -ne 0 | Select-Object -First 1
}

$Moved = Join-Path $env:TEMP 'LalaZip setup'
foreach ($Root in $EarlierRoot, $SetupRoot) {
  $Expected = Get-PackageVersion "$Root\LalaZip.msix"
  Copy-Item $Root $Moved -Recurse
  $Before = Get-Window
  $Setup = Start-Process "$Moved\Install.cmd" -PassThru
  $null = $Setup.Handle
  if ($Before) {
    # The window of the earlier build is still open, so the setup has to wait.
    Start-Sleep 5
    if ($Setup.HasExited) { throw 'The setup did not wait for the open window' }
    [void]$Before.CloseMainWindow()
  }
  if (-not $Setup.WaitForExit(90000)) { throw "The setup of $Expected does not end" }
  if ($Setup.ExitCode) { throw "The setup of $Expected failed" }
  # The folder is not needed after installing.
  Remove-Item $Moved -Recurse

  $Installed = Get-AppxPackage LalaZip
  if ($Installed.Version -ne $Expected) { throw "$($Installed.Version) is installed instead of $Expected" }
  $Deadline = (Get-Date).AddSeconds(20)
  do { Start-Sleep -Milliseconds 300; $Window = Get-Window } until ($Window -or (Get-Date) -gt $Deadline)
  if (-not $Window) { throw "No window after installing $Expected" }
  if ($Window.Path -notlike "$($Installed.InstallLocation)\*") { throw "Another build has started: $($Window.Path)" }
  "$Expected is installed and has started: $($Window.MainWindowTitle)"
}
$Trusted = @(Get-ChildItem Cert:\LocalMachine\TrustedPeople | Where-Object Subject -eq $Installed.Publisher)
if ($Trusted.Count -ne 1) { throw "$($Trusted.Count) certificates are trusted" }
$Installed | Select-Object Name, Publisher, Version, SignatureKind, InstallLocation | Format-List
