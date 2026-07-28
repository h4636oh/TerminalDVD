# Terminal DVD screensaver — bounce ASCII art off the edges.
# Works in Windows PowerShell 5.1 and PowerShell 7+.

[CmdletBinding()]
param(
    [Alias('f')]
    [string]$File = '',

    [Alias('c')]
    [ValidateRange(0, 7)]
    [int]$Color = 0,

    [Alias('m')]
    [switch]$Mono,

    [Alias('s')]
    [ValidateRange(1, 2147483647)]
    [int]$Speed = 50,

    [Alias('h')]
    [switch]$Help
)

$ErrorActionPreference = 'Stop'

function Show-Usage {
    @"
Usage: dvd.ps1 [options]

  -f, -File PATH    Load custom art from a text file (UTF-8)
  -c, -Color N      Color index (0-7); start color when cycling, fixed with -Mono
  -m, -Mono         Single color — do not change color on bounce
  -s, -Speed MS     Frame delay in ms, default 50
  -h, -Help         Show this help
"@
}

if ($Help) {
    Show-Usage
    exit 0
}

# ConsoleColor palette (8 entries, indices 0-7)
$Colors = @(
    [ConsoleColor]::Red,
    [ConsoleColor]::Green,
    [ConsoleColor]::Yellow,
    [ConsoleColor]::Blue,
    [ConsoleColor]::Magenta,
    [ConsoleColor]::Cyan,
    [ConsoleColor]::White,
    [ConsoleColor]::DarkYellow
)
$CornerColor = [ConsoleColor]::White

$DefaultArt = @"
 ____  _   _ ____  
|  _ \| | | |  _ \ 
| | | | | | | | | |
| |_| | |_| | |_| |
|____/ \___/|____/ 
"@

function Get-ArtLines {
    param([string]$Raw)

    $lines = New-Object System.Collections.Generic.List[string]
    $maxW = 0
    foreach ($line in ($Raw -split "`r?`n", -1)) {
        $stripped = $line -replace '\s+$', ''
        [void]$lines.Add($stripped)
        if ($stripped.Length -gt $maxW) { $maxW = $stripped.Length }
    }
    # Drop a single trailing empty line from here-string / file end
    while ($lines.Count -gt 0 -and $lines[$lines.Count - 1] -eq '') {
        $lines.RemoveAt($lines.Count - 1)
    }
    if ($lines.Count -lt 1 -or $maxW -lt 1) {
        throw 'Art is empty'
    }
    return @{
        Lines  = $lines.ToArray()
        Width  = $maxW
        Height = $lines.Count
    }
}

function Get-TermSize {
    # Leave one row free for host scroll quirks
    $cols = [Console]::WindowWidth
    $rows = [Math]::Max(1, [Console]::WindowHeight - 1)
    return @{ Cols = $cols; Rows = $rows }
}

function Write-Art {
    param(
        [int]$X,
        [int]$Y,
        [string[]]$Lines,
        [ConsoleColor]$Fg
    )
    $old = [Console]::ForegroundColor
    [Console]::ForegroundColor = $Fg
    for ($i = 0; $i -lt $Lines.Length; $i++) {
        $row = $Y + $i
        if ($row -lt 0 -or $row -ge [Console]::WindowHeight) { continue }
        [Console]::SetCursorPosition($X, $row)
        [Console]::Write($Lines[$i])
    }
    [Console]::ForegroundColor = $old
}

function Clear-Art {
    param(
        [int]$X,
        [int]$Y,
        [int]$Width,
        [int]$Height
    )
    $blanks = ' ' * $Width
    for ($i = 0; $i -lt $Height; $i++) {
        $row = $Y + $i
        if ($row -lt 0 -or $row -ge [Console]::WindowHeight) { continue }
        try {
            [Console]::SetCursorPosition($X, $row)
            [Console]::Write($blanks)
        } catch {
            # Ignore race with resize
        }
    }
}

# --- Load art ---
if ($File) {
    if (-not (Test-Path -LiteralPath $File)) {
        Write-Error "Art file not found: $File"
        exit 1
    }
    $raw = Get-Content -LiteralPath $File -Raw -Encoding UTF8
} else {
    $raw = $DefaultArt
}

$art = Get-ArtLines -Raw $raw
$artLines = $art.Lines
$artW = $art.Width
$artH = $art.Height

$size = Get-TermSize
if ($artW -gt $size.Cols -or $artH -gt $size.Rows) {
    Write-Error "Art (${artW}x${artH}) does not fit terminal ($($size.Cols)x$($size.Rows))"
    exit 1
}

$savedFg = [Console]::ForegroundColor
$savedCursor = [Console]::CursorVisible
$cleaned = $false

function Restore-Terminal {
    if ($script:cleaned) { return }
    $script:cleaned = $true
    try {
        [Console]::ForegroundColor = $savedFg
        [Console]::CursorVisible = $savedCursor
        [Console]::Clear()
        [Console]::SetCursorPosition(0, 0)
    } catch { }
}

try {
    [Console]::CursorVisible = $false
    [Console]::Clear()

    $maxX = [Math]::Max(0, $size.Cols - $artW)
    $maxY = [Math]::Max(0, $size.Rows - $artH)

    $rng = [System.Random]::new()
    $x = $rng.Next(0, $maxX + 1)
    $y = $rng.Next(0, $maxY + 1)
    $dx = if ($rng.Next(0, 2) -eq 0) { -1 } else { 1 }
    $dy = if ($rng.Next(0, 2) -eq 0) { -1 } else { 1 }

    $prevX = $x
    $prevY = $y
    $colorIdx = $Color
    $fg = $Colors[$colorIdx]

    while ($true) {
        if ([Console]::KeyAvailable) {
            [void][Console]::ReadKey($true)
            break
        }

        $size = Get-TermSize
        $maxX = [Math]::Max(0, $size.Cols - $artW)
        $maxY = [Math]::Max(0, $size.Rows - $artH)
        if ($x -gt $maxX) { $x = $maxX }
        if ($y -gt $maxY) { $y = $maxY }

        Clear-Art -X $prevX -Y $prevY -Width $artW -Height $artH

        $nextX = $x + $dx
        $nextY = $y + $dy
        $bounced = $false
        $hitX = $false
        $hitY = $false

        if ($nextX -lt 0 -or $nextX -gt $maxX) {
            $dx = -$dx
            $hitX = $true
            $bounced = $true
        }
        if ($nextY -lt 0 -or $nextY -gt $maxY) {
            $dy = -$dy
            $hitY = $true
            $bounced = $true
        }

        $x = $x + $dx
        $y = $y + $dy
        if ($x -lt 0) { $x = 0 }
        if ($y -lt 0) { $y = 0 }
        if ($x -gt $maxX) { $x = $maxX }
        if ($y -gt $maxY) { $y = $maxY }

        if ($bounced -and -not $Mono) {
            if ($hitX -and $hitY) {
                $fg = $CornerColor
                $colorIdx = ($colorIdx + 1) % 8
            } else {
                $colorIdx = ($colorIdx + 1) % 8
                $fg = $Colors[$colorIdx]
            }
        } else {
            $fg = $Colors[$colorIdx]
        }

        Write-Art -X $x -Y $y -Lines $artLines -Fg $fg
        $prevX = $x
        $prevY = $y

        Start-Sleep -Milliseconds $Speed
    }
}
finally {
    Restore-Terminal
}
