param(
  # Folder of the unpacked package. Without it the installed package is checked.
  [string]$PackageRoot,
  [Parameter(Mandatory)][string]$Variant,
  [Parameter(Mandatory)][ValidateSet('opened', 'none')][string]$ExpectWhenEnabled,
  [ValidateSet('menu', 'window', 'setting')][string]$Suite = 'menu'
)
$ErrorActionPreference = 'Stop'
$Out = Join-Path (Get-Location) "result-$Variant-$Suite"
New-Item -ItemType Directory -Force $Out | Out-Null

Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;

[ComImport, Guid("a08ce4d0-fa25-44ab-b57c-c7b1c323e0b9"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IExplorerCommand {
  [PreserveSig] int GetTitle(IntPtr items, out IntPtr name);
  [PreserveSig] int GetIcon(IntPtr items, out IntPtr icon);
  [PreserveSig] int GetToolTip(IntPtr items, out IntPtr tip);
  [PreserveSig] int GetCanonicalName(out Guid name);
  [PreserveSig] int GetState(IntPtr items, int okToBeSlow, out uint state);
  [PreserveSig] int Invoke(IntPtr items, IntPtr bindContext);
  [PreserveSig] int GetFlags(out uint flags);
  [PreserveSig] int EnumSubCommands(out IEnumExplorerCommand commands);
}

[ComImport, Guid("a88826f8-186f-4987-aade-ea0cef8fbfe8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IEnumExplorerCommand {
  [PreserveSig] int Next(uint count, out IExplorerCommand command, out uint fetched);
  [PreserveSig] int Skip(uint count);
  [PreserveSig] int Reset();
  [PreserveSig] int Clone(out IEnumExplorerCommand clone);
}

public static class Menu {
  [DllImport("ole32.dll")] static extern int CoCreateInstance(ref Guid clsid, IntPtr outer, uint context, ref Guid iid, [MarshalAs(UnmanagedType.Interface)] out IExplorerCommand command);
  [DllImport("user32.dll")] public static extern IntPtr GetDlgItem(IntPtr dialog, int id);
  [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr window, uint message, IntPtr wparam, IntPtr lparam);
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr window, uint message, IntPtr wparam, IntPtr lparam);

  static void Check(int result, string step) {
    if (result < 0) throw new COMException(step + " failed", result);
  }

  static string Take(IntPtr text) {
    string value = Marshal.PtrToStringUni(text);
    Marshal.FreeCoTaskMem(text);
    return value;
  }

  [DllImport("shell32.dll", CharSet = CharSet.Unicode)] static extern IntPtr ILCreateFromPathW(string path);
  [DllImport("shell32.dll")] static extern int SHCreateShellItemArrayFromIDLists(uint count, IntPtr[] lists, out IntPtr items);

  public static List<string> Run(string archive, string wanted) { return RunMany(new string[] { archive }, wanted); }

  public static List<string> RunMany(string[] archives, string wanted) {
    Guid clsid = new Guid("B8A7F3C2-51D4-4E8B-9C36-7A2F0E6D41B9");
    Guid command = typeof(IExplorerCommand).GUID;
    IExplorerCommand root;
    Check(CoCreateInstance(ref clsid, IntPtr.Zero, 4, ref command, out root), "CoCreateInstance");
    IntPtr items, title;
    IntPtr[] lists = Array.ConvertAll(archives, ILCreateFromPathW);
    Check(SHCreateShellItemArrayFromIDLists((uint)lists.Length, lists, out items), "items");
    Check(root.GetTitle(items, out title), "GetTitle");
    Take(title);
    IEnumExplorerCommand list;
    Check(root.EnumSubCommands(out list), "EnumSubCommands");
    List<string> titles = new List<string>();
    IExplorerCommand sub;
    uint fetched;
    while (list.Next(1, out sub, out fetched) == 0 && fetched == 1) {
      if (sub.GetTitle(items, out title) < 0 || title == IntPtr.Zero) continue;
      string text = Take(title);
      titles.Add(text);
      if (text == wanted) {
        Check(sub.Invoke(items, IntPtr.Zero), "Invoke " + text);
        return titles;
      }
    }
    throw new Exception("Menu item not found: " + wanted + " in [" + string.Join(" | ", titles) + "]");
  }
}

public static class PopupMenu {
  delegate bool EnumProc(IntPtr window, IntPtr parameter);
  [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc callback, IntPtr parameter);
  [DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr parent, EnumProc callback, IntPtr parameter);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassNameW(IntPtr window, StringBuilder name, int size);
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr window);
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr window, out uint process);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetMenuStringW(IntPtr menu, uint item, StringBuilder text, int size, uint flags);
  [DllImport("user32.dll")] static extern int GetMenuItemCount(IntPtr menu);
  [DllImport("user32.dll")] static extern uint GetMenuState(IntPtr menu, uint item, uint flags);
  [DllImport("user32.dll")] static extern IntPtr GetSubMenu(IntPtr menu, int position);

  static string ClassName(IntPtr window) {
    StringBuilder name = new StringBuilder(256);
    GetClassNameW(window, name, name.Capacity);
    return name.ToString();
  }

  [DllImport("user32.dll")] static extern int GetDlgCtrlID(IntPtr window);

  public static IntPtr FindControl(IntPtr parent, int id) {
    IntPtr found = IntPtr.Zero;
    EnumChildWindows(parent, delegate(IntPtr window, IntPtr parameter) {
      if (GetDlgCtrlID(window) == id) { found = window; return false; }
      return true;
    }, IntPtr.Zero);
    return found;
  }

  public static List<IntPtr> FindWindows(uint process) {
    List<IntPtr> found = new List<IntPtr>();
    EnumWindows(delegate(IntPtr window, IntPtr parameter) {
      uint owner;
      GetWindowThreadProcessId(window, out owner);
      if (owner == process && IsWindowVisible(window)) found.Add(window);
      return true;
    }, IntPtr.Zero);
    return found;
  }

  public static IntPtr FindDialog(uint process) {
    IntPtr found = IntPtr.Zero;
    EnumWindows(delegate(IntPtr window, IntPtr parameter) {
      uint owner;
      GetWindowThreadProcessId(window, out owner);
      if (owner == process && ClassName(window) == "#32770" && IsWindowVisible(window)) { found = window; return false; }
      return true;
    }, IntPtr.Zero);
    return found;
  }

  public static IntPtr FindList(IntPtr parent) {
    IntPtr found = IntPtr.Zero;
    EnumChildWindows(parent, delegate(IntPtr window, IntPtr parameter) {
      if (ClassName(window) == "SysListView32" && IsWindowVisible(window)) { found = window; return false; }
      return true;
    }, IntPtr.Zero);
    return found;
  }

  public static List<IntPtr> Find(uint process) {
    List<IntPtr> found = new List<IntPtr>();
    EnumWindows(delegate(IntPtr window, IntPtr parameter) {
      uint owner;
      GetWindowThreadProcessId(window, out owner);
      if (owner == process && ClassName(window) == "#32768" && IsWindowVisible(window)) found.Add(window);
      return true;
    }, IntPtr.Zero);
    return found;
  }

  public static List<string> Items(IntPtr menu) {
    List<string> items = new List<string>();
    int count = GetMenuItemCount(menu);
    for (int i = 0; i < count; i++) {
      if (GetSubMenu(menu, i) == IntPtr.Zero && (GetMenuState(menu, (uint)i, 0x400) & 0x800) != 0) continue;
      StringBuilder text = new StringBuilder(512);
      GetMenuStringW(menu, (uint)i, text, text.Capacity, 0x400);
      items.Add(text.ToString());
    }
    return items;
  }

  public static IntPtr SubMenu(IntPtr menu, string name) {
    int count = GetMenuItemCount(menu);
    for (int i = 0; i < count; i++) {
      StringBuilder text = new StringBuilder(512);
      GetMenuStringW(menu, (uint)i, text, text.Capacity, 0x400);
      if (text.ToString() == name) return GetSubMenu(menu, i);
    }
    return IntPtr.Zero;
  }

  public static void Press(IntPtr window, int key, int times) {
    for (int i = 0; i < times; i++) {
      Menu.PostMessage(window, 0x100, (IntPtr)key, IntPtr.Zero);
      System.Threading.Thread.Sleep(60);
    }
  }
}
'@

