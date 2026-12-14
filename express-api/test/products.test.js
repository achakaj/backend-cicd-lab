// Tests Jest + Supertest : depot en memoire, jamais de vraie base
const request = require('supertest');
const { createApp } = require('../app');
const { memoryRepository } = require('../src/productRepository');

const KEY = 'test-key';
const auth = { Authorization: `Bearer ${KEY}` };

describe('Product API Express', () => {
  let app;

  // donnees recreees avant chaque test
  beforeEach(() => {
    app = createApp({
      apiKey: KEY,
      repo: memoryRepository([
        { name: 'Clavier', price: 49.9 },
        { name: 'Souris', price: 19.9 },
      ]),
    });
  });

  it('GET /health et GET /api/health sont publics', async () => {
    let res = await request(app).get('/health').expect(200);
    expect(res.body).toEqual({ status: 'UP' });
    // /api/health ne demande pas de cle API (smoke test de la CD)
    res = await request(app).get('/api/health').expect(200);
    expect(res.body).toEqual({ status: 'UP' });
  });

  it('chaque reponse indique la version de l\'app (canary)', async () => {
    const res = await request(app).get('/health').expect(200);
    expect(res.headers['x-app-version']).toBeTruthy();
  });

  it('GET /api/products renvoie un tableau simple', async () => {
    const res = await request(app).get('/api/products').set(auth).expect(200);
    expect(Array.isArray(res.body)).toBeTruthy();
    expect(res.body.length).toBe(2);
    expect(Object.keys(res.body[0]).sort()).toEqual(['id', 'name', 'price']);
  });

  it('POST /api/products cree un produit (201)', async () => {
    const res = await request(app).post('/api/products').set(auth)
      .send({ name: 'Clavier mécanique', price: 79.99 }).expect(201);
    expect(res.body.id).toBeTruthy();
    expect(res.body.name).toBe('Clavier mécanique');
    expect(res.body.price).toBe(79.99);
  });

  it('POST invalide renvoie 400 avec message et erreurs', async () => {
    const res = await request(app).post('/api/products').set(auth)
      .send({ name: '  ', price: -1 }).expect(400);
    expect(res.body.message).toBe('Validation failed');
    expect(res.body.errors.name).toBeTruthy();
    expect(res.body.errors.price).toBeTruthy();
  });

  it('JSON mal forme renvoie 400', async () => {
    await request(app).post('/api/products').set(auth)
      .set('Content-Type', 'application/json').send('{"name":').expect(400);
  });

  it('GET id inconnu renvoie 404 JSON', async () => {
    const res = await request(app).get('/api/products/999').set(auth).expect(404);
    expect(res.body.message).toBeTruthy();
  });

  it('PUT puis PATCH price', async () => {
    let res = await request(app).put('/api/products/1').set(auth)
      .send({ name: 'Clavier RGB', price: 59.9 }).expect(200);
    expect(res.body.name).toBe('Clavier RGB');
    res = await request(app).patch('/api/products/1/price').set(auth)
      .send({ price: 39.5 }).expect(200);
    expect(res.body.price).toBe(39.5);
    await request(app).patch('/api/products/1/price').set(auth).send({}).expect(400);
  });

  it('DELETE renvoie 204 puis 404', async () => {
    await request(app).delete('/api/products/1').set(auth).expect(204);
    await request(app).get('/api/products/1').set(auth).expect(404);
  });

  it('cle absente ou fausse renvoie 401', async () => {
    await request(app).get('/api/products').expect(401);
    const res = await request(app).get('/api/products')
      .set('Authorization', 'Bearer mauvaise-cle').expect(401);
    expect(res.body.status).toBe(401);
  });

  it('la spec OpenAPI est servie et sa version est une chaine', async () => {
    const res = await request(app).get('/api-docs.json').expect(200);
    expect(res.body.info.version).toBe('1.0');
    await request(app).get('/api-docs/').expect(200);
  });
});
