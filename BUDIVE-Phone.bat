@echo off
setlocal
title BUDIVE Phone
set "BUDIVE_SELF=%~f0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "$t=[IO.File]::ReadAllText($env:BUDIVE_SELF); iex $t.Substring($t.LastIndexOf('#PS'+'1#')+5)"
if errorlevel 1 pause
exit /b

#PS1#
# Lets the BUDIVE iPhone app control this PC while this window stays open.
$ErrorActionPreference = 'Stop'
$port = 8787
try {
    $here = Split-Path $env:BUDIVE_SELF
    $exe = @($env:BUDIVE_EXE, "$env:LOCALAPPDATA\Programs\BUDIVE\budive.exe", "$here\budive.exe") |
        Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1
    if (-not $exe) { throw 'BUDIVE is not installed on this PC. Install it first, or put this file next to budive.exe.' }
    if (Get-NetTCPConnection -State Listen -LocalPort $port -ErrorAction SilentlyContinue) {
        throw "BUDIVE Phone is already running, or another app is using port $port. Close it and try again."
    }

    # The code is made once and kept in your own Windows profile. Delete the file to get a new code.
    $folder = "$env:LOCALAPPDATA\BUDIVE-Phone"
    $file = "$folder\code.txt"
    $code = if (Test-Path $file) { ([IO.File]::ReadAllText($file)).Trim() } else { '' }
    if ($code -notmatch '^[A-Z2-9]{16}$') {
        $letters = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'
        $bytes = New-Object byte[] 16
        $random = [Security.Cryptography.RandomNumberGenerator]::Create()
        $random.GetBytes($bytes)
        $code = -join ($bytes | ForEach-Object { $letters[$_ -band 31] })
        New-Item -ItemType Directory -Force $folder | Out-Null
        [IO.File]::WriteAllText($file, $code)
    }

    $home4 = @(Get-NetIPConfiguration | Where-Object { $_.IPv4DefaultGateway -and $_.NetAdapter.Status -eq 'Up' } |
        ForEach-Object { $_.IPv4Address.IPAddress })
    $tail = @(Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object {
        $p = $_.IPAddress.Split('.'); $p[0] -eq '100' -and [int]$p[1] -ge 64 -and [int]$p[1] -le 127
    } | ForEach-Object { $_.IPAddress })

    Write-Host ''
    Write-Host '  BUDIVE PHONE' -ForegroundColor Cyan
    Write-Host '  On your iPhone: BUDIVE > Settings > My PC'
    Write-Host ''
    foreach ($ip in $home4) { Write-Host "  PC address     $ip" -ForegroundColor Green }
    foreach ($ip in $tail) { Write-Host "  Tailscale      $ip   (works away from home)" -ForegroundColor Green }
    Write-Host "  Pairing code   $($code -replace '(.{4})(?=.)', '$1-')" -ForegroundColor Green
    Write-Host ''
    Write-Host '  Anyone with this code on your network can control this PC. Keep it private.' -ForegroundColor Yellow
    Write-Host '  Use this only on Wi-Fi you trust. If Windows asks about the firewall, choose Allow.'
    Write-Host '  Keep this window open. Close it to turn phone control off.'
    Write-Host ''

    $env:BUDIVE_MCP_TOKEN = $code
    $env:BUDIVE_MCP_ALLOW_NON_LOOPBACK = '1'
    $server = Start-Process -FilePath $exe -ArgumentList 'mcp', '--http', "0.0.0.0:$port" -NoNewWindow -PassThru
    try { $server.WaitForExit() } finally { if (-not $server.HasExited) { $server.Kill() } }
    throw 'BUDIVE stopped. Update BUDIVE to the newest version, then run this file again.'
} catch {
    Write-Host "  $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
