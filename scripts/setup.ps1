param(
    [string]$EnvName = "fitloom-avatar",
    [string]$SmplPath = "",
    [switch]$Cpu,
    [switch]$SkipDownload
)

$ErrorActionPreference = "Stop"
$RepoRoot = Split-Path -Parent $PSScriptRoot
$FrontendDir = Join-Path $RepoRoot "frontend"

Write-Host "[fitloom] Setting up frontend workspace..." -ForegroundColor Cyan
$envExample = Join-Path $FrontendDir ".env.example"
$envLocal = Join-Path $FrontendDir ".env.local"
if ((-not (Test-Path $envLocal)) -and (Test-Path $envExample)) {
    Copy-Item $envExample $envLocal
    Write-Host "[fitloom] Created frontend\.env.local from .env.example (fill DATABASE_URL and BETTER_AUTH_SECRET before running)." -ForegroundColor Yellow
}

if (-not (Get-Command npm -ErrorAction SilentlyContinue)) {
    throw "npm is required on Windows PATH. Install Node.js 20+ first."
}

Push-Location $FrontendDir
try {
    if (-not (Test-Path (Join-Path $FrontendDir "node_modules"))) {
        Write-Host "[fitloom] Installing frontend npm dependencies..." -ForegroundColor Cyan
        npm ci
        if ($LASTEXITCODE -ne 0) { throw "npm ci failed with exit code $LASTEXITCODE" }
    } else {
        Write-Host "[fitloom] frontend\node_modules already present." -ForegroundColor DarkGray
    }
} finally {
    Pop-Location
}

if (-not (Get-Command wsl -ErrorAction SilentlyContinue)) {
    throw "WSL (Ubuntu) is required to run avatar-engine setup on Windows."
}

function Convert-ToWslPath([string]$WinPath) {
    $resolved = (Resolve-Path $WinPath).Path
    $drive = $resolved.Substring(0, 1).ToLowerInvariant()
    $rest = $resolved.Substring(2).Replace('\', '/')
    return "/mnt/$drive$rest"
}

$wslRepo = Convert-ToWslPath $RepoRoot
$argsList = @("--env", $EnvName)
if ($Cpu) { $argsList += "--cpu" }
if ($SkipDownload) { $argsList += "--skip-download" }

if (-not $SmplPath) {
    $defaultZip = Join-Path $env:USERPROFILE "Downloads\SMPL_python_v.1.1.0.zip"
    if (Test-Path $defaultZip) {
        $SmplPath = $defaultZip
    }
}
if ($SmplPath -and (Test-Path $SmplPath)) {
    $wslSmpl = Convert-ToWslPath $SmplPath
    $argsList += @("--smpl-path", $wslSmpl)
}

$escapedArgs = ($argsList | ForEach-Object { "'" + ($_ -replace "'", "'\''") + "'" }) -join " "
Write-Host "[fitloom] Running WSL avatar-engine setup..." -ForegroundColor Cyan
wsl -e bash -lc "bash '$wslRepo/avatar-engine/scripts/setup_engine.sh' $escapedArgs"
if ($LASTEXITCODE -ne 0) {
    throw "avatar-engine setup failed with exit code $LASTEXITCODE"
}

Write-Host "[fitloom] Setup complete! Start the full stack anytime with: .\scripts\dev.ps1" -ForegroundColor Green
