#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENGINE_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

PARE_COMMIT="f848b2f8dbf00a594ab0acc1b7795f9fad1c4b35"
ENV_NAME="${FITLOOM_CONDA_ENV:-fitloom-avatar}"
SMPL_PATH=""
MODE="auto" # auto | cuda | cpu
SKIP_DOWNLOAD=0

while [ "$#" -gt 0 ]; do
  case "$1" in
    --env)
      ENV_NAME="$2"
      shift 2
      ;;
    --smpl-path)
      SMPL_PATH="$2"
      shift 2
      ;;
    --cpu)
      MODE="cpu"
      shift
      ;;
    --cuda)
      MODE="cuda"
      shift
      ;;
    --skip-download)
      SKIP_DOWNLOAD=1
      shift
      ;;
    -h|--help)
      echo "Usage: $(basename "$0") [--env NAME] [--smpl-path ZIP_OR_DIR] [--cuda|--cpu] [--skip-download]"
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      exit 2
      ;;
  esac
done

echo "[fitloom] Setting up avatar-engine in ${ENGINE_DIR}"

# 1. Clone and patch mkocabas/PARE at pinned commit
if [ ! -d "${ENGINE_DIR}/PARE/.git" ]; then
  if [ -d "${ENGINE_DIR}/PARE" ] && [ -n "$(ls -A "${ENGINE_DIR}/PARE" 2>/dev/null)" ]; then
    # Preserve pre-downloaded PARE/data if present
    TMP_PARE_DATA=""
    if [ -d "${ENGINE_DIR}/PARE/data" ]; then
      TMP_PARE_DATA="$(mktemp -d)"
      mv "${ENGINE_DIR}/PARE/data" "${TMP_PARE_DATA}/data"
    fi
    rm -rf "${ENGINE_DIR}/PARE"
    git clone https://github.com/mkocabas/PARE.git "${ENGINE_DIR}/PARE"
    if [ -n "${TMP_PARE_DATA}" ]; then
      rm -rf "${ENGINE_DIR}/PARE/data"
      mv "${TMP_PARE_DATA}/data" "${ENGINE_DIR}/PARE/data"
      rmdir "${TMP_PARE_DATA}"
    fi
  else
    git clone https://github.com/mkocabas/PARE.git "${ENGINE_DIR}/PARE"
  fi
fi

git -C "${ENGINE_DIR}/PARE" fetch --depth 1 origin "${PARE_COMMIT}" 2>/dev/null || true
git -C "${ENGINE_DIR}/PARE" checkout "${PARE_COMMIT}"

# Patch torchvision.models.utils import for torch 1.12+ compatibility (idempotent)
for f in \
  "${ENGINE_DIR}/PARE/pare/models/backbone/mobilenet.py" \
  "${ENGINE_DIR}/PARE/pare/models/backbone/resnet.py"; do
  if [ -f "$f" ] && grep -q "from torchvision.models.utils import load_state_dict_from_url" "$f"; then
    sed -i 's/from torchvision.models.utils import load_state_dict_from_url/from torch.hub import load_state_dict_from_url/' "$f"
    echo "[fitloom] Patched $(basename "$f") for torch.hub compatibility"
  fi
done

# 2. Pick CUDA or CPU wheel index
if [ "${MODE}" = "auto" ]; then
  if command -v nvidia-smi >/dev/null 2>&1 && nvidia-smi >/dev/null 2>&1; then
    MODE="cuda"
  else
    MODE="cpu"
  fi
fi

if [ "${MODE}" = "cuda" ]; then
  TORCH_INDEX_URL="https://download.pytorch.org/whl/cu116"
  TORCH_SPEC="torch==1.12.1+cu116 torchvision==0.13.1+cu116"
else
  TORCH_INDEX_URL="https://download.pytorch.org/whl/cpu"
  TORCH_SPEC="torch==1.12.1+cpu torchvision==0.13.1+cpu"
fi
echo "[fitloom] Using PyTorch mode: ${MODE} (${TORCH_INDEX_URL})"

# 3. Locate Conda or Python 3.8
CONDA_BIN=""
for c in \
  "$(command -v conda 2>/dev/null || true)" \
  "${HOME}/miniconda3/bin/conda" \
  "${HOME}/anaconda3/bin/conda"; do
  if [ -n "$c" ] && [ -x "$c" ]; then
    CONDA_BIN="$c"
    break
  fi
done

PYTHON_BIN=""
if [ -n "${CONDA_BIN}" ]; then
  CONDA_BASE="$("${CONDA_BIN}" info --base)"
  # shellcheck disable=SC1091
  source "${CONDA_BASE}/etc/profile.d/conda.sh"
  if ! "${CONDA_BIN}" env list | awk '{print $1}' | grep -qx "${ENV_NAME}"; then
    echo "[fitloom] Creating conda env '${ENV_NAME}' (python=3.8.20)..."
    "${CONDA_BIN}" create -y -n "${ENV_NAME}" python=3.8.20 pip setuptools=59.8.0 wheel
  else
    echo "[fitloom] Reusing existing conda env '${ENV_NAME}'"
  fi
  conda activate "${ENV_NAME}"
  PYTHON_BIN="$(command -v python)"
else
  VENV_DIR="${ENGINE_DIR}/.venv"
  if [ ! -x "${VENV_DIR}/bin/python" ]; then
    if ! command -v python3.8 >/dev/null 2>&1; then
      echo "ERROR: Neither conda nor python3.8 found. Install Miniconda or Python 3.8 first." >&2
      exit 1
    fi
    python3.8 -m venv "${VENV_DIR}"
  fi
  # shellcheck disable=SC1091
  source "${VENV_DIR}/bin/activate"
  PYTHON_BIN="${VENV_DIR}/bin/python"
fi

echo "[fitloom] Installing Python dependencies into ${PYTHON_BIN}..."
"${PYTHON_BIN}" -m pip install --upgrade "pip<25" "setuptools==59.8.0" wheel
"${PYTHON_BIN}" -m pip install ${TORCH_SPEC} --extra-index-url "${TORCH_INDEX_URL}"
"${PYTHON_BIN}" -m pip install "numpy==1.20.3"
"${PYTHON_BIN}" -m pip install --no-build-isolation "chumpy==0.70"
"${PYTHON_BIN}" -m pip install -r "${ENGINE_DIR}/requirements-pare.txt"
"${PYTHON_BIN}" -m pip install --no-deps -e "${ENGINE_DIR}/PARE"

# 4. Download PARE + YOLOv3 weights from GitHub Release
if [ "${SKIP_DOWNLOAD}" -eq 0 ]; then
  "${SCRIPT_DIR}/download_models.sh"
fi

# 5. Install local SMPL models if provided or found in Downloads
if [ -n "${SMPL_PATH}" ]; then
  "${SCRIPT_DIR}/install_smpl.sh" "${SMPL_PATH}"
else
  "${SCRIPT_DIR}/install_smpl.sh" || true
fi

echo "[fitloom] avatar-engine setup complete."
