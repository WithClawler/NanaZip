# Compares how fast and how light two packages start, by turns on one computer.
param(
  [Parameter(Mandatory)][string]$BaseRoot,
  [Parameter(Mandatory)][string]$NewRoot,
  [int]$Rounds = 12
)
$ErrorActionPreference = 'Stop'
$Out = Join-Path (Get-Location) 'result-speed'
New-Item -ItemType Directory -Force $Out | Out-Null

Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Threading;
public static class Speed {
  struct Rect { public int Left, Top, Right, Bottom; }
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindow(string name, string title);
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr window);
  [DllImport("user32.dll")] static extern bool GetClientRect(IntPtr window, out Rect rect);
  [DllImport("user32.dll")] static extern bool ClientToScreen(IntPtr window, ref Point point);
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr window, out int id);
  [DllImport("user32.dll")] static extern bool PostMessage(IntPtr window, uint message, IntPtr w, IntPtr l);
  // Whether an area has more than its background color.
  static bool Painted(Graphics graphics, Bitmap bitmap, int x, int y) {
    graphics.CopyFromScreen(x, y, 0, 0, bitmap.Size);
    var counts = new Dictionary<int, int>(); int most = 0;
    for (int i = 0; i < bitmap.Width; i += 2) for (int j = 0; j < bitmap.Height; j += 2) {
      int color = bitmap.GetPixel(i, j).ToArgb(); int count; counts.TryGetValue(color, out count);
      counts[color] = count + 1; if (count + 1 > most) most = count + 1;
    }
    return bitmap.Width * bitmap.Height / 4 - most > 40;
  }
  // Milliseconds until the window, the toolbar and the list are seen, then CPU
  // milliseconds and private megabytes after the window has been idle.
  public static double[] Launch(string alias, string arguments, int toolBar, int list) {
    var clock = Stopwatch.StartNew();
    Process.Start(new ProcessStartInfo(alias, arguments) { UseShellExecute = false }).Dispose();
    IntPtr window = IntPtr.Zero;
    while (clock.ElapsedMilliseconds < 20000) {
      window = FindWindow("NanaZip.Modern.FileManager", null);
      if (window != IntPtr.Zero && IsWindowVisible(window)) break;
      Thread.Sleep(1);
    }
    double visible = clock.Elapsed.TotalMilliseconds, tools = 0, items = 0;
    var origin = new Point(); ClientToScreen(window, ref origin);
    using (var bitmap = new Bitmap(120, 40)) using (var graphics = Graphics.FromImage(bitmap)) {
      while ((tools == 0 || items == 0) && clock.ElapsedMilliseconds < 20000) {
        if (tools == 0 && Painted(graphics, bitmap, origin.X + 10, origin.Y + toolBar)) tools = clock.Elapsed.TotalMilliseconds;
        if (items == 0 && Painted(graphics, bitmap, origin.X + 10, origin.Y + list)) items = clock.Elapsed.TotalMilliseconds;
      }
    }
    int id; GetWindowThreadProcessId(window, out id);
    Thread.Sleep(2500);
    double cpu, memory, threads;
    using (var process = Process.GetProcessById(id)) {
      cpu = process.TotalProcessorTime.TotalMilliseconds; memory = process.PrivateMemorySize64 / 1048576.0; threads = process.Threads.Count;
      PostMessage(window, 0x10, IntPtr.Zero, IntPtr.Zero);
      if (!process.WaitForExit(10000)) process.Kill();
    }
    return new[] { visible, tools, items, cpu, memory, threads };
  }
}
'@

reg add HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock /t REG_DWORD /f /v AllowDevelopmentWithoutDevLicense /d 1 | Out-Null
foreach ($Root in $BaseRoot, $NewRoot) { Add-AppxPackage -Register (Join-Path $Root 'AppxManifest.xml') }
$Apps = "$env:LOCALAPPDATA\Microsoft\WindowsApps"
# The place of the toolbar icons and of the first rows of the list.
$Packages = @(
  @{ Name = 'base'; Alias = "$Apps\NanaZip.exe"; ToolBar = 4; List = 108 }
  @{ Name = 'new'; Alias = "$Apps\LalaZip.exe"; ToolBar = 8; List = 128 }
)

New-Item -ItemType Directory -Force C:\speed\many | Out-Null
1..12 | ForEach-Object { [IO.File]::WriteAllText("C:\speed\many\file$_.txt", 'x' * 2000) }
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
[IO.Compression.ZipFile]::CreateFromDirectory('C:\speed\many', 'C:\speed\small.zip')
$Zip = [IO.Compression.ZipFile]::Open('C:\speed\large.zip', 'Create')
1..20000 | ForEach-Object { $Zip.CreateEntry("file$_.txt").Open().Dispose() }
$Zip.Dispose()

$Names = 'window', 'toolbar', 'list', 'cpu', 'memory', 'threads'
$Rows = foreach ($Round in 0..$Rounds) {
  foreach ($Archive in 'small', 'large') {
    $Order = if ($Round % 2) { 0, 1 } else { 1, 0 }
    foreach ($i in $Order) {
      $Package = $Packages[$i]
      $Values = [Speed]::Launch($Package.Alias, "C:\speed\$Archive.zip -open", $Package.ToolBar, $Package.List)
      $Row = [ordered]@{ round = $Round; archive = $Archive; package = $Package.Name }
      for ($n = 0; $n -lt $Names.Count; $n++) { $Row[$Names[$n]] = [Math]::Round($Values[$n], 1) }
      [pscustomobject]$Row
    }
  }
}
$Rows | Export-Csv (Join-Path $Out 'launches.csv') -NoTypeInformation
$Rows | Where-Object round -eq 0 | Format-Table | Out-String | Write-Host

function Median($Values) { $Sorted = @($Values | Sort-Object); ($Sorted[[Math]::Floor(($Sorted.Count - 1) / 2)] + $Sorted[[Math]::Ceiling(($Sorted.Count - 1) / 2)]) / 2 }
$Summary = foreach ($Archive in 'small', 'large') { foreach ($Name in $Names) {
  # The first round is only there for warming up.
  $Pick = { param($Package) @($Rows | Where-Object { $_.round -gt 0 -and $_.archive -eq $Archive -and $_.package -eq $Package } | Sort-Object round | ForEach-Object { $_.$Name }) }
  $Base = & $Pick 'base'; $New = & $Pick 'new'
  $Lower = 0; for ($n = 0; $n -lt $Base.Count; $n++) { if ($New[$n] -lt $Base[$n]) { $Lower++ } }
  [pscustomobject]@{ archive = $Archive; value = $Name; base = Median $Base; new = Median $New; change = '{0:P0}' -f ((Median $New) / (Median $Base) - 1); newLower = "$Lower/$($Base.Count)" }
} }
$Summary | Format-Table | Out-String | Write-Host
$Sizes = foreach ($Root in $BaseRoot, $NewRoot) { [Math]::Round((Get-ChildItem $Root -Recurse -File | Measure-Object Length -Sum).Sum / 1MB, 2) }
Write-Host "Package size (MB): base $($Sizes[0]), new $($Sizes[1])"
@{ summary = $Summary; sizes = $Sizes } | ConvertTo-Json -Depth 4 | Set-Content (Join-Path $Out 'summary.json')
