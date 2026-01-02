import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../../sales/models/cart_item.dart';
import '../../sales/models/sale.dart';
import '../../sales/models/sale_item.dart';
import '../models/stock_movement.dart';
import 'product_service.dart';

class StockMovementEngine {
  final FirebaseFirestore _firestore;
  ProductService? _productService;

  StockMovementEngine(this._firestore);

  void setProductService(ProductService productService) {
    _productService = productService;
  }

  Future<void> createMovement({
    required String productId,
    required String storeId,
    required StockMovementType type,
    required int quantity,
    required int previousQuantity,
    required int newQuantity,
    required String createdBy,
    String? comment,
    Object? batch,
  }) async {
    final stockMovementData = StockMovement(
      id: '',
      productId: productId,
      storeId: storeId,
      type: type,
      quantity: quantity,
      previousQuantity: previousQuantity,
      newQuantity: newQuantity,
      createdBy: createdBy,
      createdAt: DateTime.now(),
      comment: comment,
    ).toFirestore();

    if (batch is WriteBatch) {
      batch.set(_firestore.collection('stock_movements').doc(), stockMovementData);
    } else if (batch is Transaction) {
      batch.set(_firestore.collection('stock_movements').doc(), stockMovementData);
    } else {
      await _firestore.collection('stock_movements').add(stockMovementData);
    }
  }

  Future<bool> applyStockMovement({
    required String productId,
    required String storeId,
    required StockMovementType type,
    required int quantity,
    required String createdBy,
    String? comment,
  }) async {
    try {
      if (_productService == null) {
        throw Exception('ProductService not injected. Call setProductService() first.');
      }

      final previousQuantity = await _productService!.calculateCurrentStock(productId, storeId);

      int newQuantity;
      switch (type) {
        case StockMovementType.entry:
          newQuantity = previousQuantity + quantity;
          break;
        case StockMovementType.exit:
          newQuantity = previousQuantity - quantity;
          break;
        case StockMovementType.adjustment:
          newQuantity = quantity;
          break;
      }

      if (newQuantity < 0) {
        throw Exception('Stock négatif impossible pour le produit $productId');
      }

      await createMovement(
        productId: productId,
        storeId: storeId,
        type: type,
        quantity: quantity,
        previousQuantity: previousQuantity,
        newQuantity: newQuantity,
        createdBy: createdBy,
        comment: comment,
      );

      // ❌ SUPPRIMÉ: ProductService ne doit pas avoir de side effects automatiques
      // Le dashboard doit être mis à jour manuellement après les mouvements de stock.

      debugPrint('✅ StockMovementEngine: Mouvement appliqué - $productId: $previousQuantity → $newQuantity');
      return true;
    } catch (e) {
      debugPrint('❌ StockMovementEngine: Erreur application mouvement: $e');
      return false;
    }
  }

  Future<void> processSale({
    required String saleId,
    required String storeId,
    required String userId,
    required double totalAmount,
    required int itemCount,
    required DateTime createdAt,
    required List<CartItem> cartItems,
    required WriteBatch batch,
  }) async {
    final saleRef = _firestore.collection('sales').doc(saleId);
    final sale = Sale(
      id: saleId,
      storeId: storeId,
      createdBy: userId,
      createdAt: createdAt,
      totalAmount: totalAmount,
      itemCount: itemCount,
      itemIds: [],
    );
    batch.set(saleRef, sale.toFirestore());

    final List<String> saleItemIds = [];

    for (final cartItem in cartItems) {
      final saleItemRef = _firestore.collection('sale_items').doc();
      final saleItem = SaleItem(
        id: saleItemRef.id,
        saleId: saleRef.id,
        productId: cartItem.product.id,
        productName: cartItem.product.name,
        productCategory: cartItem.product.category,
        quantity: cartItem.quantity,
        unitPrice: cartItem.product.price,
        totalPrice: cartItem.total,
        storeId: storeId,
      );
      batch.set(saleItemRef, saleItem.toFirestore());
      saleItemIds.add(saleItemRef.id);

      final previousQuantity = await _productService!.calculateCurrentStock(cartItem.product.id, storeId);
      final newQuantity = previousQuantity - cartItem.quantity;

      await createMovement(
        productId: cartItem.product.id,
        storeId: storeId,
        type: StockMovementType.exit,
        quantity: cartItem.quantity,
        previousQuantity: previousQuantity,
        newQuantity: newQuantity,
        createdBy: userId,
        comment: 'Sale exit',
        batch: batch,
      );
    }

    batch.update(saleRef, {
      'itemIds': saleItemIds,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }
}

