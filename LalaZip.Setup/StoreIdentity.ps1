# Gives the package the identity which the Microsoft Store has assigned to
# LalaZip. The installer of LalaZip.yml keeps its own one, because Windows would
# take both for the same app but refuse to update one with the other.
$ErrorActionPreference = 'Stop'
$Path = (Resolve-Path "$PSScriptRoot\..\NanaZipPackage\Package.appxmanifest").ProviderPath
$Manifest = New-Object Xml.XmlDocument
$Manifest.PreserveWhitespace = $true
$Manifest.Load($Path)
$Manifest.Package.Identity.Name = '60846LegensirGames.LalaZip'
$Manifest.Package.Identity.Publisher = 'CN=482D5F95-F705-49B8-B1F4-87E750E313F8'
$Manifest.Package.Properties.PublisherDisplayName = 'mibstudio'
$Manifest.Save($Path)
