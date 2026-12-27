# Installs LalaZip for the current user. Only trusting the certificate of this
# build needs administrator rights, so that step runs on its own.
param([switch]$Trust)
$ErrorActionPreference = 'Stop'
$File = Join-Path $PSScriptRoot 'LalaZip.cer'
$Store = 'Cert:\LocalMachine\TrustedPeople'
$Certificate = New-Object Security.Cryptography.X509Certificates.X509Certificate2 $File

if ($Trust) {
  Get-ChildItem $Store | Where-Object { $_.Subject -eq $Certificate.Subject } | Remove-Item
  Import-Certificate $File -CertStoreLocation $Store | Out-Null
  exit
}

if (-not (Test-Path "$Store\$($Certificate.Thumbprint)")) {
  Start-Process powershell -Verb RunAs -Wait -WindowStyle Hidden -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -Trust"
}

# Windows does not update a program which is running. It is not closed from here,
# because it can be in the middle of writing an archive.
$Installed = Get-AppxPackage LalaZip
$Running = { Get-Process NanaZip.* -ErrorAction SilentlyContinue | Where-Object { $_.Path -like "$($Installed.InstallLocation)\*" } }
if ($Installed -and (& $Running)) {
  if ((Get-UICulture).Name -like 'ko*') { '라라집 창을 모두 닫으면 설치를 계속합니다.' } else { 'The installation continues when all windows of LalaZip are closed.' }
  while (& $Running) { Start-Sleep -Milliseconds 500 }
}

Add-AppxPackage (Join-Path $PSScriptRoot 'LalaZip.msix') -ForceApplicationShutdown
Start-Process "$env:LOCALAPPDATA\Microsoft\WindowsApps\LalaZip.exe"
