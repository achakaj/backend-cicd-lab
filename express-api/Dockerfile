# Image de l'API Express (Lab 13). Pas d'etape de build : une app Express simple n'en a pas.
FROM node:20-alpine

ENV NODE_ENV=production
WORKDIR /app

# dependances de production seulement ("--only=production" est obsolete, remplace par --omit=dev)
COPY package.json package-lock.json ./
RUN npm ci --omit=dev && npm cache clean --force

# code source (tests, rapports, .env exclus par .dockerignore)
COPY --chown=node:node app.js server.js openapi.yaml ./
COPY --chown=node:node src ./src

# utilisateur non root fourni par l'image officielle
USER node

EXPOSE 3000

# node:alpine n'a pas curl : wget de busybox sur /api/health
HEALTHCHECK --interval=10s --timeout=3s --start-period=20s --retries=5 \
  CMD ["wget", "-q", "-O", "/dev/null", "http://127.0.0.1:3000/api/health"]

# vrai point d'entree du projet
CMD ["node", "server.js"]
