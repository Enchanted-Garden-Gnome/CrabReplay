# Keys and mouse for the test scenarios (see "INPUT" in game_test.sh). Only ever acts on the game's window.
#   KEY <name> [ms]          holds a key, by window message (works while the window is behind others)
#   REALKEY <name>           presses a key for real, for UE4SS key binds; only if the game is in front
#   CLICK <x> <y>            moves the mouse there and clicks; x and y from 0 to 1 across the window; needs the front
#   GLIDE <x> <y>            the same, but the mouse moves there slowly (for films)
#   DRAG <x1> <x2> <y>       presses at x1, moves to x2 in 3 s, stays there for 1 s, lets go; says if the cursor was visible
#   WHEEL <UP|DOWN> <notches> turns the mouse wheel
#   TURN <dx> <dy>           (m100 is minus 100) drags with the right mouse button held; only if the game is in front
param([string]$What, [string]$A, [string]$B, [string]$C)
Add-Type @"
using System; using System.Runtime.InteropServices;
public class In {
  [StructLayout(LayoutKind.Sequential)] public struct P { public int X, Y; }
  [StructLayout(LayoutKind.Sequential)] public struct R { public int L, T, Rt, B; }
  [StructLayout(LayoutKind.Sequential)] public struct CI { public int Size, Flags; public IntPtr Cursor; public P At; }
  [DllImport("user32.dll")] public static extern bool GetCursorInfo(ref CI i);
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out R r);
  [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h, ref P p);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern bool GetCursorPos(out P p);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern uint MapVirtualKey(uint c, uint t);
  [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
  [DllImport("user32.dll")] public static extern void mouse_event(uint flags, int x, int y, int data, UIntPtr extra);
}
"@
[void][In]::SetProcessDPIAware()
$p = Get-Process CrabChampions-Win64-Shipping -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $p) { Write-Output "no game"; exit 1 }
$h = $p.MainWindowHandle; $none = [UIntPtr]::Zero
$A = $A -replace "^m(?=\d)", "-"; $B = $B -replace "^m(?=\d)", "-"
$vks = @{ F9 = 0x78; F10 = 0x79; ENTER = 0x0D; ESC = 0x1B; SPACE = 0x20; SHIFT = 0x10; LEFT = 0x25; RIGHT = 0x27; COMMA = 0xBC; PERIOD = 0xBE }
function Vk($name) { if ($vks[$name]) { $vks[$name] } else { [int][char]$name } }
function Front {
  [void][In]::SetForegroundWindow($h); Start-Sleep -Milliseconds 100
  if ([In]::GetForegroundWindow() -ne $h) { Write-Output "the game is not in front: $What $A not done"; exit 1 }
}
switch ($What) {
  "KEY" {
    $vk = Vk $A; $ms = if ($B) { [int]$B } else { 80 }
    $scan = [In]::MapVirtualKey($vk, 0); $ext = if ($A -in "LEFT", "RIGHT") { 0x1000000 } else { 0 }
    [void][In]::PostMessage($h, 0x100, [IntPtr]$vk, [IntPtr](1 + ($scan -shl 16) + $ext)); Start-Sleep -Milliseconds $ms
    [void][In]::PostMessage($h, 0x101, [IntPtr]$vk, [IntPtr]([int64]0xC0000001 + ($scan -shl 16) + $ext))
  }
  "REALKEY" {
    Front; $vk = Vk $A
    [In]::keybd_event($vk, 0, 0, $none); Start-Sleep -Milliseconds 80; [In]::keybd_event($vk, 0, 2, $none)
  }
  "CLICK" {
    Front
    $r = New-Object In+R; [void][In]::GetClientRect($h, [ref]$r)
    $c = New-Object In+P; $c.X = [int]([double]$A * $r.Rt); $c.Y = [int]([double]$B * $r.B); [void][In]::ClientToScreen($h, [ref]$c)
    [void][In]::SetCursorPos($c.X, $c.Y); [In]::mouse_event(1, 1, 0, 0, $none); Start-Sleep -Milliseconds 300
    [In]::mouse_event(2, 0, 0, 0, $none); Start-Sleep -Milliseconds 100; [In]::mouse_event(4, 0, 0, 0, $none)
  }
  "GLIDE" {
    Front
    $r = New-Object In+R; [void][In]::GetClientRect($h, [ref]$r)
    $c = New-Object In+P; $c.X = [int]([double]$A * $r.Rt); $c.Y = [int]([double]$B * $r.B); [void][In]::ClientToScreen($h, [ref]$c)
    $o = New-Object In+P; [void][In]::GetCursorPos([ref]$o)
    for ($i = 1; $i -le 36; $i++) { $k = $i / 36; $k = $k * $k * (3 - 2 * $k)
      [void][In]::SetCursorPos([int]($o.X + ($c.X - $o.X) * $k), [int]($o.Y + ($c.Y - $o.Y) * $k)); [In]::mouse_event(1, 0, 0, 0, $none); Start-Sleep -Milliseconds 14 }
    Start-Sleep -Milliseconds 250
    [In]::mouse_event(2, 0, 0, 0, $none); Start-Sleep -Milliseconds 100; [In]::mouse_event(4, 0, 0, 0, $none)
  }
  "DRAG" {
    Front
    $r = New-Object In+R; [void][In]::GetClientRect($h, [ref]$r)
    $o = New-Object In+P; [void][In]::ClientToScreen($h, [ref]$o)
    $from = [double]$A * $r.Rt; $to = [double]$B * $r.Rt; $y = [int]($o.Y + [double]$C * $r.B)
    [void][In]::SetCursorPos([int]($o.X + $from), $y); [In]::mouse_event(1, 1, 0, 0, $none); Start-Sleep -Milliseconds 400
    [In]::mouse_event(2, 0, 0, 0, $none); Start-Sleep -Milliseconds 100
    # (moved by steps, like a hand does: a locked cursor then stays behind)
    $seen = 0; $sent = 0
    for ($i = 1; $i -le 100; $i++) {
      $dx = [int](($to - $from) * $i / 100) - $sent; $sent += $dx
      $at = New-Object In+P; [void][In]::GetCursorPos([ref]$at); [void][In]::SetCursorPos($at.X + $dx, $at.Y); [In]::mouse_event(1, 0, 0, 0, $none)
      $ci = New-Object In+CI; $ci.Size = [Runtime.InteropServices.Marshal]::SizeOf($ci); [void][In]::GetCursorInfo([ref]$ci)
      if ($ci.Flags -eq 1) { $seen++ }
      Start-Sleep -Milliseconds 20
    }
    Start-Sleep -Milliseconds 1000; [In]::mouse_event(4, 0, 0, 0, $none)
    $at = New-Object In+P; [void][In]::GetCursorPos([ref]$at)
    Write-Output "  drag: cursor visible in $seen of 100 steps, ended $([Math]::Round(($at.X - $o.X - $to), 0)) pixels from where it should"
  }
  "WHEEL" {
    $c = New-Object In+P; $c.X = 400; $c.Y = 300; [void][In]::ClientToScreen($h, [ref]$c)
    $sign = if ($A -eq "UP") { 1 } else { -1 }
    for ($i = 0; $i -lt [int]$B; $i++) {
      [void][In]::PostMessage($h, 0x20A, [IntPtr]([int64]($sign * 120) -shl 16), [IntPtr](($c.Y -shl 16) -bor $c.X)); Start-Sleep -Milliseconds 60 }
  }
  "TURN" {
    Front
    $c = New-Object In+P; $c.X = 500; $c.Y = 250; [void][In]::ClientToScreen($h, [ref]$c); [void][In]::SetCursorPos($c.X, $c.Y); Start-Sleep -Milliseconds 100
    [In]::mouse_event(8, 0, 0, 0, $none); Start-Sleep -Milliseconds 100
    for ($i = 0; $i -lt 10; $i++) { [In]::mouse_event(1, [int]$A / 10, [int]$B / 10, 0, $none); Start-Sleep -Milliseconds 20 }
    Start-Sleep -Milliseconds 100; [In]::mouse_event(16, 0, 0, 0, $none)
  }
}
