#Requires -Version 5
<#
.SYNOPSIS
    Focus Timer - terminal Pomodoro with progress bar and session log.
.EXAMPLE
    .\timer.ps1              (25-min work session)
    .\timer.ps1 work
    .\timer.ps1 break        (5-min break)
    .\timer.ps1 longbreak    (15-min break)
    .\timer.ps1 stats
    .\timer.ps1 work -Minutes 50
#>

param(
    [ValidateSet("work","break","longbreak","stats")]
    [string]$Command = "work",
    [int]$Minutes = 0
)

$SessionsFile = Join-Path $PSScriptRoot "sessions.json"
$BarWidth = 42

$Durations = @{
    work      = 25 * 60
    break     = 5  * 60
    longbreak = 15 * 60
}

function Write-Header {
    Write-Host ""
    Write-Host "  +----------------------+" -ForegroundColor Cyan
    Write-Host "  |    FOCUS  TIMER      |" -ForegroundColor Cyan
    Write-Host "  +----------------------+" -ForegroundColor Cyan
}

function Format-Time([int]$Seconds) {
    $m = [Math]::Floor($Seconds / 60)
    $s = $Seconds % 60
    return ("{0}" -f $m).PadLeft(2,'0') + ":" + ("{0}" -f $s).PadLeft(2,'0')
}

function Draw-Bar([int]$Elapsed, [int]$Total, [string]$Color) {
    $filled    = [Math]::Floor($BarWidth * $Elapsed / $Total)
    $empty     = $BarWidth - $filled
    $bar       = ("#" * $filled) + ("-" * $empty)
    $pct       = [Math]::Floor(100 * $Elapsed / $Total)
    $remaining = Format-Time ($Total - $Elapsed)
    try { [Console]::SetCursorPosition(0, [Console]::CursorTop) } catch {}
    Write-Host ("  [{0}] {1,3}%  {2} left  " -f $bar, $pct, $remaining) -ForegroundColor $Color -NoNewline
}

function Play-Tick {
    try { [Console]::Beep(440, 60) } catch {}
}

function Play-Done {
    try {
        [Console]::Beep(880,  150)
        Start-Sleep -Milliseconds 50
        [Console]::Beep(1100, 150)
        Start-Sleep -Milliseconds 50
        [Console]::Beep(1320, 300)
    } catch {}
}

function Load-Sessions {
    if (Test-Path $SessionsFile) {
        $raw    = Get-Content $SessionsFile -Raw
        $parsed = $raw | ConvertFrom-Json
        if ($null -eq $parsed) { return @() }
        if ($parsed -isnot [array]) { return @($parsed) }
        return $parsed
    }
    return @()
}

function Save-Session([string]$Type, [int]$Mins) {
    $sessions = Load-Sessions
    $entry = [PSCustomObject]@{
        date    = (Get-Date -Format "yyyy-MM-dd")
        time    = (Get-Date -Format "HH:mm")
        type    = $Type
        minutes = $Mins
    }
    $sessions += $entry
    $sessions | ConvertTo-Json -Depth 3 | Set-Content $SessionsFile -Encoding UTF8
}

function Run-Timer([string]$Label, [int]$Duration, [string]$Color) {
    Write-Host ""
    Write-Host "  $Label" -ForegroundColor $Color
    Write-Host ("  Duration: " + (Format-Time $Duration)) -ForegroundColor DarkGray
    Write-Host ""

    $start      = [DateTime]::Now
    $lastMinute = -1
    $cursorWas  = $true
    try { $cursorWas = [Console]::CursorVisible; [Console]::CursorVisible = $false } catch {}

    try {
        while ($true) {
            $elapsed   = ([DateTime]::Now - $start).TotalSeconds
            $remaining = $Duration - $elapsed
            if ($remaining -le 0) { break }

            Draw-Bar ([int]$elapsed) $Duration $Color

            $curMin = [Math]::Floor($elapsed / 60)
            if ($curMin -ne $lastMinute -and $curMin -gt 0) {
                Play-Tick
                $lastMinute = $curMin
            }

            Start-Sleep -Milliseconds 500
        }
    } catch {
        try { [Console]::CursorVisible = $cursorWas } catch {}
        Write-Host ""
        Write-Host "  Session cancelled." -ForegroundColor Yellow
        return $false
    }

    Draw-Bar $Duration $Duration $Color
    [Console]::CursorVisible = $cursorWas

    Write-Host ""
    Write-Host ""
    Write-Host "  Done! Great work." -ForegroundColor Green
    Play-Done
    return $true
}

