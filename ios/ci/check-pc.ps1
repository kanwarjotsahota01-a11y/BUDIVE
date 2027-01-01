# Starts BUDIVE-Phone.bat with the released Windows app and talks to it the way the iPhone does.
$ErrorActionPreference = 'Stop'
$work = Join-Path $env:RUNNER_TEMP 'pc'
New-Item -ItemType Directory $work | Out-Null
gh release download --repo $env:GITHUB_REPOSITORY --pattern BUDIVE-Portable-x64.zip --dir $work
Expand-Archive "$work/BUDIVE-Portable-x64.zip" "$work/app"
$env:BUDIVE_EXE = (Get-ChildItem "$work/app" -Recurse -Filter budive.exe | Select-Object -First 1).FullName
$log = "$work/window.txt"
$window = Start-Process cmd.exe -ArgumentList '/c', (Resolve-Path ./BUDIVE-Phone.bat) -PassThru -RedirectStandardOutput $log -RedirectStandardError "$work/err.txt"
function Send-Tool($name, $arguments, $token) {
    $body = @{ jsonrpc = '2.0'; id = 1; method = 'tools/call'; params = @{ name = $name; arguments = $arguments } } | ConvertTo-Json -Depth 6
    Invoke-WebRequest "http://127.0.0.1:8787/mcp" -Method Post -Body $body -ContentType application/json -Headers @{ Authorization = "Bearer $token" } -SkipHttpErrorCheck -TimeoutSec 60
}
try {
    $up = $false
    foreach ($i in 1..40) {
        try { Invoke-RestMethod http://127.0.0.1:8787/health -TimeoutSec 3 | Out-Null; $up = $true; break } catch { Start-Sleep 1 }
    }
    if (-not $up) { throw 'The PC server did not start' }
    $code = (Get-Content "$env:LOCALAPPDATA\BUDIVE-Phone\code.txt" -Raw).Trim()
    if ((Send-Tool desktop_status @{} 'WRONGWRONGWRONG2').StatusCode -ne 401) { throw 'A wrong code was accepted' }
    foreach ($call in @(@('desktop_status', @{}), @('desktop_act', @{ tool = 'open_app'; args = @{ app = 'notepad' } }), @('desktop_observe', @{ max_nodes = 30 }), @('desktop_stop', @{}))) {
        $reply = Send-Tool $call[0] $call[1] $code
        $result = ($reply.Content | ConvertFrom-Json).result
        Write-Host "$($call[0]): HTTP $($reply.StatusCode), error=$($result.isError)`n$($result.content[0].text)`n"
        if ($reply.StatusCode -ne 200) { throw "$($call[0]) failed" }
    }
} finally {
    (Get-Content $log -Raw) -replace '[A-Z2-9]{4}(-[A-Z2-9]{4}){3}', '[code]'
    Get-Content "$work/err.txt" -ErrorAction SilentlyContinue
    taskkill /T /F /PID $window.Id 2>&1 | Out-Null
}
exit 0
