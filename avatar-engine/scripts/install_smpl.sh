#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENGINE_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

SOURCE_PATH="${1:-}"

if [ -z "${SOURCE_PATH}" ]; then
  for candidate in \
    "${HOME}/Downloads/SMPL_python_v.1.1.0.zip" \
    /mnt/c/Users/*/Downloads/SMPL_python_v.1.1.0.zip \
    "${ENGINE_DIR}/data/body_models_300/smpl" \
    "${HOME}/FITLOOM-PRIVATE-AVATAR/data/body_models/smpl"; do
    if [ -e "$candidate" ]; then
      SOURCE_PATH="$candidate"
      break
    fi
  done
fi

if [ -z "${SOURCE_PATH}" ] || [ ! -e "${SOURCE_PATH}" ]; then
  echo "Usage: $(basename "$0") </path/to/SMPL_python_v.1.1.0.zip | /path/to/smpl_dir>" >&2
  echo "Download SMPL for Python Users (v1.1.0) from https://smpl.is.tue.mpg.de/ and re-run." >&2
  exit 1
fi

SMPL_300_DIR="${ENGINE_DIR}/data/body_models_300/smpl"
SMPL_PARE_DIR="${ENGINE_DIR}/PARE/data/body_models/smpl"
mkdir -p "${SMPL_300_DIR}" "${SMPL_PARE_DIR}"

TMP_DIR=""
cleanup() {
  if [ -n "${TMP_DIR}" ] && [ -d "${TMP_DIR}" ]; then
    rm -rf "${TMP_DIR}"
  fi
}
trap cleanup EXIT

SEARCH_DIR="${SOURCE_PATH}"
if [ -f "${SOURCE_PATH}" ]; then
  TMP_DIR="$(mktemp -d)"
  python3 -c 'import sys, zipfile; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])' "${SOURCE_PATH}" "${TMP_DIR}"
  SEARCH_DIR="${TMP_DIR}"
fi

install_gender() {
  local target_name="$1"
  shift
  local found=""
  for pattern in "$@"; do
    found="$(find "${SEARCH_DIR}" -type f -name "${pattern}" | head -n 1 || true)"
    if [ -n "${found}" ]; then
      break
    fi
  done

  if [ -z "${found}" ]; then
    echo "ERROR: Could not find ${target_name} ($*) inside ${SOURCE_PATH}" >&2
    exit 1
  fi

  cp -f "${found}" "${SMPL_300_DIR}/${target_name}"
  ln -sfn "${SMPL_300_DIR}/${target_name}" "${SMPL_PARE_DIR}/${target_name}" 2>/dev/null || \
    cp -f "${found}" "${SMPL_PARE_DIR}/${target_name}"
  echo "[fitloom] Installed ${target_name}"
}

install_gender "SMPL_FEMALE.pkl" "basicmodel_f_lbs_10_207_0_v1.1.0.pkl" "SMPL_FEMALE.pkl"
install_gender "SMPL_MALE.pkl" "basicmodel_m_lbs_10_207_0_v1.1.0.pkl" "SMPL_MALE.pkl"
install_gender "SMPL_NEUTRAL.pkl" "basicmodel_neutral_lbs_10_207_0_v1.1.0.pkl" "SMPL_NEUTRAL.pkl"

echo "[fitloom] SMPL models ready in:"
echo "  - ${SMPL_300_DIR}"
echo "  - ${SMPL_PARE_DIR}"
