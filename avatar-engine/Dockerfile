# syntax=docker/dockerfile:1

ARG PYTHON_VERSION=3.8.20
FROM python:${PYTHON_VERSION}-slim-bookworm AS builder

ARG TORCH_INDEX_URL=https://download.pytorch.org/whl/cu116
ARG TORCH_VERSION=1.12.1+cu116
ARG TORCHVISION_VERSION=0.13.1+cu116
ARG PARE_COMMIT=f848b2f8dbf00a594ab0acc1b7795f9fad1c4b35

WORKDIR /build

RUN --mount=type=cache,target=/var/cache/apt,sharing=locked \
    --mount=type=cache,target=/var/lib/apt,sharing=locked \
    apt-get update && apt-get install -y --no-install-recommends \
      git \
      build-essential \
      libturbojpeg0-dev

RUN python -m venv /opt/venv
ENV PATH="/opt/venv/bin:$PATH"

RUN --mount=type=cache,target=/root/.cache/pip \
    pip install --upgrade "pip<25" "setuptools==59.8.0" wheel && \
    pip install \
      "torch==${TORCH_VERSION}" \
      "torchvision==${TORCHVISION_VERSION}" \
      --extra-index-url "${TORCH_INDEX_URL}" && \
    pip install "numpy==1.20.3" && \
    pip install --no-build-isolation "chumpy==0.70"

RUN --mount=type=bind,source=requirements-pare.txt,target=/build/requirements-pare.txt \
    --mount=type=cache,target=/root/.cache/pip \
    pip install -r /build/requirements-pare.txt

RUN git clone https://github.com/mkocabas/PARE.git /build/PARE && \
    git -C /build/PARE checkout "${PARE_COMMIT}" && \
    sed -i 's/from torchvision.models.utils import load_state_dict_from_url/from torch.hub import load_state_dict_from_url/' \
      /build/PARE/pare/models/backbone/mobilenet.py \
      /build/PARE/pare/models/backbone/resnet.py && \
    rm -rf /build/PARE/.git && \
    pip install --no-deps -e /build/PARE


FROM python:${PYTHON_VERSION}-slim-bookworm AS runtime

LABEL org.opencontainers.image.source="https://github.com/mddanish-31/FITLOOM"

WORKDIR /app

RUN --mount=type=cache,target=/var/cache/apt,sharing=locked \
    --mount=type=cache,target=/var/lib/apt,sharing=locked \
    apt-get update && apt-get install -y --no-install-recommends \
      curl \
      ca-certificates \
      tar \
      gzip \
      libgl1 \
      libglib2.0-0 \
      libsm6 \
      libxext6 \
      libxrender1 \
      libturbojpeg0

RUN groupadd --system --gid 1001 appgroup && \
    useradd --system --uid 1001 --gid appgroup --create-home --home-dir /home/appuser appuser

COPY --from=builder --link --chown=1001:1001 /opt/venv /opt/venv
COPY --from=builder --link --chown=1001:1001 /build/PARE /app/PARE
COPY --link --chown=1001:1001 fitloom_avatar /app/fitloom_avatar
COPY --link --chown=1001:1001 scripts /app/scripts

RUN chmod +x /app/scripts/*.sh && \
    mkdir -p /app/data/body_models_300/smpl /app/PARE/data/body_models/smpl /app/outputs/api_avatars /home/appuser/.torch/models && \
    chown -R 1001:1001 /app /home/appuser

ENV PATH="/opt/venv/bin:$PATH" \
    PYTHONPATH="/app:/app/PARE" \
    PYTHONUNBUFFERED=1 \
    TORCH_HOME="/home/appuser/.torch" \
    FITLOOM_PARE_DIR="/app/PARE" \
    FITLOOM_MODEL_PATH="/app/data/body_models_300" \
    FITLOOM_AVATARS_DIR="/app/outputs/api_avatars"

USER appuser

EXPOSE 8010

ENTRYPOINT ["/app/scripts/entrypoint.sh"]
