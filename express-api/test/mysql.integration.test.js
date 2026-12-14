// Test d'integration contre un vrai MySQL (service container de la CI).
// Lance seulement si DB_HOST est defini : en local sans base, la suite est ignoree.
const request = require('supertest');
const { createApp } = require('../app');
const { mysqlRepository } = require('../src/productRepository');
const { closePool } = require('../src/db');

const describeIfDb = process.env.DB_HOST ? describe : describe.skip;

describeIfDb('API Express sur MySQL', () => {
  const KEY = 'it-key';
  const auth = { Authorization: `Bearer ${KEY}` };
  let app;

  beforeAll(async () => {
    app = createApp({ apiKey: KEY, repo: mysqlRepository() });
    await app.locals.repo.init();
  });

  afterAll(async () => {
    await closePool();
  });

  it('cree, relit puis supprime un produit dans MySQL', async () => {
    const created = await request(app).post('/api/products').set(auth)
      .send({ name: 'Produit CI', price: 12.5 }).expect(201);
    const { id } = created.body;

    const res = await request(app).get(`/api/products/${id}`).set(auth).expect(200);
    expect(res.body).toEqual({ id, name: 'Produit CI', price: 12.5 });

    await request(app).delete(`/api/products/${id}`).set(auth).expect(204);
    await request(app).get(`/api/products/${id}`).set(auth).expect(404);
  });

  it('la liste contient au moins les donnees de depart', async () => {
    const res = await request(app).get('/api/products').set(auth).expect(200);
    expect(Array.isArray(res.body)).toBe(true);
    expect(res.body.length).toBeGreaterThanOrEqual(3);
  });
});
