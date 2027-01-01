# Takes screenshots of the main windows for a visual review.
param(
  [Parameter(Mandatory)][string]$PackageRoot,
  [ValidateSet('light', 'dark')][string]$Theme = 'light',
  [string]$Language = 'en-US',
  [int]$Scale = 100
)
$ErrorActionPreference = 'Stop'
$Out = Join-Path (Get-Location) "look-$Theme-$Language-$Scale"
New-Item -ItemType Directory -Force $Out | Out-Null
$Alias = "$env:LOCALAPPDATA\Microsoft\WindowsApps\LalaZip.exe"

Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes, System.Drawing, System.Windows.Forms
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Text;
public static class Win {
  public struct Rect { public int Left, Top, Right, Bottom; }
  public delegate bool EnumProc(IntPtr window, IntPtr parameter);
  [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr value);
  [DllImport("user32.dll")] public static extern uint GetDpiForWindow(IntPtr window);
  [DllImport("user32.dll")] public static extern bool MoveWindow(IntPtr window, int x, int y, int w, int h, bool repaint);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr window);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr window, uint message, IntPtr w, IntPtr l);
  [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr window, uint message, IntPtr w, IntPtr l);
  [DllImport("user32.dll")] public static extern bool EnumChildWindows(IntPtr window, EnumProc callback, IntPtr parameter);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetClassName(IntPtr window, StringBuilder name, int count);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowText(IntPtr window, StringBuilder text, int count);
  [DllImport("dwmapi.dll")] public static extern int DwmGetWindowAttribute(IntPtr window, int attribute, out Rect value, int size);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern bool SystemParametersInfo(uint action, uint value, int pointer, uint flags);
  public static IntPtr Child(IntPtr parent, string name) {
    IntPtr found = IntPtr.Zero;
    EnumChildWindows(parent, (window, p) => {
      var text = new StringBuilder(256); GetClassName(window, text, 256);
      if (text.ToString() == name) { found = window; return false; }
      return true;
    }, IntPtr.Zero);
    return found;
  }
  public static string Text(IntPtr window) { var text = new StringBuilder(512); GetWindowText(window, text, 512); return text.ToString(); }
}
'@
[void][Win]::SetProcessDpiAwarenessContext([IntPtr](-4))

function Wait-Until([scriptblock]$Test, [double]$Seconds) {
  $Deadline = (Get-Date).AddSeconds($Seconds)
  do { $Value = & $Test; if ($Value) { return $Value }; Start-Sleep -Milliseconds 100 } while ((Get-Date) -lt $Deadline)
  return $null
}
function Save-Area([string]$Name, [int]$X, [int]$Y, [int]$Width, [int]$Height) {
  $Bitmap = New-Object System.Drawing.Bitmap $Width, $Height
  [System.Drawing.Graphics]::FromImage($Bitmap).CopyFromScreen($X, $Y, 0, 0, $Bitmap.Size)
  $Bitmap.Save((Join-Path $Out "$Name.png"))
}
function Save-Window([string]$Name, [IntPtr]$Window) {
  $Rect = New-Object Win+Rect
  [void][Win]::DwmGetWindowAttribute($Window, 9, [ref]$Rect, 16)
  Save-Area $Name $Rect.Left $Rect.Top ($Rect.Right - $Rect.Left) ($Rect.Bottom - $Rect.Top)
}
function Save-Screen([string]$Name) {
  $Bounds = [System.Windows.Forms.SystemInformation]::VirtualScreen
  Save-Area $Name $Bounds.X $Bounds.Y $Bounds.Width $Bounds.Height
}
function Find-Element([IntPtr]$Window, [string]$Id) {
  $Root = [System.Windows.Automation.AutomationElement]::FromHandle($Window)
  $Root.FindFirst('Descendants', (New-Object System.Windows.Automation.PropertyCondition ([System.Windows.Automation.AutomationElement]::AutomationIdProperty), $Id))
}
function Press([IntPtr]$Window, [string]$Id) {
  $Element = Wait-Until { Find-Element $Window $Id } 10
  if (-not $Element) { throw "No $Id" }
  $Element.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
}
function Open-Window([string]$Arguments) {
  Get-Process NanaZip.* -ErrorAction SilentlyContinue | Stop-Process -Force
  Start-Process $Alias -ArgumentList $Arguments
  $script:Process = Wait-Until { Get-Process NanaZip.Modern.FileManager -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1 } 20
  if (-not $script:Process) { Save-Screen 'no-window'; throw 'No window' }
  Start-Sleep 2
  $script:Main = $script:Process.MainWindowHandle
  [void][Win]::SetForegroundWindow($script:Main)
  Start-Sleep -Milliseconds 500
}

reg add HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock /t REG_DWORD /f /v AllowDevelopmentWithoutDevLicense /d 1 | Out-Null
$Personalize = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
$Light = [int]($Theme -eq 'light')
New-Item -Force $Personalize | Out-Null
Set-ItemProperty $Personalize AppsUseLightTheme $Light -Type DWord
Set-ItemProperty $Personalize SystemUsesLightTheme $Light -Type DWord
Set-ItemProperty $Personalize EnableTransparency 1 -Type DWord
Set-WinUserLanguageList -LanguageList $Language -Force -WarningAction SilentlyContinue
if ($Scale -ne 100) {
  # The small default screen does not allow the higher scales.
  Set-DisplayResolution -Width 1920 -Height 1080 -Force
  Start-Sleep 2
  # Steps of the display scale relative to the recommended one.
  $Step = @{ 125 = 1; 150 = 2; 200 = 4 }[$Scale]
  [void][Win]::SystemParametersInfo(0x9F, $Step, 0, 1)
  Start-Sleep 3
}
Add-AppxPackage -Register (Join-Path $PackageRoot 'AppxManifest.xml')
Get-StartApps | Where-Object { $_.AppID -like '*LalaZip*' } | Out-String | Write-Host

