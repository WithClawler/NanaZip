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
# The Store refuses apps hidden from the start menu without a waiver. These only
# give the command line names, and Windows allows them for one executable per app.
foreach ($App in @($Manifest.Package.Applications.Application)) {
  if ($App.VisualElements.AppListEntry -eq 'none') { [void]$App.ParentNode.RemoveChild($App) }
}
$Manifest.Save($Path)