$Shell = New-Object -ComObject Shell.Application
function Get-Folders { @($Shell.Windows() | Where-Object { $_ -and $_.LocationURL -like 'file:*' }) }
function Get-FolderPaths { @(Get-Folders | ForEach-Object { ([Uri]$_.LocationURL).LocalPath.TrimEnd('\') }) }
function Close-Folders { Get-Folders | ForEach-Object { $_.Quit() }; Wait-Until { (Get-FolderPaths).Count -eq 0 } 10 | Out-Null }
function Wait-Until([scriptblock]$Condition, [int]$Seconds) {
  $Deadline = (Get-Date).AddSeconds($Seconds)
  while ((Get-Date) -lt $Deadline) { if (& $Condition) { return $true }; Start-Sleep -Milliseconds 200 }
  return $false
}
function Get-Extractor { @(Get-Process NanaZip.Universal.Windows -ErrorAction SilentlyContinue) }
function Save-Screen([string]$Name) {
  Add-Type -AssemblyName System.Windows.Forms, System.Drawing
  $Bounds = [System.Windows.Forms.SystemInformation]::VirtualScreen
  $Bitmap = New-Object System.Drawing.Bitmap $Bounds.Width, $Bounds.Height
  $Graphics = [System.Drawing.Graphics]::FromImage($Bitmap)
  $Graphics.CopyFromScreen($Bounds.Location, [System.Drawing.Point]::Empty, $Bounds.Size)
  $Bitmap.Save((Join-Path $Out "$Name.png"), [System.Drawing.Imaging.ImageFormat]::Png)
}
function New-Case([string]$Name, [bool]$Corrupt = $false) {
  $Folder = "C:\nzcheck\$Name"
  New-Item -ItemType Directory -Force "$Folder", "C:\nzsource\inner" | Out-Null
  Set-Content C:\nzsource\one.txt 'one'
  Set-Content C:\nzsource\inner\two.txt ('two' * 200)
  Compress-Archive -Path C:\nzsource\* -DestinationPath "$Folder\sample.zip" -Force
  if ($Corrupt) {
    $Bytes = [IO.File]::ReadAllBytes("$Folder\sample.zip")
    for ($i = 40; $i -lt 60; $i++) { $Bytes[$i] = $Bytes[$i] -bxor 0xFF }
    [IO.File]::WriteAllBytes("$Folder\sample.zip", $Bytes)
  }
  return $Folder
}

$Results = New-Object System.Collections.ArrayList
function Add-Result($Case, $Expected, $Actual, $Detail) {
  $Row = [pscustomobject]@{ Case = $Case; Expected = $Expected; Actual = $Actual; Pass = ($Expected -eq $Actual); Detail = $Detail }
  [void]$Results.Add($Row)
  Write-Host ("{0}  {1}: expected={2} actual={3}  {4}" -f $(if ($Row.Pass) { 'PASS' } else { 'FAIL' }), $Case, $Expected, $Actual, $Detail)
}

function Test-Quick([string]$Stage, [string]$Expected) {
  foreach ($Command in @(
      @{ Key = 'here'; Title = 'Extract Here'; Sub = '' },
      @{ Key = 'smart'; Title = 'Extract Here (Smart)'; Sub = '\sample' },
      @{ Key = 'to'; Title = 'Extract to "sample\"'; Sub = '\sample' })) {
    $Folder = New-Case "$Stage-$($Command.Key)"
    $Target = $Folder + $Command.Sub
    [void][Menu]::Run("$Folder\sample.zip", $Command.Title)
    $Extracted = Wait-Until { (Test-Path "$Target\one.txt") -and (Test-Path "$Target\inner\two.txt") -and (Get-Extractor).Count -eq 0 } 20
    $Seen = Wait-Until { (Get-FolderPaths) -contains $Target } $(if ($Expected -eq 'opened') { 15 } else { 4 })
    $Paths = (Get-FolderPaths) -join ';'
    if ($Expected -eq 'opened') { Start-Sleep -Milliseconds 800 }
    Save-Screen "$Stage-$($Command.Key)"
    $Actual = if (-not $Extracted) { 'not-extracted' } elseif ($Seen) { 'opened' } elseif ($Paths) { "other:$Paths" } else { 'none' }
    Add-Result "$Stage / $($Command.Title)" $Expected $Actual "windows=[$Paths]"
    Close-Folders
  }
}

function Set-OptionInDialog([string]$Name, [int]$Checked) {
  $Folder = New-Case $Name
  [void][Menu]::Run("$Folder\sample.zip", 'Extract files...')
  $Box = [IntPtr]::Zero
  $Ready = Wait-Until {
    foreach ($Process in Get-Extractor) {
      $Process.Refresh()
      $script:Dialog = $Process.MainWindowHandle
      if ($script:Dialog -ne [IntPtr]::Zero) { $script:Box = [Menu]::GetDlgItem($script:Dialog, 3433); if ($script:Box -ne [IntPtr]::Zero) { return $true } }
    }
    return $false
  } 20
  if (-not $Ready) { Save-Screen "$Name-missing"; throw 'Extract dialog did not appear' }
  if ([int][Menu]::SendMessage($script:Box, 0xF0, [IntPtr]::Zero, [IntPtr]::Zero) -ne $Checked) {
    [void][Menu]::SendMessage($script:Box, 0xF5, [IntPtr]::Zero, [IntPtr]::Zero)
  }
  Start-Sleep -Milliseconds 300
  Save-Screen "$Name-dialog"
  [void][Menu]::PostMessage($script:Dialog, 0x111, [IntPtr]1, [Menu]::GetDlgItem($script:Dialog, 1))
  $Target = "$Folder\sample"
  $Extracted = Wait-Until { (Test-Path "$Target\one.txt") -and (Get-Extractor).Count -eq 0 } 20
  $Expected = if ($Checked) { 'opened' } else { 'none' }
  $Seen = Wait-Until { (Get-FolderPaths) -contains $Target } $(if ($Checked) { 15 } else { 4 })
  Add-Result "$Name / Extract files... (dialog)" $Expected $(if (-not $Extracted) { 'not-extracted' } elseif ($Seen) { 'opened' } else { 'none' }) ''
  Close-Folders
}

function Test-Compress([string]$Type) {
  $Folder = "C:\nzcheck\compress-$Type"
  New-Item -ItemType Directory -Force "$Folder\data" | Out-Null
  $Bytes = New-Object byte[] 3000000
  (New-Object Random 7).NextBytes($Bytes)
  [IO.File]::WriteAllBytes("$Folder\data\random.bin", $Bytes)
  Set-Content "$Folder\data\text.txt" ('LalaZip ' * 20000)
  [void][Menu]::Run("$Folder\data", "Add to `"data.$Type`"")
  $Created = Wait-Until { (Test-Path "$Folder\data.$Type") -and (Get-Extractor).Count -eq 0 } 20
  Move-Item "$Folder\data" "$Folder\original"
  if ($Created) { [void][Menu]::Run("$Folder\data.$Type", 'Extract Here') }
  [void](Wait-Until { (Test-Path "$Folder\data\text.txt") -and (Get-Extractor).Count -eq 0 } 20)
  Save-Screen "compress-$Type"
  $Same = @('random.bin', 'text.txt' | Where-Object {
    (Test-Path "$Folder\data\$_") -and (Get-FileHash "$Folder\data\$_").Hash -eq (Get-FileHash "$Folder\original\$_").Hash
  }).Count -eq 2
  Add-Result "compress / $Type" 'same' $(if (-not $Created) { 'not-created' } elseif ($Same) { 'same' } else { 'different' }) ''
  Close-Folders
}

function Test-Several([string]$Stage, [string]$Expected) {
  $Folder = New-Case "$Stage-several"
  Copy-Item "$Folder\sample.zip" "$Folder\second.zip"
  [void][Menu]::RunMany(@("$Folder\sample.zip", "$Folder\second.zip"), 'Extract to "*\"')
  $Extracted = Wait-Until { (Test-Path "$Folder\sample\one.txt") -and (Test-Path "$Folder\second\one.txt") -and (Get-Extractor).Count -eq 0 } 20
  [void](Wait-Until { (Get-FolderPaths).Count -gt 0 } $(if ($Expected -eq 'none') { 4 } else { 15 }))
  Start-Sleep -Milliseconds 1500
  Save-Screen "$Stage-several"
  $Names = (Get-FolderPaths | ForEach-Object { Split-Path $_ -Leaf }) -join '+'
  Add-Result "$Stage / two archives, Extract to `"*\`"" $Expected $(if (-not $Extracted) { 'not-extracted' } elseif ($Names) { "opened $Names" } else { 'none' }) ''
  Close-Folders
}

function Test-FileManager([string]$Stage, [string]$Expected) {
  $Folder = New-Case "$Stage-fm"
  $Wanted = 'Extract to "sample\"'
  Start-Process "$env:LOCALAPPDATA\Microsoft\WindowsApps\LalaZip.exe" -ArgumentList $Folder
  $script:List = [IntPtr]::Zero
  $Ready = Wait-Until {
    $script:Manager = Get-Process NanaZip.Modern.FileManager -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne [IntPtr]::Zero } | Select-Object -First 1
    if ($script:Manager) { $script:List = [PopupMenu]::FindList($script:Manager.MainWindowHandle) }
    return $script:List -ne [IntPtr]::Zero
  } 20
  if (-not $Ready) { Save-Screen "$Stage-fm-missing"; Add-Result "$Stage / file manager menu" $Expected 'no-file-manager' ''; return }
  Start-Sleep 2
  [void][PopupMenu]::Press($script:List, 0x24, 1)
  Start-Sleep -Milliseconds 500
  [void][Menu]::PostMessage($script:List, 0x7B, $script:List, [IntPtr](-1))
  [void](Wait-Until { [PopupMenu]::Find([uint32]$script:Manager.Id).Count -gt 0 } 10)
  $Popup = [PopupMenu]::Find([uint32]$script:Manager.Id) | Select-Object -First 1
  if (-not $Popup) { Save-Screen "$Stage-fm-nomenu"; Add-Result "$Stage / file manager menu" $Expected 'no-menu' ''; $script:Manager | Stop-Process -Force; return }
  $Handle = [Menu]::SendMessage($Popup, 0x1E1, [IntPtr]::Zero, [IntPtr]::Zero)
  $Top = @([PopupMenu]::Items($Handle))
  $Sub = @([PopupMenu]::Items([PopupMenu]::SubMenu($Handle, 'LalaZip')))
  Write-Host "FM menu: $($Top -join ' | ')"
  Write-Host "FM submenu: $($Sub -join ' | ')"
  [PopupMenu]::Press($Popup, 0x28, [Array]::IndexOf($Top, 'LalaZip') + 1)
  [PopupMenu]::Press($Popup, 0x27, 1)
  Start-Sleep -Milliseconds 700
  [PopupMenu]::Press($Popup, 0x28, [Array]::IndexOf($Sub, $Wanted))
  Start-Sleep -Milliseconds 300
  Save-Screen "$Stage-fm-menu"
  [PopupMenu]::Press($Popup, 0x0D, 1)
  $Target = "$Folder\sample"
  $Extracted = Wait-Until { (Test-Path "$Target\one.txt") -and (Get-Extractor).Count -eq 0 } 20
  $Seen = Wait-Until { (Get-FolderPaths) -contains $Target } $(if ($Expected -eq 'opened') { 15 } else { 4 })
  Start-Sleep -Milliseconds 800
  Save-Screen "$Stage-fm"
  Add-Result "$Stage / file manager menu, $Wanted" $Expected $(if (-not $Extracted) { 'not-extracted' } elseif ($Seen) { 'opened' } else { 'none' }) ''
  $script:Manager | Stop-Process -Force
  Close-Folders
}

Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
$Zero = [IntPtr]::Zero

function New-ArchiveCase([string]$Name, [bool]$Damaged = $false) {
  $Folder = New-Case $Name
  $Bytes = New-Object byte[] 200000
  (New-Object Random 7).NextBytes($Bytes)
  New-Item -ItemType Directory -Force C:\nzbig | Out-Null
  [IO.File]::WriteAllBytes('C:\nzbig\big.bin', $Bytes)
  Copy-Item C:\nzsource\* C:\nzbig -Recurse -Force
  Compress-Archive -Path C:\nzbig\* -DestinationPath "$Folder\sample.zip" -Force
  if ($Damaged) {
    $Archive = [IO.File]::ReadAllBytes("$Folder\sample.zip")
    $Archive[100000] = $Archive[100000] -bxor 0xFF
    [IO.File]::WriteAllBytes("$Folder\sample.zip", $Archive)
  }
  return $Folder
}

function Open-Manager([string]$Arguments) {
  Start-Process "$env:LOCALAPPDATA\Microsoft\WindowsApps\LalaZip.exe" -ArgumentList $Arguments
  $script:Manager = $null
  $Ready = Wait-Until {
    $script:Manager = Get-Process NanaZip.Modern.FileManager -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne $Zero } | Select-Object -First 1
    if (-not $script:Manager) { return $false }
    [void]$script:Manager.Handle
    $script:Main = $script:Manager.MainWindowHandle
    $script:List = [PopupMenu]::FindList($script:Main)
    return $script:List -ne $Zero
  } 20
  if (-not $Ready) { Save-Screen 'no-manager'; throw 'File manager did not open' }
  Start-Sleep -Milliseconds 1500
}

function Find-Button($Process, [string]$Name) {
  $Automation = [System.Windows.Automation.AutomationElement]
  $Named = New-Object System.Windows.Automation.AndCondition(
    (New-Object System.Windows.Automation.PropertyCondition($Automation::ControlTypeProperty, [System.Windows.Automation.ControlType]::Button)),
    (New-Object System.Windows.Automation.PropertyCondition($Automation::NameProperty, $Name)))
  foreach ($Window in [PopupMenu]::FindWindows([uint32]$Process.Id)) {
    $Button = $Automation::FromHandle($Window).FindAll([System.Windows.Automation.TreeScope]::Descendants, $Named) |
      Where-Object { $_.Current.AutomationId -ne 'Close' } | Select-Object -First 1
    if ($Button) { return $Button }
  }
}

function Press-Button($Process, [string]$Name) {
  $script:Button = $null
  [void](Wait-Until { $script:Button = Find-Button $Process $Name; $script:Button } 10)
  if (-not $script:Button) { Save-Screen 'no-button'; throw "Button not found: $Name" }
  $script:Button.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
}

function Press-ExtractButton { $script:Extractor = $null; Press-Button $script:Manager 'Extract' }

function Wait-ExtractDialog([int]$Checked = 1) {
  $Ready = Wait-Until {
    foreach ($Process in Get-Extractor) {
      $Process.Refresh()
      if ($Process.MainWindowHandle -ne $Zero) {
        $script:Box = [Menu]::GetDlgItem($Process.MainWindowHandle, 3433)
        if ($script:Box -ne $Zero) { $script:Dialog = $Process.MainWindowHandle; $script:Extractor = $Process; [void]$Process.Handle; return $true }
      }
    }
    return $false
  } 20
  if (-not $Ready) { Save-Screen 'no-extract-dialog'; throw 'Extract dialog did not appear' }
  $script:BoxBefore = [int][Menu]::SendMessage($script:Box, 0xF0, $Zero, $Zero)
  if ($Checked -ge 0 -and $script:BoxBefore -ne $Checked) { [void][Menu]::SendMessage($script:Box, 0xF5, $Zero, $Zero) }
}

function Close-ExtractDialog([int]$Button) { [void][Menu]::PostMessage($script:Dialog, 0x111, [IntPtr]$Button, [Menu]::GetDlgItem($script:Dialog, $Button)) }

function Add-WindowResult([string]$Name, [string]$Case, [string]$Expected, [string]$Folder) {
  if ($Expected -like 'folder*') { [void](Wait-Until { (Get-FolderPaths) -contains "$Folder\sample" } 15) }
  if ($Expected -like '*window closed') { [void](Wait-Until { $script:Manager.HasExited } 10) } else { Start-Sleep 4 }
  Start-Sleep -Milliseconds 700
  Save-Screen $Name
  $Opened = if ((Get-FolderPaths) -contains "$Folder\sample") { 'folder opened' } else { 'no folder' }
  $Window = if ($script:Manager.HasExited) { 'window closed' } else { 'window stays' }
  $Code = if (-not $script:Extractor) { 'not started' } elseif ($script:Extractor.HasExited) { $script:Extractor.ExitCode } else { 'running' }
  Add-Result $Case $Expected "$Opened, $Window" "extractor exit=$Code"
  Get-Process NanaZip.* -ErrorAction SilentlyContinue | Stop-Process -Force
  Close-Folders
}

function Open-Settings {
  [void][Menu]::PostMessage($script:Main, 0x111, [IntPtr]900, $Zero)
  $Ready = Wait-Until { $script:Sheet = [PopupMenu]::FindDialog([uint32]$script:Manager.Id); $script:Sheet -ne $Zero } 10
  if (-not $Ready) { Save-Screen 'no-options'; throw 'Options did not open' }
  Start-Sleep -Milliseconds 500
  [void][Menu]::SendMessage($script:Sheet, 0x465, [IntPtr]3, $Zero)
  Start-Sleep -Milliseconds 500
}

function Get-OnOff([int]$Value) { if ($Value) { 'on' } else { 'off' } }

function Set-Option([string]$Name, [int]$Id, [string]$ExpectedBefore, [int]$Checked, [bool]$Apply = $true) {
  Open-Manager 'C:\nzcheck'
  Open-Settings
  $Option = [PopupMenu]::FindControl($script:Sheet, $Id)
  if ($Option -eq $Zero) { Save-Screen 'no-option'; Add-Result "$Name / option" 'present' 'missing' ''; Complete-Check }
  $Before = [int][Menu]::SendMessage($Option, 0xF0, $Zero, $Zero)
  if ($Before -ne $Checked) { [void][Menu]::SendMessage($Option, 0xF5, $Zero, $Zero) }
  Start-Sleep -Milliseconds 300
  Save-Screen "$Name-settings"
  [void][Menu]::PostMessage($script:Sheet, 0x471, [IntPtr]$(if ($Apply) { 3 } else { 5 }), $Zero)
  [void](Wait-Until { [PopupMenu]::FindDialog([uint32]$script:Manager.Id) -eq $Zero } 10)
  Add-Result "$Name / option before the change" $ExpectedBefore (Get-OnOff $Before) ''
  $script:Manager | Stop-Process -Force
  [void](Wait-Until { $script:Manager.HasExited } 5)
}

function Set-CloseOption([string]$Name, [int]$Checked) { Set-Option $Name 2514 (Get-OnOff (1 - $Checked)) $Checked }

function Test-Dialog([string]$Name, [string]$ExpectedBox, [int]$Checked, [string]$Expected) {
  $Folder = New-ArchiveCase $Name
  Open-Manager "`"$Folder\sample.zip`" -open"; Press-ExtractButton; Wait-ExtractDialog $Checked
  Save-Screen "$Name-dialog"
  Add-Result "$Name / box in the extract dialog" $ExpectedBox (Get-OnOff $script:BoxBefore) ''
  Close-ExtractDialog 1
  Add-WindowResult $Name "$Name / extract" $Expected $Folder
}

function Test-SettingSuite {
  New-Item -ItemType Directory -Force C:\nzcheck | Out-Null
  $OpenFolder = 3433
  $CloseWindow = 2514

  Set-Option 'first-cancel' $OpenFolder 'off' 1 $false
  Set-Option 'first-ok' $OpenFolder 'off' 1
  Test-Quick 'setting-on' 'opened'
  Test-Dialog 'folder-on' 'on' -1 'folder opened, window stays'

  Set-Option 'add-close' $CloseWindow 'off' 1
  Test-Dialog 'both-on' 'on' -1 'folder opened, window closed'

  Test-Dialog 'untick-in-dialog' 'on' 0 'no folder, window closed'
  Set-Option 'after-untick' $OpenFolder 'off' 1
  Test-Dialog 'both-on-again' 'on' -1 'folder opened, window closed'

  Set-Option 'turn-off' $OpenFolder 'on' 0
  Test-Quick 'setting-off' 'none'
  Test-Dialog 'folder-off' 'off' -1 'no folder, window closed'
}

function Test-WindowSuite {
  New-Item -ItemType Directory -Force C:\nzcheck | Out-Null

  $Folder = New-ArchiveCase 'close-off'
  Open-Manager "`"$Folder\sample.zip`" -open"; Save-Screen 'close-off-opened'; Press-ExtractButton; Wait-ExtractDialog; Close-ExtractDialog 1
  Add-WindowResult 'close-off' 'option off / extract' 'folder opened, window stays' $Folder

  Set-CloseOption 'turn-on' 1

  $Folder = New-ArchiveCase 'close-on'
  Open-Manager "`"$Folder\sample.zip`" -open"; Press-ExtractButton; Wait-ExtractDialog; Save-Screen 'close-on-dialog'; Close-ExtractDialog 1
  Add-WindowResult 'close-on' 'option on / extract' 'folder opened, window closed' $Folder

  $Folder = New-ArchiveCase 'cancel'
  Open-Manager "`"$Folder\sample.zip`" -open"; Press-ExtractButton; Wait-ExtractDialog; Close-ExtractDialog 2
  Add-WindowResult 'cancel' 'option on / cancel' 'no folder, window stays' $Folder

  $Folder = New-ArchiveCase 'damaged' $true
  Open-Manager "`"$Folder\sample.zip`" -open"; Press-ExtractButton; Wait-ExtractDialog; Close-ExtractDialog 1
  Start-Sleep 3; Save-Screen 'damaged-error'
  Press-Button $script:Extractor 'Close'; [void](Wait-Until { $script:Extractor.HasExited } 10)
  Add-WindowResult 'damaged' 'option on / damaged archive' 'no folder, window stays' $Folder

  $Folder = New-ArchiveCase 'selected'
  Open-Manager "`"$Folder\sample.zip`" -open"
  [PopupMenu]::Press($script:List, 0x24, 1); [PopupMenu]::Press($script:List, 0x28, 1); Start-Sleep -Milliseconds 400
  Press-ExtractButton; Press-Button $script:Manager 'Extract all...'; Wait-ExtractDialog; Close-ExtractDialog 1
  Add-WindowResult 'selected' 'option on / item selected, Extract all' 'folder opened, window closed' $Folder

  $Folder = New-ArchiveCase 'part'
  Open-Manager "`"$Folder\sample.zip`" -open"
  [PopupMenu]::Press($script:List, 0x24, 1); [PopupMenu]::Press($script:List, 0x28, 1); Start-Sleep -Milliseconds 400
  Press-ExtractButton; Press-Button $script:Manager 'OK'
  if (-not (Wait-Until { Test-Path "$Folder\big.bin" } 10)) { Save-Screen 'no-part'; throw 'The selected file was not extracted' }
  Add-WindowResult 'part' 'option on / only the selected file' 'no folder, window stays' $Folder

  $Folder = New-ArchiveCase 'browsed'
  Open-Manager "$Folder"
  [PopupMenu]::Press($script:List, 0x24, 1); [PopupMenu]::Press($script:List, 0x0D, 1); Start-Sleep 1
  Save-Screen 'browsed-inside'
  Press-ExtractButton
  if (Wait-Until { Find-Button $script:Manager 'Extract all...' } 3) { Press-Button $script:Manager 'Extract all...' }
  Wait-ExtractDialog; Close-ExtractDialog 1
  Add-WindowResult 'browsed' 'option on / archive reached by browsing' 'folder opened, window stays' $Folder

  $Folder = New-ArchiveCase 'moved'
  Open-Manager "`"$Folder\sample.zip`" -open"; Press-ExtractButton; Wait-ExtractDialog
  [PopupMenu]::Press($script:List, 0x08, 1); Start-Sleep 1; Save-Screen 'moved-outside'; Close-ExtractDialog 1
  Add-WindowResult 'moved' 'option on / left the archive meanwhile' 'folder opened, window stays' $Folder

  $Folder = New-ArchiveCase 'modal'
  Open-Manager "`"$Folder\sample.zip`" -open"; Press-ExtractButton; Wait-ExtractDialog; Open-Settings; Close-ExtractDialog 1
  Add-WindowResult 'modal' 'option on / options open meanwhile' 'folder opened, window stays' $Folder

  Set-CloseOption 'turn-off' 0

  $Folder = New-ArchiveCase 'close-off-again'
  Open-Manager "`"$Folder\sample.zip`" -open"; Press-ExtractButton; Wait-ExtractDialog; Close-ExtractDialog 1
  Add-WindowResult 'close-off-again' 'option off again / extract' 'folder opened, window stays' $Folder
}

function Complete-Check {
  $Results | ConvertTo-Json | Set-Content (Join-Path $Out 'results.json')
  $Failed = @($Results | Where-Object { -not $_.Pass }).Count
  Write-Host "$Variant $Suite`: $($Results.Count - $Failed)/$($Results.Count) as expected"
  exit $Failed
}

auditpol /set /subcategory:'{0CCE922B-69AE-11D9-BED3-505054503030}' /success:enable | Out-Null
reg add HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System\Audit /t REG_DWORD /f /v ProcessCreationIncludeCmdLine_Enabled /d 1 | Out-Null
if ($PackageRoot) {
  reg add HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock /t REG_DWORD /f /v AllowDevelopmentWithoutDevLicense /d 1 | Out-Null
  Add-AppxPackage -Register (Join-Path $PackageRoot 'AppxManifest.xml')
}
Get-AppxPackage *LalaZip | Format-List Name, Version, InstallLocation, Status | Out-String | Write-Host
if (-not (Get-Process explorer -ErrorAction SilentlyContinue)) { Start-Process explorer.exe; Start-Sleep 5 }
Close-Folders

if ($Suite -eq 'window') { Test-WindowSuite; Complete-Check }
if ($Suite -eq 'setting') { Test-SettingSuite; Complete-Check }

$Titles = $null
try { [void][Menu]::Run((New-Case 'titles') + '\sample.zip', '-') } catch { $Titles = $_.Exception.InnerException.Message; Write-Host $Titles }

Test-Compress '7z'
Test-Compress 'zip'
Test-Quick 'default' 'none'
Set-OptionInDialog 'tick' 1
Test-Quick 'enabled' $ExpectWhenEnabled
Test-FileManager 'enabled' $ExpectWhenEnabled
Test-Several 'enabled' $(if ($ExpectWhenEnabled -eq 'opened') { 'opened second' } else { 'none' })

$Folder = New-Case 'enabled-corrupt' $true
[void][Menu]::Run("$Folder\sample.zip", 'Extract to "sample\"')
$Seen = Wait-Until { (Get-FolderPaths).Count -gt 0 } 6
Save-Screen 'enabled-corrupt'
Add-Result 'enabled / damaged archive' 'none' $(if ($Seen) { 'opened' } else { 'none' }) ''
Get-Extractor | Stop-Process -Force
Close-Folders

Set-OptionInDialog 'untick' 0
Test-Quick 'disabled' 'none'
Test-FileManager 'disabled' 'none'

$Lines = Get-WinEvent -FilterHashtable @{ LogName = 'Security'; Id = 4688 } -ErrorAction SilentlyContinue |
  Where-Object { $_.Properties[5].Value -like '*NanaZip.Universal.Windows.exe' } | Sort-Object TimeCreated |
  ForEach-Object { $_.Properties[8].Value }
$Lines | Set-Content (Join-Path $Out 'command-lines.txt')
$Lines | ForEach-Object { Write-Host "CMD $_" }
Complete-Check
