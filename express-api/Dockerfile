# Image de l'API Express (Lab 13). Pas d'etape de build : une app Express simple n'en a pas.
FROM node:20-alpine

ENV NODE_ENV=production
WORKDIR /app

# correctifs de securite des paquets Alpine (Node 20 est en fin de vie, l'image de base n'est plus reconstruite)
RUN apk upgrade --no-cache

# dependances de production seulement ("--only=production" est obsolete, remplace par --omit=dev)
# puis suppression de npm/npx/corepack : inutiles a l'execution et source de la plupart des alertes Trivy
COPY package.json package-lock.json ./
RUN npm ci --omit=dev \
 && npm cache clean --force \
 && rm -rf /usr/local/lib/node_modules/npm /usr/local/lib/node_modules/corepack \
      /usr/local/bin/npm /usr/local/bin/npx /usr/local/bin/corepack /root/.npm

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
