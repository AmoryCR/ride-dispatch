# Server tier: dispatch API (and, with a different command, the payment worker).
# Follows Lab 6: pinned slim base, cached dependency layer, non-root user,
# healthcheck, exec-form CMD.
FROM node:22-slim

WORKDIR /app
ENV NODE_ENV=production

# Dependencies first so this layer stays cached when only code changes.
COPY package*.json ./
RUN npm ci --omit=dev && npm cache clean --force

COPY src ./src

EXPOSE 3000
USER node

HEALTHCHECK --interval=10s --timeout=3s --start-period=10s --retries=3 \
  CMD ["node", "-e", "fetch('http://127.0.0.1:3000/health').then(r => process.exit(r.ok ? 0 : 1)).catch(() => process.exit(1))"]

CMD ["node", "src/index.js"]
