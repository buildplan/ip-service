# syntax=docker/dockerfile:1

# === Stage 1: Install target-architecture dumb-init ===
FROM dhi.io/node:26.13.1-alpine3.24-dev@sha256:58ce82488c0360697ecceb40f7bbb2949417165ae651bc03f543acfdfe6cf503 AS dumb-init
RUN apk add --no-cache dumb-init

# === Stage 2: Install dependencies and build assets natively on host arch ===
FROM --platform=$BUILDPLATFORM dhi.io/node:26.13.1-alpine3.24-dev@sha256:58ce82488c0360697ecceb40f7bbb2949417165ae651bc03f543acfdfe6cf503 AS builder

WORKDIR /usr/src/app

# Install Dependencies (cached mount avoids re-downloading tarballs)
COPY package.json package-lock.json* ./
RUN --mount=type=cache,target=/root/.npm npm ci

# Copy App Code and build platform-independent assets
COPY . .
RUN npm run build && mv views/app.min.js views/app.js && rm -f views/input.css && npm prune --omit=dev && rm -rf scripts

# === Stage 3: Create minimal runtime image ===
FROM dhi.io/node:26.13.1-alpine3.24@sha256:abf64d4df2ba2551760b129fb9583594b5185dea5f0b3d032f4520c5d5438f4a

ENV NODE_ENV=production
ENV PATH=/app/node_modules/.bin:$PATH

# Copy dumb-init from Stage 1
COPY --from=dumb-init /usr/bin/dumb-init /usr/bin/dumb-init

# Copy application with production dependencies from builder
COPY --from=builder --chown=node:node /usr/src/app /app

WORKDIR /app

# Expose Port 4040 (IP Echo Service)
EXPOSE 4040

# Healthcheck
HEALTHCHECK --interval=30s --timeout=10s --start-period=60s --retries=3 \
    CMD ["node", "-e", "fetch('http://127.0.0.1:4040/health').then(res => process.exit(res.ok ? 0 : 1)).catch(() => process.exit(1))"]

# Start with dumb-init for proper signal handling
CMD ["dumb-init", "node", "server.js"]
