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
Add-AppxPackage (Join-Path $PSScriptRoot 'LalaZip.msix') -ForceApplicationShutdown
Start-Process "$env:LOCALAPPDATA\Microsoft\WindowsApps\LalaZip.exe"
