# Publier le depot sur GitHub et verifier les pipelines

Tout a ete prepare et verifie en local (voir le README, section "Verifications faites en local"), mais rien n'a ete pousse : aucun remote n'est configure dans ce depot. Les runs verts, les rapports en artefacts et les images sur GHCR n'existeront qu'apres ces etapes, a faire a la main.

Dans les commandes, remplacer `USER` par mon nom d'utilisateur GitHub.

## 1. Creer le depot vide

Sur GitHub : New repository, nom `backend-cicd-lab`, public ou prive, **sans** README, sans .gitignore et sans licence (le depot local a deja son historique).

## 2. Ajouter le remote et pousser

```bash
cd backend-cicd-lab
git branch -M main                 # deja fait, sans effet si la branche s'appelle main
git remote add origin https://github.com/USER/backend-cicd-lab.git
# ou en SSH : git remote add origin git@github.com:USER/backend-cicd-lab.git
git push -u origin main
```

## 3. Activer et regler GitHub Actions

1. Onglet **Actions** : si GitHub le demande, cliquer sur "I understand my workflows, go ahead and enable them".
2. **Settings > Actions > General** :
   - "Actions permissions" : autoriser les actions (au minimum celles de GitHub et des createurs verifies, plus `shivammathur/setup-php` et `aquasecurity/trivy-action`, ou "Allow all actions").
   - "Workflow permissions" : laisser **Read repository contents and packages permissions**. Les workflows demandent eux-memes `packages: write` sur le seul job de publication (bloc `permissions:`), ce qui suffit. Si le push vers GHCR echoue malgre tout avec "permission_denied", passer temporairement en "Read and write permissions".
3. **Settings > Environments** : les environnements `demo` et `production` sont crees automatiquement au premier run. On peut y ajouter des regles (reviewers obligatoires, branche main seulement).

## 4. Suivre les runs

Le premier push modifie les trois dossiers, donc :

1. `Spring Boot CI`, `Express.js CI` et `Laravel CI` demarrent en parallele (onglet Actions).
2. Chaque CI reussie declenche un run `Docker Build` qui ne construit, scanne et publie **que** l'image correspondante.
3. Chaque `Docker Build` reussi declenche `CD Demo`. Les premiers runs peuvent afficher la notice "Image absente pour l'instant" et s'arreter proprement si les trois images ne sont pas encore toutes publiees ; le dernier fait le deploiement complet avec les smoke tests.

`Docker Build` et `CD Demo` utilisent `workflow_run` : ils ne se declenchent que si leurs fichiers sont sur la branche par defaut (main). Pour les relancer sans nouveau commit : bouton "Run workflow" (workflow_dispatch) ou "Re-run jobs".

A verifier dans chaque run :

- CI : etapes vertes, artefacts `spring-junit-reports`, `express-junit-report`, `laravel-junit-report` en bas de la page du run, resume des tests Spring dans le "Summary".
- Docker Build : job `select` puis un seul job `publish`, artefact `trivy-<image>`.
- CD Demo : etape "Smoke tests" avec les trois "Smoke test reussi".

## 5. Verifier les paquets GHCR

1. Page du profil (ou de l'organisation) > onglet **Packages** : `spring-api`, `express-api`, `laravel-api`, chacun avec les tags `latest` et `sha-xxxxxxx`.
2. Le premier paquet publie est **prive** par defaut. Pour le rendre public : Package > **Package settings** > "Change visibility" > Public.
3. Le label `org.opencontainers.image.source` relie normalement le paquet au depot. Sinon : Package settings > "Connect repository" (ou "Manage Actions access" pour donner l'acces au depot).

## 6. Tirer une image

```bash
docker pull ghcr.io/USER/spring-api:latest       # USER en minuscules
# paquet prive : se connecter d'abord avec un token (scope read:packages)
echo "$GHCR_TOKEN" | docker login ghcr.io -u USER --password-stdin
```

Lancer les trois images publiees avec la demo :

```bash
cp .env.example .env    # IMAGE_PREFIX=ghcr.io/USER puis remplacer les change-me
docker compose -f docker-compose.demo.yml --env-file .env up -d --wait
BASE_URL=http://localhost:8080 API_KEY=... ./scripts/smoke-test.sh
docker compose -f docker-compose.demo.yml --env-file .env down -v
```

## 7. Secrets optionnels

**Settings > Secrets and variables > Actions > New repository secret** (ou secrets de l'environnement `demo` / `production`) :

| Secret | Utilise par | Sans ce secret |
|---|---|---|
| `API_KEY` | CD Demo (cle passee aux trois API), verification dans Spring CI | cle aleatoire generee pour la demo |
| `SLACK_WEBHOOK_URL` | jobs `notify-failure` | notification ignoree |
| `DEPLOY_HOST`, `DEPLOY_USER`, `DEPLOY_SSH_KEY`, `DEPLOY_KNOWN_HOSTS` | job `deploy-vps` de CD Demo | deploiement VPS ignore |

`DEPLOY_KNOWN_HOSTS` contient la ligne de `ssh-keyscan -t ed25519 mon-serveur` verifiee a la main (cle d'hote epinglee). Variable optionnelle (onglet Variables) : `DEPLOY_PATH`, dossier du serveur qui contient `docker-compose.demo.yml` et son `.env` (par defaut `/opt/backend-cicd-lab`).

Pour tester la notification Slack : creer un Incoming Webhook Slack, l'enregistrer en secret, pousser un test qui echoue sur une branche, ouvrir une PR (la notification ne part pas pour une PR venant d'un fork, ces runs n'ont pas acces aux secrets), puis annuler le commit.

## 8. Tester une pull request

```bash
git checkout -b test-pr
# petite modification dans express-api/
git commit -am "Test de PR" && git push -u origin test-pr
```

Ouvrir la PR : `Express.js CI` et `Docker Build` (job `validate`, sans push) doivent tourner. Rien n'est publie sur GHCR depuis une PR.

## 9. Preuves a recuperer

Dans la section "Preuves d'execution" du README, coller :

- le lien (ou une capture) d'un run vert de chacun des cinq workflows ;
- une capture de la liste des artefacts d'un run CI (rapports JUnit) ;
- une capture de l'onglet Packages avec les trois images et leurs tags ;
- la sortie de `docker pull ghcr.io/USER/spring-api:latest` ;
- l'etape "Smoke tests" de CD Demo ;
- eventuellement une PR Dependabot ouverte automatiquement.
