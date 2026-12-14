<?php

namespace Tests\Unit;

use App\Models\Product;
use PHPUnit\Framework\TestCase;

// tests unitaires du modele, sans base de donnees ni application demarree
class ProductModelTest extends TestCase
{
    public function test_price_is_cast_to_float(): void
    {
        $product = new Product(['name' => 'Clavier', 'price' => '49.90']);

        // un nombre JSON et pas une chaine (contrat commun aux trois API)
        $this->assertSame(49.9, $product->price);
    }

    public function test_only_contract_fields_are_serialized(): void
    {
        $product = (new Product)->setRawAttributes([
            'id' => 1,
            'name' => 'Souris',
            'price' => '19.90',
            'created_at' => '2026-01-01 00:00:00',
            'updated_at' => '2026-01-01 00:00:00',
        ]);

        // created_at et updated_at sont caches
        $this->assertSame(['id' => 1, 'name' => 'Souris', 'price' => 19.9], $product->toArray());
    }

    public function test_id_is_not_mass_assignable(): void
    {
        $product = new Product(['id' => 99, 'name' => 'Ecran', 'price' => 10]);

        $this->assertNull($product->id);
    }
}
