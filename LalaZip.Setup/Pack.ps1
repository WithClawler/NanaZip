# Makes the signed package and its installer from an unpacked package. The key
# exists only while this script runs, so there is no key which has to be kept.
param([Parameter(Mandatory)][string]$PackageRoot, [Parameter(Mandatory)][string]$OutputRoot, [int]$Revision)
$ErrorActionPreference = 'Stop'
$Kit = (Get-ChildItem 'C:\Program Files (x86)\Windows Kits\10\bin\10.*\x64\signtool.exe' | Sort-Object { [version]$_.Directory.Parent.Name } | Select-Object -Last 1).DirectoryName
# The version of a build is its date, and Windows refuses another package which
# has the same version, so builds of one day are told apart by the revision.
$ManifestPath = (Resolve-Path -LiteralPath "$PackageRoot\AppxManifest.xml").ProviderPath
$Manifest = New-Object Xml.XmlDocument
$Manifest.PreserveWhitespace = $true
$Manifest.Load($ManifestPath)
$Identity = $Manifest.Package.Identity
$Identity.Version = $Identity.Version -replace '\d+$', $Revision
$Manifest.Save($ManifestPath)
$Publisher = $Identity.Publisher
New-Item -ItemType Directory -Force $OutputRoot | Out-Null
$Package = Join-Path $OutputRoot 'LalaZip.msix'

& "$Kit\makeappx.exe" pack /o /d $PackageRoot /p $Package | Select-Object -Last 1
if ($LASTEXITCODE) { throw 'makeappx failed' }
$Certificate = New-SelfSignedCertificate -Type Custom -Subject $Publisher -KeyUsage DigitalSignature -KeyExportPolicy NonExportable -CertStoreLocation Cert:\CurrentUser\My -NotAfter (Get-Date).AddYears(10) -TextExtension @('2.5.29.37={text}1.3.6.1.5.5.7.3.3', '2.5.29.19={text}')
try {
  & "$Kit\signtool.exe" sign /fd SHA256 /sha1 $Certificate.Thumbprint $Package
  if ($LASTEXITCODE) { throw 'signtool failed' }
  Export-Certificate -Cert $Certificate -FilePath (Join-Path $OutputRoot 'LalaZip.cer') | Out-Null
} finally {
  Remove-Item "Cert:\CurrentUser\My\$($Certificate.Thumbprint)" -DeleteKey
}
Copy-Item "$PSScriptRoot\Install.cmd", "$PSScriptRoot\Install.ps1" $OutputRoot
"LalaZip $($Identity.Version)"
Get-ChildItem $OutputRoot | Select-Object Length, Name
