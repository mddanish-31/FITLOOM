param(
    [string]$EnvName = "",
    [int]$EnginePort = 8010,
    [int]$WebPort = 3000,
    [switch]$SkipEngine
)

$ErrorActionPreference = "Stop"
$RepoRoot = Split-Path -Parent $PSScriptRoot
$FrontendDir = Join-Path $RepoRoot "frontend"

function Convert-ToWslPath([string]$WinPath) {
    $resolved = (Resolve-Path $WinPath).Path
    $drive = $resolved.Substring(0, 1).ToLowerInvariant()
    $rest = $resolved.Substring(2).Replace('\', '/')
    return "/mnt/$drive$rest"
}

$envLocal = Join-Path $FrontendDir ".env.local"
$envExample = Join-Path $FrontendDir ".env.example"
if ((-not (Test-Path $envLocal)) -and (Test-Path $envExample)) {
    Copy-Item $envExample $envLocal
    Write-Host "[fitloom] Created frontend\.env.local from .env.example. Make sure DATABASE_URL and BETTER_AUTH_SECRET are set." -ForegroundColor Yellow
}

if (-not (Test-Path (Join-Path $FrontendDir "node_modules"))) {
    throw "frontend\node_modules is missing. Run .\scripts\setup.ps1 first."
}

$wslProcess = $null
try {
    if (-not $SkipEngine) {
        $wslRepo = Convert-ToWslPath $RepoRoot
        $envArg = if ($EnvName) { $EnvName } else { "" }

        $bashCmd = @"
set -euo pipefail
REPO='$wslRepo'
ENV_REQ='$envArg'

cd "`$REPO/avatar-engine"

# Pick Conda env (requested -> fitloom-avatar -> pare) or local venv
PYTHON_BIN=""
for cand in "`$ENV_REQ" "fitloom-avatar" "pare"; do
  [ -z "`$cand" ] && continue
  for base in "`$HOME/miniconda3" "`$HOME/anaconda3"; do
    if [ -x "`$base/envs/`$cand/bin/python" ]; then
      PYTHON_BIN="`$base/envs/`$cand/bin/python"
      break 2
    fi
  done
done
if [ -z "`$PYTHON_BIN" ] && [ -x "`$REPO/avatar-engine/.venv/bin/python" ]; then
  PYTHON_BIN="`$REPO/avatar-engine/.venv/bin/python"
fi
if [ -z "`$PYTHON_BIN" ]; then
  echo "ERROR: No avatar-engine Python environment found. Run ./scripts/setup.ps1 first." >&2
  exit 1
fi

# Fallback to ~/FITLOOM-PRIVATE-AVATAR weights if local avatar-engine weights are not installed yet
if [ ! -f "`$REPO/avatar-engine/PARE/data/pare/checkpoints/pare_w_3dpw_checkpoint.ckpt" ] && [ -d "`$HOME/FITLOOM-PRIVATE-AVATAR/PARE" ]; then
  export FITLOOM_PARE_DIR="`$HOME/FITLOOM-PRIVATE-AVATAR/PARE"
  export FITLOOM_MODEL_PATH="`$HOME/FITLOOM-PRIVATE-AVATAR/data/body_models_300"
  if [ -d "`$HOME/FITLOOM-PRIVATE-AVATAR/data" ] && [ ! -e "`$FITLOOM_PARE_DIR/data" ]; then
    ln -sfn "`$HOME/FITLOOM-PRIVATE-AVATAR/data" "`$FITLOOM_PARE_DIR/data"
  fi
fi

exec "`$PYTHON_BIN" -m uvicorn fitloom_avatar.api:app --host 127.0.0.1 --port $EnginePort
"@ -replace "`r`n", "`n"

        Write-Host "[fitloom] Starting 3D Avatar Engine (WSL) on http://127.0.0.1:$EnginePort ..." -ForegroundColor Cyan
        $encoded = [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($bashCmd))
        $wslProcess = Start-Process -FilePath "wsl.exe" -ArgumentList @("-e", "bash", "-lc", "echo $encoded | base64 -d | bash -s") -PassThru -NoNewWindow

        $healthUrl = "http://127.0.0.1:$EnginePort/health"
        $ready = $false
        for ($i = 0; $i -lt 60; $i++) {
            if ($wslProcess.HasExited) {
                throw "avatar-engine exited early with code $($wslProcess.ExitCode)."
            }
            try {
                $resp = Invoke-RestMethod -Uri $healthUrl -TimeoutSec 2 -ErrorAction Stop
                if ($resp.status -eq "ok") {
                    $ready = $true
                    break
                }
            } catch {
                Start-Sleep -Seconds 2
            }
        }
        if ($ready) {
            Write-Host "[fitloom] Avatar Engine ready at $healthUrl" -ForegroundColor Green
        } else {
            Write-Host "[fitloom] Avatar Engine still warming up; continuing to start Next.js frontend..." -ForegroundColor Yellow
        }
    }

    Write-Host "[fitloom] Starting Next.js frontend on http://localhost:$WebPort ..." -ForegroundColor Cyan
    Push-Location $FrontendDir
    try {
        npx next dev -p $WebPort
    } finally {
        Pop-Location
    }
} finally {
    if ($null -ne $wslProcess -and -not $wslProcess.HasExited) {
        Write-Host "[fitloom] Stopping Avatar Engine..." -ForegroundColor DarkGray
        try {
            wsl -e bash -lc "pkill -f 'fitloom_avatar.api:app' 2>/dev/null || true" | Out-Null
            Stop-Process -Id $wslProcess.Id -Force -ErrorAction SilentlyContinue
        } catch {
        }
    }
}