$Source = 'C:\look\source'; $Folder = 'C:\look\archive'
New-Item -ItemType Directory -Force "$Source\Photos", "$Source\Documents", $Folder | Out-Null
$Random = New-Object Random 7
$Files = @{ 'Photos\beach.jpg' = 2400000; 'Photos\cafe.jpg' = 1800000; 'Documents\contract.docx' = 48000; 'Documents\plan.xlsx' = 36000
  'installer.exe' = 5200000; 'music.mp3' = 3900000; 'notes.txt' = 1200; 'report.pdf' = 820000; 'slides.pptx' = 1500000; 'video.mp4' = 9800000 }
$Files["$([char]0xD734)$([char]0xAC00) $([char]0xACC4)$([char]0xD68D).txt"] = 900
foreach ($Name in $Files.Keys) { $Bytes = New-Object byte[] $Files[$Name]; $Random.NextBytes($Bytes); [IO.File]::WriteAllBytes("$Source\$Name", $Bytes) }
Add-Type -AssemblyName System.IO.Compression.FileSystem
if (-not (Test-Path "$Folder\sample.zip")) { [IO.Compression.ZipFile]::CreateFromDirectory($Source, "$Folder\sample.zip", 'Fastest', $false, [Text.Encoding]::UTF8) }

Open-Window "`"$Folder\sample.zip`" -open"
Save-Window '1-archive' $script:Main
$List = [Win]::Child($script:Main, 'SysListView32')
foreach ($Key in 0x24, 0x28, 0x28, 0x28) { [void][Win]::PostMessage($List, 0x100, [IntPtr]$Key, [IntPtr]::Zero); Start-Sleep -Milliseconds 150 }
Start-Sleep -Milliseconds 600
Save-Window '2-selected' $script:Main
Write-Host "Status bar: $([Win]::Text([Win]::Child($script:Main, 'LalaZip::StatusBar')))"
Write-Host "Row height: $((([int64][Win]::SendMessage($List, 0x1040, [IntPtr]100, [IntPtr]::Zero)) -shr 16) - (([int64][Win]::SendMessage($List, 0x1040, [IntPtr]::Zero, [IntPtr]::Zero)) -shr 16)) / 100"

# The menu blocks the invocation until it is closed, so the press is done elsewhere.
$More = Find-Element $script:Main 'MoreButton'
$Box = $More.Current.BoundingRectangle
[System.Windows.Forms.Cursor]::Position = New-Object System.Drawing.Point ([int]($Box.X + $Box.Width / 2)), ([int]($Box.Y + $Box.Height / 2))
Add-Type -Name Mouse -Namespace Look -MemberDefinition '[DllImport("user32.dll")] public static extern void mouse_event(uint flags, int x, int y, uint data, IntPtr extra);'
Start-Sleep -Milliseconds 300
Save-Window '3-hover' $script:Main
[Look.Mouse]::mouse_event(2, 0, 0, 0, [IntPtr]::Zero); [Look.Mouse]::mouse_event(4, 0, 0, 0, [IntPtr]::Zero)
Start-Sleep 1
Save-Screen '4-more'
[System.Windows.Forms.SendKeys]::SendWait('{ESC}{ESC}')
Start-Sleep -Milliseconds 500

$Dpi = [Win]::GetDpiForWindow($script:Main)
foreach ($Width in 560, 380) {
  [void][Win]::MoveWindow($script:Main, 60, 60, [int]($Width * $Dpi / 96), [int](420 * $Dpi / 96), $true)
  Start-Sleep 1
  Save-Window "5-width-$Width" $script:Main
}

Open-Window "`"$Folder\sample.zip`" -open"
Press $script:Main 'ExtractButton'
$Dialog = Wait-Until { Get-Process NanaZip.Universal.Windows -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1 } 15
Start-Sleep 1
if ($Dialog) { Save-Window '6-extract' $Dialog.MainWindowHandle }

Open-Window $Folder
Save-Window '7-folder' $script:Main
[void][Win]::PostMessage([Win]::Child($script:Main, 'SysListView32'), 0x100, [IntPtr]0x24, [IntPtr]::Zero)
Start-Sleep -Milliseconds 300
Press $script:Main 'AddButton'
$Dialog = Wait-Until { Get-Process NanaZip.Universal.Windows -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1 } 15
Start-Sleep 1
if ($Dialog) { Save-Window '8-compress' $Dialog.MainWindowHandle }

# The other views use the images of the system, the details have their own ones.
Open-Window "`"$Folder\sample.zip`" -open"
foreach ($View in @(700, 'large-icons'), @(702, 'list'), @(703, 'details')) {
  [void][Win]::PostMessage($script:Main, 0x111, [IntPtr]$View[0], [IntPtr]::Zero)
  Start-Sleep 1
  Save-Window "view-$($View[1])" $script:Main
}

Open-Window $Folder
[void][Win]::PostMessage($script:Main, 0x111, [IntPtr]961, [IntPtr]::Zero)
Start-Sleep 2
Save-Screen '9-about'
Get-Process NanaZip.* -ErrorAction SilentlyContinue | Stop-Process -Force
Get-ChildItem $Out | Select-Object Name, Length | Out-String | Write-Host
