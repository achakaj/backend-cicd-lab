// Tests unitaires du depot MySQL avec un pool simule (jest.mock), sans base de donnees
jest.mock('../src/db', () => {
  const query = jest.fn();
  return { getPool: () => ({ query }), closePool: jest.fn(), query };
});

const db = require('../src/db');
const { mysqlRepository } = require('../src/productRepository');

describe('mysqlRepository (pool simule)', () => {
  const repo = mysqlRepository();

  beforeEach(() => {
    db.query.mockReset();
  });

  it('findAll renvoie les lignes de la requete', async () => {
    db.query.mockResolvedValueOnce([[{ id: 1, name: 'Clavier', price: 49.9 }]]);
    const rows = await repo.findAll();
    expect(rows).toEqual([{ id: 1, name: 'Clavier', price: 49.9 }]);
    expect(db.query).toHaveBeenCalledWith('SELECT id, name, price FROM products ORDER BY id');
  });

  it('findById renvoie null si aucune ligne', async () => {
    db.query.mockResolvedValueOnce([[]]);
    await expect(repo.findById(42)).resolves.toBeNull();
    expect(db.query.mock.calls[0][1]).toEqual([42]);
  });

  it('create utilise une requete preparee puis relit le produit', async () => {
    db.query
      .mockResolvedValueOnce([{ insertId: 7 }])
      .mockResolvedValueOnce([[{ id: 7, name: 'Ecran', price: 199.99 }]]);
    const p = await repo.create({ name: 'Ecran', price: 199.99 });
    expect(p.id).toBe(7);
    expect(db.query.mock.calls[0][0]).toContain('VALUES (?, ?)');
    expect(db.query.mock.calls[0][1]).toEqual(['Ecran', 199.99]);
  });

  it('update renvoie null si aucune ligne modifiee', async () => {
    db.query.mockResolvedValueOnce([{ affectedRows: 0 }]);
    await expect(repo.update(99, { name: 'x', price: 1 })).resolves.toBeNull();
  });

  it('remove renvoie true si une ligne est supprimee', async () => {
    db.query.mockResolvedValueOnce([{ affectedRows: 1 }]);
    await expect(repo.remove(3)).resolves.toBe(true);
  });

  it('init insere les donnees de depart si la table est vide', async () => {
    db.query
      .mockResolvedValueOnce([{}])
      .mockResolvedValueOnce([[{ n: 0 }]])
      .mockResolvedValueOnce([{}]);
    await repo.init();
    expect(db.query).toHaveBeenCalledTimes(3);
    expect(db.query.mock.calls[2][0]).toContain('INSERT INTO products');
  });
});
