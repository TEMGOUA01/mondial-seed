import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../../../core/storage/hive_repositories.dart';
import '../models/inventory_item.dart';
import '../models/product.dart';

class InventoryService {
  final FirebaseFirestore _firestore;
  final InventoryRepository _inventoryRepo;
  final ProductsRepository _productsRepo;

  InventoryService({
    required FirebaseFirestore firestore,
    required InventoryRepository inventoryRepo,
    required ProductsRepository productsRepo,
  })  : _firestore = firestore,
        _inventoryRepo = inventoryRepo,
        _productsRepo = productsRepo;

  Future<int> getAvailableStock({
    required String productId,
    required String storeId,
  }) async {
    if (productId.trim().isEmpty || storeId.trim().isEmpty) return 0;

    // 1) New model: InventoryItem in Hive
    try {
      if (_inventoryRepo.isReady) {
        final item = await _inventoryRepo.getByProductStore(
          productId: productId,
          storeId: storeId,
        );
        if (item != null) return item.quantity;
      }
    } catch (_) {
      // ignore
    }

    // 2) New model: InventoryItem in Firestore
    try {
      final docId = InventoryItem.makeId(productId: productId, storeId: storeId);
      final snap = await _firestore.collection('inventories').doc(docId).get();
      if (snap.exists) {
        final data = snap.data();
        if (data != null) {
          final qty = data['quantity'];
          return qty is num ? qty.toInt() : 0;
        }
      }
    } catch (_) {
      // ignore
    }

    // 3) Legacy fallback: Product.quantity/storeId
    try {
      if (_productsRepo.isReady) {
        final product = await _productsRepo.get(productId);
        if (product != null && product.storeId == storeId) {
          return product.quantity;
        }
      }
    } catch (_) {
      // ignore
    }

    try {
      final snap = await _firestore.collection('products').doc(productId).get();
      if (!snap.exists) return 0;
      final data = snap.data();
      if (data == null) return 0;
      if (data['storeId']?.toString() != storeId) return 0;
      final qty = data['quantity'];
      return qty is num ? qty.toInt() : 0;
    } catch (_) {
      return 0;
    }
  }

  Future<void> upsertInventory({
    required String productId,
    required String storeId,
    required int quantity,
  }) async {
    if (productId.trim().isEmpty || storeId.trim().isEmpty) return;

    final id = InventoryItem.makeId(productId: productId, storeId: storeId);
    final item = InventoryItem(
      id: id,
      productId: productId,
      storeId: storeId,
      quantity: quantity,
      updatedAt: DateTime.now(),
    );

    try {
      if (_inventoryRepo.isReady) {
        await _inventoryRepo.put(id, item);
      }
    } catch (_) {
      // ignore
    }

    try {
      await _firestore
          .collection('inventories')
          .doc(id)
          .set(item.toFirestore(), SetOptions(merge: true));
    } catch (_) {
      // ignore
    }
  }

  /// One-time migration helper for a store:
  /// - Reads legacy products for the store
  /// - Writes inventories/{productId__storeId}
  /// Safe to run multiple times.
  Future<void> migrateLegacyProductsToInventory(String storeId) async {
    if (storeId.trim().isEmpty) return;

    List<Product> legacy = const <Product>[];
    try {
      legacy = await _productsRepo.getByStoreId(storeId);
    } catch (_) {
      legacy = const <Product>[];
    }

    for (final p in legacy) {
      if (p.id.trim().isEmpty) continue;
      await upsertInventory(productId: p.id, storeId: storeId, quantity: p.quantity);
    }

    debugPrint('✅ InventoryService: migration legacy->inventory done for storeId=$storeId (${legacy.length} products)');
  }
}
