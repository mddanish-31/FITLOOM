#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
ENGINE_PORT="${AVATAR_ENGINE_PORT:-8010}"
WEB_PORT="${PORT:-3000}"

ENV_NAME="${FITLOOM_CONDA_ENV:-}"
PYTHON_BIN=""
for cand in "${ENV_NAME}" "fitloom-avatar" "pare"; do
  [ -z "$cand" ] && continue
  for base in "${HOME}/miniconda3" "${HOME}/anaconda3"; do
    if [ -x "${base}/envs/${cand}/bin/python" ]; then
      PYTHON_BIN="${base}/envs/${cand}/bin/python"
      break 2
    fi
  done
done
if [ -z "${PYTHON_BIN}" ] && [ -x "${REPO_ROOT}/avatar-engine/.venv/bin/python" ]; then
  PYTHON_BIN="${REPO_ROOT}/avatar-engine/.venv/bin/python"
fi

if [ -z "${PYTHON_BIN}" ]; then
  echo "ERROR: avatar-engine environment not found. Run ./avatar-engine/scripts/setup_engine.sh first." >&2
  exit 1
fi

if [ ! -d "${REPO_ROOT}/frontend/node_modules" ]; then
  echo "[fitloom] Installing frontend dependencies..."
  (cd "${REPO_ROOT}/frontend" && npm ci)
fi

if [ ! -f "${REPO_ROOT}/frontend/.env.local" ] && [ -f "${REPO_ROOT}/frontend/.env.example" ]; then
  cp "${REPO_ROOT}/frontend/.env.example" "${REPO_ROOT}/frontend/.env.local"
  echo "[fitloom] Created frontend/.env.local from .env.example (set DATABASE_URL and BETTER_AUTH_SECRET)."
fi

cleanup() {
  if [ -n "${ENGINE_PID:-}" ] && kill -0 "${ENGINE_PID}" 2>/dev/null; then
    echo ""
    echo "[fitloom] Stopping avatar-engine (${ENGINE_PID})..."
    kill "${ENGINE_PID}" 2>/dev/null || true
    wait "${ENGINE_PID}" 2>/dev/null || true
  fi
}
trap cleanup EXIT INT TERM

(
  cd "${REPO_ROOT}/avatar-engine"
  if [ ! -f "${REPO_ROOT}/avatar-engine/PARE/data/pare/checkpoints/pare_w_3dpw_checkpoint.ckpt" ] && [ -d "${HOME}/FITLOOM-PRIVATE-AVATAR/PARE" ]; then
    export FITLOOM_PARE_DIR="${HOME}/FITLOOM-PRIVATE-AVATAR/PARE"
    export FITLOOM_MODEL_PATH="${HOME}/FITLOOM-PRIVATE-AVATAR/data/body_models_300"
    if [ -d "${HOME}/FITLOOM-PRIVATE-AVATAR/data" ] && [ ! -e "${FITLOOM_PARE_DIR}/data" ]; then
      ln -sfn "${HOME}/FITLOOM-PRIVATE-AVATAR/data" "${FITLOOM_PARE_DIR}/data"
    fi
  fi
  exec "${PYTHON_BIN}" -m uvicorn fitloom_avatar.api:app --host 127.0.0.1 --port "${ENGINE_PORT}"
) &
ENGINE_PID=$!

echo "[fitloom] Waiting for avatar-engine at http://127.0.0.1:${ENGINE_PORT}/health ..."
for _ in $(seq 1 60); do
  if ! kill -0 "${ENGINE_PID}" 2>/dev/null; then
    echo "ERROR: avatar-engine exited prematurely." >&2
    exit 1
  fi
  if curl -fsS "http://127.0.0.1:${ENGINE_PORT}/health" >/dev/null 2>&1; then
    echo "[fitloom] Avatar Engine ready."
    break
  fi
  sleep 2
done

cd "${REPO_ROOT}/frontend"
exec npx next dev -p "${WEB_PORT}"
