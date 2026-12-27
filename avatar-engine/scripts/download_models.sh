#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENGINE_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

RELEASE_TAG="${FITLOOM_WEIGHTS_RELEASE_TAG:-avatar-weights-v1}"
REPO_SLUG="${FITLOOM_GITHUB_REPO:-mddanish-31/FITLOOM}"
BASE_URL="${FITLOOM_WEIGHTS_BASE_URL:-https://github.com/${REPO_SLUG}/releases/download/${RELEASE_TAG}}"
TORCH_MODELS_DIR="${TORCH_HOME:-$HOME/.torch}/models"
FORCE=0
REQUIRE_SMPL=0

for arg in "$@"; do
  case "$arg" in
    --force) FORCE=1 ;;
    --require-smpl) REQUIRE_SMPL=1 ;;
    -h|--help)
      echo "Usage: $(basename "$0") [--force] [--require-smpl]"
      exit 0
      ;;
    *)
      echo "Unknown option: $arg" >&2
      exit 2
      ;;
  esac
done

need_pare=0
if [ "$FORCE" -eq 1 ] || [ ! -f "${ENGINE_DIR}/PARE/data/pare/checkpoints/pare_w_3dpw_checkpoint.ckpt" ] || [ ! -f "${ENGINE_DIR}/PARE/data/J_regressor_extra.npy" ]; then
  need_pare=1
fi

need_yolo=0
if [ "$FORCE" -eq 1 ] || [ ! -f "${TORCH_MODELS_DIR}/yolov3.weights" ]; then
  need_yolo=1
fi

download_file() {
  local name="$1"
  local dest="$2"
  local url="${BASE_URL}/${name}"
  echo "[fitloom] Downloading ${name} from ${url} ..."
  curl -fL --retry 3 --retry-delay 2 -o "${dest}" "${url}"
}

if [ "$need_pare" -eq 1 ] || [ "$need_yolo" -eq 1 ]; then
  TMP_DIR="$(mktemp -d)"
  trap 'rm -rf "${TMP_DIR}"' EXIT

  download_file "SHA256SUMS.txt" "${TMP_DIR}/SHA256SUMS.txt"

  if [ "$need_pare" -eq 1 ]; then
    download_file "pare-w-3dpw-assets.tar.gz" "${TMP_DIR}/pare-w-3dpw-assets.tar.gz"
    (cd "${TMP_DIR}" && grep "pare-w-3dpw-assets.tar.gz" SHA256SUMS.txt | sha256sum -c -)
    mkdir -p "${ENGINE_DIR}"
    tar --no-same-owner --no-overwrite-dir -xzf "${TMP_DIR}/pare-w-3dpw-assets.tar.gz" -C "${ENGINE_DIR}"
    echo "[fitloom] Extracted PARE assets into ${ENGINE_DIR}/PARE/data"
  fi

  if [ "$need_yolo" -eq 1 ]; then
    download_file "yolov3.weights" "${TMP_DIR}/yolov3.weights"
    (cd "${TMP_DIR}" && grep "yolov3.weights" SHA256SUMS.txt | sha256sum -c -)
    mkdir -p "${TORCH_MODELS_DIR}"
    mv "${TMP_DIR}/yolov3.weights" "${TORCH_MODELS_DIR}/yolov3.weights"
    echo "[fitloom] Installed yolov3.weights into ${TORCH_MODELS_DIR}/yolov3.weights"
  fi
else
  echo "[fitloom] PARE assets and yolov3.weights already present (pass --force to re-download)."
fi

SMPL_300_DIR="${ENGINE_DIR}/data/body_models_300/smpl"
SMPL_PARE_DIR="${ENGINE_DIR}/PARE/data/body_models/smpl"
missing_smpl=0
for f in \
  "${SMPL_300_DIR}/SMPL_FEMALE.pkl" \
  "${SMPL_300_DIR}/SMPL_MALE.pkl" \
  "${SMPL_300_DIR}/SMPL_NEUTRAL.pkl" \
  "${SMPL_PARE_DIR}/SMPL_NEUTRAL.pkl"; do
  if [ ! -f "$f" ]; then
    missing_smpl=1
  fi
done

if [ "$missing_smpl" -eq 1 ]; then
  echo ""
  echo "[fitloom] NOTE: Licensed SMPL body models (.pkl) are not downloaded from GitHub."
  echo "          Install your local SMPL v1.1.0 zip or model directory with:"
  echo "            ${SCRIPT_DIR}/install_smpl.sh /path/to/SMPL_python_v.1.1.0.zip"
  if [ "$REQUIRE_SMPL" -eq 1 ]; then
    exit 1
  fi
else
  echo "[fitloom] All SMPL body models verified."
fi