function Show-Stats {
    $sessions = Load-Sessions
    if ($sessions.Count -eq 0) {
        Write-Host ""
        Write-Host "  No sessions yet. Run: .\timer.ps1" -ForegroundColor DarkGray
        Write-Host ""
        return
    }

    $today          = Get-Date -Format "yyyy-MM-dd"
    $todaySessions  = @($sessions | Where-Object { $_.date -eq $today })
    $workSessions   = @($todaySessions | Where-Object { $_.type -eq "work" })
    $breakSessions  = @($todaySessions | Where-Object { $_.type -in @("break","long break") })

    $totalFocus  = ($workSessions  | Measure-Object -Property minutes -Sum).Sum
    $totalBreaks = ($breakSessions | Measure-Object -Property minutes -Sum).Sum
    if ($null -eq $totalFocus)  { $totalFocus  = 0 }
    if ($null -eq $totalBreaks) { $totalBreaks = 0 }

    Write-Host ""
    Write-Host "  Today's Focus Stats" -ForegroundColor Cyan
    Write-Host ("  " + ("-" * 36)) -ForegroundColor DarkGray

    Write-Host "  Work sessions :  " -NoNewline -ForegroundColor DarkGray
    Write-Host ("{0,-3}" -f $workSessions.Count) -NoNewline -ForegroundColor Green
    Write-Host ("  ({0} min)" -f $totalFocus) -ForegroundColor DarkGray

    Write-Host "  Break sessions:  " -NoNewline -ForegroundColor DarkGray
    Write-Host ("{0,-3}" -f $breakSessions.Count) -NoNewline -ForegroundColor Yellow
    Write-Host ("  ({0} min)" -f $totalBreaks) -ForegroundColor DarkGray
    Write-Host ""

    if ($workSessions.Count -gt 0) {
        Write-Host "  Session log:" -ForegroundColor DarkGray
        foreach ($s in $todaySessions) {
            $icon  = if ($s.type -eq "work") { "[W]" } else { "[B]" }
            $color = if ($s.type -eq "work") { "Green" } else { "Yellow" }
            $title = (Get-Culture).TextInfo.ToTitleCase($s.type)
            Write-Host ("    {0}  " -f $s.time) -NoNewline -ForegroundColor DarkGray
            Write-Host ("{0} " -f $icon) -NoNewline -ForegroundColor $color
            Write-Host ("{0} - {1} min" -f $title, $s.minutes)
        }
    }

    $allWork  = @($sessions | Where-Object { $_.type -eq "work" })
    $allTotal = ($allWork | Measure-Object -Property minutes -Sum).Sum
    $allDays  = ($allWork | Select-Object -ExpandProperty date -Unique | Measure-Object).Count
    if ($null -eq $allTotal) { $allTotal = 0 }

    Write-Host ""
    Write-Host ("  All time: {0} sessions across {1} day(s) - {2} min total" -f $allWork.Count, $allDays, $allTotal) -ForegroundColor DarkGray
    Write-Host ""
}

# ── MAIN ──

Write-Header

if ($Command -eq "stats") {
    Show-Stats
    exit 0
}

$duration = $Durations[$Command]
if ($Minutes -gt 0) { $duration = $Minutes * 60 }

$labelMap = @{ work = "Work Session"; break = "Short Break"; longbreak = "Long Break" }
$colorMap = @{ work = "Green";        break = "Yellow";      longbreak = "Cyan"       }

$label = $labelMap[$Command]
$color = $colorMap[$Command]

$completed = Run-Timer $label $duration $color

if ($completed) {
    $saveType = if ($Command -eq "longbreak") { "long break" } else { $Command }
    Save-Session $saveType ([int]($duration / 60))
    Write-Host "  Session saved. Run .\timer.ps1 stats to see your day." -ForegroundColor DarkGray
}

Write-Host ""
