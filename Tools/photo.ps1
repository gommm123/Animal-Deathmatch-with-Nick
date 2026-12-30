# -Keys '6:13 9:39' presses Enter after 6 s and Right after 9 s (Windows key numbers).
# Starts a program, waits, photographs its window several times, and closes it again. For checking what a player really sees.
param([string]$Exe, [string]$Arguments = ' ', [string]$Out = 'played', [string]$At = '8 20 35', [string]$Keys = '')
Add-Type -AssemblyName System.Drawing
Add-Type @'
using System; using System.Runtime.InteropServices;
public struct R4 { public int L, T, R, B; }
public class Win { [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out R4 r); [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr dc, uint f);
[DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l); [DllImport("user32.dll")] public static extern uint MapVirtualKey(uint c, uint t); }
'@
$name = [IO.Path]::GetFileNameWithoutExtension($Exe)
$before = @(Get-Process | Where-Object { $_.ProcessName -like "$name*" } | ForEach-Object Id)
$start = Get-Date
$null = Start-Process -FilePath $Exe -ArgumentList $Arguments -PassThru
$plan = @($At -split '[ ,]+' | ForEach-Object { [pscustomobject]@{ T = [double]$_; K = 0 } })
if ($Keys) { $plan += @($Keys -split '[ ,]+' | ForEach-Object { $p = $_ -split ':'; [pscustomobject]@{ T = [double]$p[0]; K = [int]$p[1] } }) }
foreach ($step in ($plan | Sort-Object T)) {
	$t = $step.T
	$left = $t - ((Get-Date) - $start).TotalSeconds; if ($left -gt 0) { Start-Sleep -Milliseconds ([int]($left * 1000)) }
	$w = Get-Process | Where-Object { $_.ProcessName -like "$name*" -and $before -notcontains $_.Id -and $_.MainWindowHandle -ne 0 } | Select-Object -First 1
	if (-not $w) { "$t s: no window yet"; continue }
	if ($step.K) {
		$scan = [int64][Win]::MapVirtualKey($step.K, 0) -shl 16
		if ($step.K -ge 33 -and $step.K -le 40) { $scan = $scan -bor 0x1000000 }
		[void][Win]::PostMessage($w.MainWindowHandle, 0x100, [IntPtr]$step.K, [IntPtr]($scan -bor 1)); Start-Sleep -Milliseconds 60
		[void][Win]::PostMessage($w.MainWindowHandle, 0x101, [IntPtr]$step.K, [IntPtr]($scan -bor 0xC0000001L)); continue
	}
	$r = New-Object R4; [void][Win]::GetWindowRect($w.MainWindowHandle, [ref]$r)
	$bmp = New-Object Drawing.Bitmap ($r.R - $r.L), ($r.B - $r.T); $g = [Drawing.Graphics]::FromImage($bmp); $dc = $g.GetHdc()
	[void][Win]::PrintWindow($w.MainWindowHandle, $dc, 2); $g.ReleaseHdc($dc); $g.Dispose()
	$bmp.Save("$PSScriptRoot\..\Saved\Shots\${Out}_$t.png"); "$t s: $($w.ProcessName) $($w.Id), $([int]($w.WorkingSet64/1MB)) MB, responding $($w.Responding)"
}
Get-Process | Where-Object { $_.ProcessName -like "$name*" -and $before -notcontains $_.Id } | Stop-Process -Force
