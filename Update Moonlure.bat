@echo off
title Moonlure updater
set "SELF=%~f0"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$t=[IO.File]::ReadAllText($env:SELF); Invoke-Expression $t.Substring($t.LastIndexOf('#'+'GO#')+4)" & pause & exit /b
#GO#
# Moonlure updater: compares this game folder with the newest version and fetches only the files that changed.
# It never touches saves or settings (Moonlure\Saved).
$ErrorActionPreference = 'Stop'; $Site = 'https://aaronacosssta.github.io/moonlure'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
function Get-Sum($p) { $h = [Security.Cryptography.SHA256]::Create(); $f = [IO.File]::OpenRead($p); try { -join ($h.ComputeHash($f) | ForEach-Object { $_.ToString('x2') }) } finally { $f.Dispose(); $h.Dispose() } }
function Test-Game($p) { $p -and (Test-Path -LiteralPath "$p\Moonlure.exe") -and (Test-Path -LiteralPath "$p\Moonlure\Content\Paks") }
function Get-Spot($rel) {
    if ($rel -notmatch '^[\w .+\-]+(/[\w .+\-]+)*$' -or $rel -match '(^|/)\.+(/|$)' -or $rel -match '^Moonlure/Saved(/|$)') { throw "The update lists a file it may not change: $rel" }
    Join-Path $game ($rel -replace '/', '\')
}
$moved = @(); $added = @(); $tmp = $null
try {
    $here = Split-Path -Parent $env:SELF; $game = $null
    foreach ($p in $here, (Join-Path $here 'Moonlure'), (Split-Path -Parent $here)) { if (Test-Game $p) { $game = $p; break } }
    if (-not $game) {
        Write-Host 'Pick your Moonlure folder (the one with Moonlure.exe in it).'
        Add-Type -AssemblyName System.Windows.Forms; $w = New-Object Windows.Forms.FolderBrowserDialog; $w.Description = 'Pick your Moonlure folder (the one with Moonlure.exe in it)'
        if ($w.ShowDialog() -eq 'OK') { foreach ($p in $w.SelectedPath, (Join-Path $w.SelectedPath 'Moonlure')) { if (Test-Game $p) { $game = $p; break } } }
        if (-not $game) { throw 'That folder has no Moonlure game in it. Nothing was changed.' }
    }
    $game = (Resolve-Path -LiteralPath $game).ProviderPath.TrimEnd('\'); Write-Host "Your game: $game"
    if (Get-Process | Where-Object { try { $_.Path -and $_.Path.StartsWith("$game\", 'OrdinalIgnoreCase') } catch { $false } }) { throw 'Moonlure is running. Close the game, then open the updater again.' }
    Write-Host 'Looking for updates...'
    $web = New-Object Net.WebClient; $web.Encoding = [Text.Encoding]::UTF8
    $new = $web.DownloadString("$Site/manifest.json?t=$([DateTime]::UtcNow.Ticks)") | ConvertFrom-Json
    if ($new.base -notmatch '^https://' -and $new.base -notmatch '^http://127\.0\.0\.1:') { throw 'The update has no safe address.' }
    Write-Host "Newest version: $($new.version)"; Write-Host 'Checking your files...'
    $need = @(foreach ($f in $new.files) { $to = Get-Spot $f.p; if (-not (Test-Path -LiteralPath $to) -or (Get-Item -LiteralPath $to).Length -ne $f.size -or (Get-Sum $to) -ne $f.sha) { $f } })
    $old = @(foreach ($f in $new.gone) { $to = Get-Spot $f.p; if ((Test-Path -LiteralPath $to) -and (Get-Sum $to) -eq $f.sha) { $f } })
    if (-not $need.Count -and -not $old.Count) { Write-Host ''; Write-Host "You already have the newest version ($($new.version)). Have fun!" -ForegroundColor Green; return }
    $mb = [math]::Ceiling(($need | Measure-Object zip -Sum).Sum / 1MB); $room = (($need | Measure-Object zip -Sum).Sum + 2 * ($need | Measure-Object size -Sum).Sum)
    $free = (New-Object IO.DriveInfo ([IO.Path]::GetPathRoot($game))).AvailableFreeSpace; if ($free -lt $room) { throw "Not enough free space: the update needs $([math]::Ceiling($room / 1MB)) MB." }
    Write-Host "$($need.Count) files to update, $mb MB to download."; $tmp = "$game\.update"; New-Item -ItemType Directory -Force "$tmp\new", "$tmp\old" | Out-Null
    $i = 0
    foreach ($f in $need) {
        $i++; $z = "$tmp\$($f.sha).gz"; $n = "$tmp\new\$($f.sha)"
        if ($f.sha -notmatch '^[0-9a-f]{64}$') { throw 'The update list is damaged.' }
        if ((Test-Path -LiteralPath $n) -and (Get-Sum $n) -eq $f.sha) { continue }
        for ($try = 1; ; $try++) {
            Write-Host "[$i of $($need.Count)] $($f.p)"
            & curl.exe -L --fail --retry 5 --retry-delay 2 -C - -# -o $z "$($new.base)$($f.sha).gz"
            $ok = $false
            try { $a = [IO.File]::OpenRead($z); $g = New-Object IO.Compression.GZipStream $a, ([IO.Compression.CompressionMode]::Decompress); $b = [IO.File]::Create($n); try { $g.CopyTo($b) } finally { $b.Dispose(); $g.Dispose(); $a.Dispose() }; $ok = (Get-Sum $n) -eq $f.sha } catch { }
            if (Test-Path -LiteralPath $z) { if ($ok -or $try -gt 1) { Remove-Item -LiteralPath $z -Force } }
            if ($ok) { break }; if ($try -ge 3) { throw 'A download did not arrive whole. Check your internet, then open the updater again.' }
        }
    }
    Write-Host 'Everything is here. Putting it in...'      # only now is the game itself touched, and every step can be undone
    foreach ($f in @($need) + @($old)) {
        $to = Get-Spot $f.p; $isNew = $need -contains $f; $keep = "$tmp\old\$($moved.Count)"
        if (Test-Path -LiteralPath $to) { Move-Item -LiteralPath $to -Destination $keep -Force; $moved += , @($keep, $to) }
        if ($isNew) { New-Item -ItemType Directory -Force (Split-Path -Parent $to) | Out-Null; Copy-Item -LiteralPath "$tmp\new\$($f.sha)" -Destination $to; $added += $to }
    }
    $moved = @(); $added = @(); Remove-Item -LiteralPath $tmp -Recurse -Force
    Write-Host ''; Write-Host "Updated to $($new.version)! Your save is untouched." -ForegroundColor Green; foreach ($q in $new.notes) { Write-Host " - $q" }
} catch {
    foreach ($q in $added) { Remove-Item -LiteralPath $q -Force -ErrorAction SilentlyContinue }
    foreach ($q in $moved) { Move-Item -LiteralPath $q[0] -Destination $q[1] -Force -ErrorAction SilentlyContinue }
    Write-Host ''; Write-Host "The update stopped: $($_.Exception.Message)" -ForegroundColor Yellow; Write-Host 'Your game is as it was before.'
}