FROM node:24-slim AS build
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci
COPY tsconfig.json tsconfig.build.json ./
COPY src ./src
RUN npm run build

FROM node:24-slim
ENV NODE_ENV=production
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --omit=dev
COPY --from=build /app/dist ./dist
# SQLite lives on a volume so quotas and idempotency survive restarts.
RUN mkdir -p /data && chown node:node /data
USER node
ENV DB_PATH=/data/server.sqlite
# Kokoro (TTS_ENABLED=true) downloads its model on first use and keeps audio here.
ENV AUDIO_DIR=/data/audio
ENV MODEL_CACHE_DIR=/data/models
VOLUME /data
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=5s CMD node -e "fetch('http://127.0.0.1:'+(process.env.PORT||8080)+'/healthz').then(r=>process.exit(r.ok?0:1)).catch(()=>process.exit(1))"
CMD ["node", "dist/index.js"]
