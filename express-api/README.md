# express-api

API produits en Express 5 (CommonJS), reprise du Lab 11 et adaptee au Lab 13 : Jest + Supertest a la place de Mocha, jest-junit, ESLint, `GET /api/health`, variables `DB_*` alignees sur Laravel.

## Lancer en local

```bash
cp .env.example .env     # puis renseigner DB_PASSWORD et API_KEY
npm ci
npm start                # port 3000 (PORT pour changer)
```

`server.js` cree la table `products` si besoin et insere trois produits si elle est vide. `app.js` exporte l'application sans `listen()` pour Supertest.

## Lint et tests

```bash
npm run lint             # ESLint (configuration flat dans eslint.config.js)
npm run lint:fix
npm test                 # Jest, rapport JUnit dans reports/junit.xml
```

- `test/products.test.js` : routes HTTP avec un depot en memoire.
- `test/productRepository.test.js` : depot MySQL avec un pool simule (`jest.mock`).
- `test/mysql.integration.test.js` : vrai MySQL, lance seulement si `DB_HOST` est defini (c'est le cas dans la CI).

## Docker

```bash
docker build -t express-api:local .
```

`node:20-alpine`, `npm ci --omit=dev`, utilisateur `node`, HEALTHCHECK sur `/api/health`, `CMD ["node", "server.js"]`.
