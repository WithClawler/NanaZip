# Installs the bundle for the Store on a PC without developer mode and uses it.
# The Store signs the real one, so a copy gets a certificate for this check.
param([Parameter(Mandatory)][string]$Bundle, [switch]$Certify)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem

$Zip = [IO.Compression.ZipFile]::OpenRead($Bundle)
try {
  $Reader = New-Object IO.StreamReader $Zip.GetEntry('AppxMetadata/AppxBundleManifest.xml').Open()
  $Content = ([xml]$Reader.ReadToEnd()).Bundle
} finally { $Zip.Dispose() }
$Architectures = @($Content.Packages.Package | Where-Object Type -eq 'application' | ForEach-Object Architecture | Sort-Object)
"$($Content.Identity.Name) $($Content.Identity.Version): $Architectures"
if ("$Architectures" -ne 'arm64 x64') { throw 'The bundle needs both architectures' }

$Signed = Join-Path $env:TEMP 'LalaZip.msixbundle'
Copy-Item $Bundle $Signed -Force
$SignTool = Get-ChildItem 'C:\Program Files (x86)\Windows Kits\10\bin\10.*\x64\signtool.exe' | Sort-Object { [version]$_.Directory.Parent.Name } | Select-Object -Last 1
$Certificate = New-SelfSignedCertificate -Type Custom -Subject $Content.Identity.Publisher -KeyUsage DigitalSignature -CertStoreLocation Cert:\CurrentUser\My -TextExtension @('2.5.29.37={text}1.3.6.1.5.5.7.3.3', '2.5.29.19={text}')
& $SignTool.FullName sign /fd SHA256 /sha1 $Certificate.Thumbprint $Signed
if ($LASTEXITCODE) { throw 'signtool failed' }
Export-Certificate -Cert $Certificate -FilePath "$env:TEMP\LalaZip.cer" | Out-Null
foreach ($Store in 'TrustedPeople', 'Root') { Import-Certificate "$env:TEMP\LalaZip.cer" -CertStoreLocation "Cert:\LocalMachine\$Store" | Out-Null }

if ($Certify) {
  $Kit = 'C:\Program Files (x86)\Windows Kits\10\App Certification Kit\appcert.exe'
  $Report = Join-Path (Get-Location) 'certification.xml'
  & $Kit reset
  & $Kit test -appxpackagepath $Signed -reportoutputpath $Report
  $Result = ([xml](Get-Content $Report)).REPORT
  $Tests = @($Result.REQUIREMENTS.REQUIREMENT.TEST) + @($Result.OPTIONAL_REQUIREMENTS.REQUIREMENT.TEST) | Where-Object { $_ }
  foreach ($Test in $Tests) {
    $Outcome = "$($Test.RESULT.InnerText)".Trim()
    "{0,-8} {1}" -f $Outcome, $Test.NAME
    if ($Outcome -ne 'PASS') { $Test.MESSAGES.MESSAGE.TEXT | Select-Object -First 8 | ForEach-Object { "           $_" } }
  }
  "Overall: $($Result.OVERALL_RESULT)"
  if ($Result.OVERALL_RESULT -eq 'FAIL') { exit 1 }
  return
}

$Unlock = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock'
New-Item -Force $Unlock | Out-Null
Set-ItemProperty $Unlock AllowDevelopmentWithoutDevLicense 0 -Type DWord
Add-AppxPackage $Signed
$Installed = Get-AppxPackage $Content.Identity.Name
$System = [Runtime.InteropServices.RuntimeInformation]::OSArchitecture
"$((Get-CimInstance Win32_OperatingSystem).Caption) ($System): $($Installed.PackageFullName)"
if ("$($Installed.Architecture)" -ne "$System") { throw 'This is not the package for the PC' }

Start-Process "shell:AppsFolder\$($Installed.PackageFamilyName)!NanaZip.Modern"
$Deadline = (Get-Date).AddSeconds(30)
do {
  Start-Sleep -Milliseconds 300
  $Window = Get-Process NanaZip.Modern.FileManager -ErrorAction SilentlyContinue | Where-Object MainWindowHandle -ne 0 | Select-Object -First 1
} until ($Window -or (Get-Date) -gt $Deadline)
if (-not $Window) { throw 'No window after installing' }
if ($Window.Path -notlike "$($Installed.InstallLocation)\*") { throw "Another build has started: $($Window.Path)" }
"It has started: $($Window.MainWindowTitle)"
$Window | Stop-Process

$Folder = Join-Path $env:TEMP 'LalaZip check'
New-Item -ItemType Directory -Force "$Folder\in" | Out-Null
Set-Location $Folder
$Bytes = New-Object byte[] 3000000
(New-Object Random 7).NextBytes($Bytes)
[IO.File]::WriteAllBytes("$Folder\in\data.bin", $Bytes)
Set-Content "$Folder\in\text.txt" ('LalaZip ' * 20000)
$Tool = "$env:LOCALAPPDATA\Microsoft\WindowsApps\LalaZipC.exe"
foreach ($Type in '7z', 'zip', 'tar') {
  & $Tool a "-t$Type" "test.$Type" '.\in\*' | Out-Null
  if ($LASTEXITCODE) { throw "Compressing $Type failed" }
  & $Tool x "test.$Type" "-o$Folder\out-$Type" -y | Out-Null
  if ($LASTEXITCODE) { throw "Extracting $Type failed" }
  foreach ($Name in 'data.bin', 'text.txt') {
    if ((Get-FileHash "in\$Name").Hash -ne (Get-FileHash "out-$Type\$Name").Hash) { throw "$Name differs after $Type" }
  }
  "$Type is the same after compressing and extracting"
}
Remove-AppxPackage $Installed.PackageFullName
if (Get-AppxPackage $Content.Identity.Name) { throw 'The package is still installed' }
'It is removed'
