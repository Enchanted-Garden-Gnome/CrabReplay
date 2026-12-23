# holds the left mouse button in the game window only (window messages, no global input), for N seconds
param([int]$Seconds = 25)
Add-Type @"
using System; using System.Runtime.InteropServices;
public class W { [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l); }
"@
$end = (Get-Date).AddSeconds($Seconds); $l = [IntPtr]((300 -shl 16) -bor 640)
while ((Get-Date) -lt $end) {
  $p = Get-Process CrabChampions-Win64-Shipping -ErrorAction SilentlyContinue | Select-Object -First 1
  if (-not $p) { break }
  [void][W]::PostMessage($p.MainWindowHandle, 0x201, [IntPtr]1, $l); Start-Sleep -Milliseconds 1500
  [void][W]::PostMessage($p.MainWindowHandle, 0x202, [IntPtr]0, $l); Start-Sleep -Milliseconds 100
}
