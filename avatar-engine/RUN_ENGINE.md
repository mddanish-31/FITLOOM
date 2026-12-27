# FITLOOM Avatar Engine

The FITLOOM Avatar Engine is an end-to-end 3D body estimation, parametric anthropometric avatar generator, and virtual try-on sizing engine based on PARE and SMPL.

---

## 1. One-Command Environment Setup (Recommended)

### Option A: Windows + WSL Ubuntu (Dev Mode)
From the repository root in PowerShell:
```powershell
.\scripts\setup.ps1
```
This installs `frontend/` Node dependencies, clones & patches `mkocabas/PARE`, creates the `fitloom-avatar` Python 3.8 Conda environment (`requirements-pare.txt`), downloads the non-SMPL PARE + YOLOv3 release assets from GitHub (`avatar-weights-v1`), and auto-detects `SMPL_python_v.1.1.0.zip` in your `Downloads` folder if present.

Then launch both services together (`http://127.0.0.1:8010` + `http://localhost:3000`):
```powershell
.\scripts\dev.ps1
```

### Option B: Linux / WSL Directly
```bash
# 1. Setup Python 3.8 env, clone/patch PARE, and download PARE + YOLOv3 weights
./avatar-engine/scripts/setup_engine.sh

# 2. Install your licensed SMPL (.pkl) body models once from https://smpl.is.tue.mpg.de/
./avatar-engine/scripts/install_smpl.sh /path/to/SMPL_python_v.1.1.0.zip

# 3. Start both avatar-engine (port 8010) and frontend (port 3000)
./scripts/dev.sh
```

### Option C: Docker Compose
After placing your local SMPL `.pkl` files (`SMPL_FEMALE.pkl`, `SMPL_MALE.pkl`, `SMPL_NEUTRAL.pkl`) via `./avatar-engine/scripts/install_smpl.sh`:
```bash
# CPU / standard Docker host
docker compose up --build

# NVIDIA GPU host (requires nvidia-container-toolkit)
docker compose -f compose.yaml -f compose.gpu.yaml up --build
```
The `avatar-engine` container automatically downloads `pare-w-3dpw-assets.tar.gz` and `yolov3.weights` from GitHub Releases (`avatar-weights-v1`) on first boot into persistent Docker volumes.

---

## 2. Manual Quickstart (`avatar-engine` standalone)

Run the FastAPI service using Uvicorn (within your `fitloom-avatar` or `pare` Conda environment):

```bash
cd avatar-engine
uvicorn fitloom_avatar.api:app --host 127.0.0.1 --port 8010
```

Verify service readiness:
```bash
curl http://127.0.0.1:8010/health
```

---

## 3. Model Weights Breakdown (GitHub Release vs. Local SMPL)

Because model files exceed GitHub's 100 MB commit limit and SMPL `.pkl` files are license-restricted:

### A. PARE & YOLOv3 Weights (Hosted on GitHub Release `avatar-weights-v1`)
Downloaded automatically by `avatar-engine/scripts/download_models.sh`:
- `PARE/data/pare/checkpoints/pare_w_3dpw_checkpoint.ckpt` & `pare_w_3dpw_config.yaml`
- `PARE/data/J_regressor_extra.npy`, `J_regressor_h36m.npy`, `smpl_mean_params.npz`, `smpl_partSegmentation_mapping.pkl`
- `~/.torch/models/yolov3.weights`

### B. SMPL 300-Shape Body Models (Installed Locally, Not on Public GitHub)
Download `SMPL_python_v.1.1.0.zip` from [smpl.is.tue.mpg.de](https://smpl.is.tue.mpg.de/) and run:
```bash
./avatar-engine/scripts/install_smpl.sh /path/to/SMPL_python_v.1.1.0.zip
```
This populates both:
- `avatar-engine/data/body_models_300/smpl/SMPL_{FEMALE,MALE,NEUTRAL}.pkl`
- `avatar-engine/PARE/data/body_models/smpl/SMPL_{FEMALE,MALE,NEUTRAL}.pkl`

---

## 4. Configuration & Environment Variables

All filesystem paths and service security settings are configurable via environment variables in `fitloom_avatar/config.py`:

| Variable | Default Value | Description |
| :--- | :--- | :--- |
| `FITLOOM_PARE_DIR` | `<avatar-engine>/PARE` | Root directory of the patched PARE repository. |
| `FITLOOM_MODEL_PATH` | `<avatar-engine>/data/body_models_300` | Directory containing `smpl/SMPL_*.pkl` 300-shape model definitions. |
| `FITLOOM_AVATARS_DIR` | `<avatar-engine>/outputs/api_avatars` | Directory where generated avatar bundles are stored. |
| `AVATAR_SERVICE_TOKEN` | *None* (optional) | Shared secret bearer token. When set, all HTTP endpoints except `/health` and `OPTIONS` require `Authorization: Bearer <token>`. |
| `FITLOOM_REQUIRE_TOKEN` | `0` | Set to `1` in deployed environments to fail closed if `AVATAR_SERVICE_TOKEN` is empty. |
| `ALLOWED_ORIGINS` | `http://localhost:3000` | Comma-separated list of allowed CORS origins. |

---

## 5. API Endpoints Overview

> **Note:** `/demo` needs no token set when unauthenticated locally.

- `GET /health` - Service status and model readiness (unauthenticated, CORS enabled).
- `POST /avatars/from-images` - Upload front (and optional side) photos to reconstruct 3D mesh and body measurements.
- `POST /avatars/preset` - Instantly instantiate canonical parametric body profile by gender/height/measurements.
- `GET /avatars/{avatar_id}/apose.glb` - Download 3D A-pose mesh asset (hardened against path traversal).
- `GET /avatars/{avatar_id}/tpose.glb` - Download 3D T-pose mesh asset.
- `GET /avatars/{avatar_id}/measurements.json` - Retrieve extracted anthropometric measurements.
- `POST /avatars/{avatar_id}/customize` - Recalibrate shape parameters to match centimeter measurements.
- `POST /avatars/{avatar_id}/sizing` - Compute 0-100 garment size scores from avatar measurements.
- `POST /avatars/{avatar_id}/dress` - Generate 3D garment mesh on avatar for virtual try-on.
