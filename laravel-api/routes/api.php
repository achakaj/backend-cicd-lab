<?php

use App\Http\Controllers\ProductController;
use Illuminate\Support\Facades\Route;

// /api/health : public, utilise par le HEALTHCHECK Docker et le smoke test de la CD
Route::get('health', fn () => response()->json(['status' => 'UP']))->name('api.health');

// toutes les autres routes /api/** demandent la cle API
Route::middleware('api.key')->group(function () {
    // exercice 1 du lab 11
    Route::patch('products/{product}/price', [ProductController::class, 'updatePrice']);
    Route::apiResource('products', ProductController::class);
});
