# syntax=docker/dockerfile:1

FROM node:22.14.0-alpine AS deps
WORKDIR /app
RUN --mount=type=bind,source=package.json,target=package.json \
    --mount=type=bind,source=package-lock.json,target=package-lock.json \
    --mount=type=cache,target=/root/.npm \
    npm ci

FROM node:22.14.0-alpine AS prod-deps
WORKDIR /app
RUN --mount=type=bind,source=package.json,target=package.json \
    --mount=type=bind,source=package-lock.json,target=package-lock.json \
    --mount=type=cache,target=/root/.npm \
    npm ci --omit=dev

FROM node:22.14.0-alpine AS build
WORKDIR /app
ENV NEXT_TELEMETRY_DISABLED=1
COPY --from=deps /app/node_modules /app/node_modules
COPY . .
RUN npm run build

FROM node:22.14.0-alpine AS runtime

LABEL org.opencontainers.image.source="https://github.com/mddanish-31/FITLOOM"

WORKDIR /app

RUN addgroup --system --gid 1001 appgroup && \
    adduser --system --uid 1001 --ingroup appgroup appuser

COPY --from=prod-deps --link --chown=1001:1001 /app/node_modules /app/node_modules
COPY --from=deps --link --chown=1001:1001 /app/node_modules/typescript /app/node_modules/typescript
COPY --from=build --link --chown=1001:1001 /app/.next /app/.next
COPY --from=build --link --chown=1001:1001 /app/public /app/public
COPY --from=build --link --chown=1001:1001 /app/package.json /app/package.json
COPY --from=build --link --chown=1001:1001 /app/next.config.ts /app/next.config.ts

ENV NODE_ENV=production \
    NEXT_TELEMETRY_DISABLED=1 \
    PORT=3000 \
    HOSTNAME=0.0.0.0

USER appuser

EXPOSE 3000

CMD ["npm", "run", "start"]
