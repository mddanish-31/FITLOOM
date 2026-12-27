#!/usr/bin/env bash
set -euo pipefail

APP_DIR="/app"
TORCH_MODELS_DIR="${TORCH_HOME:-/home/appuser/.torch}/models"

if [ "${AUTO_DOWNLOAD_MODELS:-1}" = "1" ]; then
  if [ ! -f "${APP_DIR}/PARE/data/pare/checkpoints/pare_w_3dpw_checkpoint.ckpt" ] || [ ! -f "${TORCH_MODELS_DIR}/yolov3.weights" ]; then
    /app/scripts/download_models.sh || true
  fi
fi

# Bridge mounted 300-shape SMPL files into PARE/data/body_models/smpl when PARE/data is a named volume
mkdir -p "${APP_DIR}/PARE/data/body_models/smpl"
for name in SMPL_FEMALE.pkl SMPL_MALE.pkl SMPL_NEUTRAL.pkl; do
  src="${APP_DIR}/data/body_models_300/smpl/${name}"
  dst="${APP_DIR}/PARE/data/body_models/smpl/${name}"
  if [ -f "$src" ] && [ ! -e "$dst" ]; then
    ln -sfn "$src" "$dst" 2>/dev/null || cp -f "$src" "$dst"
  fi
done

missing_smpl=0
for f in \
  "${APP_DIR}/data/body_models_300/smpl/SMPL_FEMALE.pkl" \
  "${APP_DIR}/data/body_models_300/smpl/SMPL_MALE.pkl" \
  "${APP_DIR}/data/body_models_300/smpl/SMPL_NEUTRAL.pkl" \
  "${APP_DIR}/PARE/data/body_models/smpl/SMPL_NEUTRAL.pkl"; do
  if [ ! -f "$f" ]; then
    missing_smpl=1
  fi
done

if [ "$missing_smpl" -eq 1 ]; then
  echo "==================================================================" >&2
  echo "WARNING: Licensed SMPL body models (.pkl) were not found." >&2
  echo "Run ./avatar-engine/scripts/install_smpl.sh <SMPL_python_v.1.1.0.zip>" >&2
  echo "so ./avatar-engine/data/body_models_300/smpl/ contains:" >&2
  echo "  SMPL_FEMALE.pkl, SMPL_MALE.pkl, SMPL_NEUTRAL.pkl" >&2
  echo "==================================================================" >&2
fi

exec uvicorn fitloom_avatar.api:app --host 0.0.0.0 --port 8010
