import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'dart:io' show Platform;
import '../../sales/models/cart_item.dart';
import '../../sales/models/sale.dart';
import '../../sales/models/sale_item.dart';
import '../models/stock_movement.dart';
import '../models/product.dart';
import '../models/inventory_item.dart';
import '../../../core/storage/hive_repositories.dart';

class StockMovementEngine {
  final FirebaseFirestore _firestore;
  final ProductsRepository _productsRepo = HiveRepositoryProvider.products;
  final StoresRepository _storesRepo = HiveRepositoryProvider.stores;

  StockMovementEngine(this._firestore);

  bool get _isWindows {
    if (kIsWeb) return false;
    try {
      return Platform.isWindows;
    } catch (_) {
      return false;
    }
  }

  String _unwrapErrorMessage(Object e, StackTrace st) {
    Object current = e;
    for (var i = 0; i < 3; i++) {
      try {
        final inner = (current as dynamic).error;
        if (inner == null) break;
        current = inner as Object;
      } catch (_) {
        break;
      }
    }

    final raw = current.toString();
    if (raw.contains('Dart exception thrown from converted Future') &&
        raw.contains("Use the properties 'error'")) {
      return 'Erreur Firebase Web: module(s) Firebase non chargés (réseau/pare-feu bloque https://www.gstatic.com). '
          'Sur Web, le transfert nécessite Firestore. Autorise gstatic ou exécute sur Android/Windows.';
    }

    try {
      if (current is FirebaseException) {
        final code = current.code;
        final msg = current.message;
        return msg == null || msg.isEmpty ? code : '$code: $msg';
      }
    } catch (_) {
      // ignore
    }

    try {
      // Sometimes current is still a wrapper with message only.
      final msg = (current as dynamic).message;
      if (msg != null) {
        final code = (current as dynamic).code;
        if (code != null) return '$code: $msg';
        return msg.toString();
      }
    } catch (_) {
      // ignore
    }

    debugPrint('❌ StockMovementEngine error (raw): $current');
    debugPrint('❌ StockMovementEngine stack: $st');
    return current.toString();
  }

  void _debugPrintBoxedStack(Object e) {
    try {
      final boxedStack = (e as dynamic).stack;
      if (boxedStack != null) {
        debugPrint('❌ StockMovementEngine boxed stack: $boxedStack');
      }
    } catch (_) {
      // ignore
    }
  }

  Future<String> applyTransfer({
    required String sku,
    required String fromStoreId,
    required String toStoreId,
    required int quantity,
    required String createdBy,
  }) async {
    try {
      final fromProduct = await _findProductBySku(storeId: fromStoreId, sku: sku);
      if (fromProduct == null) {
        throw Exception('Produit source introuvable (sku=$sku, store=$fromStoreId)');
      }

      return await createTransfer(
        fromStoreId: fromStoreId,
        toStoreId: toStoreId,
        fromProductId: fromProduct.id,
        sku: sku,
        quantity: quantity,
        createdBy: createdBy,
      );
    } catch (e, st) {
      _debugPrintBoxedStack(e);
      final msg = _unwrapErrorMessage(e, st);
      throw Exception(msg);
    }
  }

  Future<Product?> _findProductBySku({
    required String storeId,
    required String sku,
  }) async {
    if (sku.trim().isEmpty) return null;

    try {
      if (_productsRepo.isReady) {
        final products = await _productsRepo.getByStoreId(storeId);
        try {
          // Ne pas faire confiance au repo: re-filtrer explicitement par storeId
          // pour éviter de prendre un produit d'un autre magasin quand le SKU est dupliqué.
          return products.firstWhere((p) => p.sku == sku && p.storeId == storeId);
        } catch (_) {
          // ignore
        }
      }
    } catch (_) {
      // ignore
    }

    try {
      final snap = await _firestore
          .collection('products')
          .where('storeId', isEqualTo: storeId)
          .where('sku', isEqualTo: sku)
          .limit(1)
          .get();
      if (snap.docs.isEmpty) return null;
      final doc = snap.docs.first;
      return Product.fromFirestore(doc.data(), doc.id);
    } catch (_) {
      return null;
    }
  }

  Future<String> createTransfer({
    required String fromStoreId,
    required String toStoreId,
    required String fromProductId,
    required String sku,
    required int quantity,
    required String createdBy,
  }) async {
    try {
      if (fromStoreId.isEmpty || toStoreId.isEmpty) {
        throw Exception('StoreId manquant pour transfert');
      }
      if (fromStoreId == toStoreId) {
        throw Exception('Transfert impossible vers le même magasin');
      }
      if (quantity <= 0) {
        throw Exception('Quantité invalide');
      }
      if (sku.trim().isEmpty) {
        throw Exception('SKU requis pour transfert');
      }

      // IMPORTANT:
      // Ne pas faire confiance à fromProductId venant du cache local (Hive).
      // Il peut correspondre à un autre document Firestore (autre store) à cause de migrations/offline.
      // On résout donc l'ID Firestore source via (storeId + sku).
      final fromQuery = await _firestore
          .collection('products')
          .where('storeId', isEqualTo: fromStoreId)
          .where('sku', isEqualTo: sku)
          .limit(1)
          .get();
      if (fromQuery.docs.isEmpty) {
        throw Exception('Produit source introuvable (sku=$sku, store=$fromStoreId)');
      }
      final resolvedFromProductId = fromQuery.docs.first.id;

      final existingToProduct = await _findProductBySku(storeId: toStoreId, sku: sku);
      final toProductId = existingToProduct?.id ?? _firestore.collection('products').doc().id;

      final transferId = _firestore.collection('stock_transfers').doc().id;
      final fromProductRef = _firestore.collection('products').doc(resolvedFromProductId);
      final toProductRef = _firestore.collection('products').doc(toProductId);
      final transferRef = _firestore.collection('stock_transfers').doc(transferId);

      final fromInventoryId = InventoryItem.makeId(
        productId: resolvedFromProductId,
        storeId: fromStoreId,
      );
      final toInventoryId = InventoryItem.makeId(productId: toProductId, storeId: toStoreId);
      final fromInventoryRef = _firestore.collection('inventories').doc(fromInventoryId);
      final toInventoryRef = _firestore.collection('inventories').doc(toInventoryId);

      int previousFromQty = 0;
      int newFromQty = 0;
      int previousToQty = 0;
      int newToQty = 0;

      String clonedName = '';
      String clonedCategory = '';
      double clonedPrice = 0.0;
      double clonedCostPrice = 0.0;
      DateTime? clonedExpirationDate;

      // WORKAROUND WINDOWS:
      // Sur Windows, cloud_firestore peut crasher nativement (abort()) sur certaines transactions.
      // On utilise un mode "safe" basé sur get()+WriteBatch pour éviter runTransaction.
      if (_isWindows) {
        return await _createTransferWindowsSafe(
          fromStoreId: fromStoreId,
          toStoreId: toStoreId,
          fromProductId: resolvedFromProductId,
          toProductId: toProductId,
          sku: sku,
          quantity: quantity,
          createdBy: createdBy,
          transferId: transferId,
          fromProductRef: fromProductRef,
          toProductRef: toProductRef,
          transferRef: transferRef,
          fromInventoryRef: fromInventoryRef,
          toInventoryRef: toInventoryRef,
        );
      }

      await _firestore.runTransaction((tx) async {
        final fromSnap = await tx.get(fromProductRef);
        if (!fromSnap.exists) {
          throw Exception('Produit source introuvable: $fromProductId');
        }
        final fromData = fromSnap.data();
        final currentStoreId = fromData?['storeId']?.toString();
        if (currentStoreId != fromStoreId) {
          throw Exception('Produit $fromProductId n\'appartient pas au store $fromStoreId');
        }
        final currentSku = fromData?['sku']?.toString() ?? '';
        if (currentSku != sku) {
          throw Exception('SKU source différent (attendu=$sku, trouvé=$currentSku)');
        }

        clonedName = fromData?['name']?.toString() ?? '';
        clonedCategory = fromData?['category']?.toString() ?? '';
        final rawPrice = fromData?['price'];
        clonedPrice = rawPrice is num ? rawPrice.toDouble() : 0.0;
        final rawCost = fromData?['costPrice'];
        clonedCostPrice = rawCost is num ? rawCost.toDouble() : 0.0;
        final rawExp = fromData?['expirationDate'];
        if (rawExp is Timestamp) {
          clonedExpirationDate = rawExp.toDate();
        }

        final q = fromData?['quantity'];
        previousFromQty = q is num ? q.toInt() : 0;
        newFromQty = previousFromQty - quantity;
        if (newFromQty < 0) {
          throw Exception('Stock insuffisant pour transfert');
        }

        tx.update(fromProductRef, {
          'quantity': newFromQty,
          'updatedAt': FieldValue.serverTimestamp(),
        });

        // Keep inventory source in sync
        tx.set(
          fromInventoryRef,
          {
            'productId': fromProductId,
            'storeId': fromStoreId,
            'quantity': newFromQty,
            'updatedAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );

        // Mouvement source (sortie) typé transfer
        final movementRef = _firestore.collection('stock_movements').doc();
        tx.set(
          movementRef,
          StockMovement(
            id: '',
            productId: fromProductId,
            storeId: fromStoreId,
            type: StockMovementType.transfer,
            quantity: quantity,
            previousQuantity: previousFromQty,
            newQuantity: newFromQty,
            createdBy: createdBy,
            createdAt: DateTime.now(),
            comment: 'Transfer OUT → $toStoreId (sku=$sku)',
          ).toFirestore(),
        );

        tx.set(transferRef, {
          'sku': sku,
          'quantity': quantity,
          'fromStoreId': fromStoreId,
          'toStoreId': toStoreId,
          'fromProductId': fromProductId,
          'toProductId': toProductId,
          'createdBy': createdBy,
          'createdAt': FieldValue.serverTimestamp(),
          'status': 'completed',
          'confirmedBy': createdBy,
          'confirmedAt': FieldValue.serverTimestamp(),
        });

        // Destination: create product if missing, then increment
        final toSnap = await tx.get(toProductRef);
        if (!toSnap.exists) {
          tx.set(toProductRef, {
            'name': clonedName,
            'category': clonedCategory,
            'price': clonedPrice,
            'costPrice': clonedCostPrice,
            'quantity': 0,
            'storeId': toStoreId,
            'sku': sku,
            'expirationDate': clonedExpirationDate != null
                ? Timestamp.fromDate(clonedExpirationDate!)
                : null,
            'createdAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          });
          previousToQty = 0;
        } else {
          final toData = toSnap.data();
          final currentStoreId2 = toData?['storeId']?.toString();
          if (currentStoreId2 != toStoreId) {
            throw Exception(
              'Produit destination $toProductId n\'appartient pas au store $toStoreId',
            );
          }
          final currentSku2 = toData?['sku']?.toString() ?? '';
          if (currentSku2 != sku) {
            throw Exception(
              'SKU destination différent (attendu=$sku, trouvé=$currentSku2)',
            );
          }
          final q2 = toData?['quantity'];
          previousToQty = q2 is num ? q2.toInt() : 0;
        }

        newToQty = previousToQty + quantity;
        tx.update(toProductRef, {
          'quantity': newToQty,
          'updatedAt': FieldValue.serverTimestamp(),
        });

        // Keep inventory destination in sync
        tx.set(
          toInventoryRef,
          {
            'productId': toProductId,
            'storeId': toStoreId,
            'quantity': newToQty,
            'updatedAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );

        // Movement destination (entrée) typé transfer
        final movementInRef = _firestore.collection('stock_movements').doc();
        tx.set(
          movementInRef,
          StockMovement(
            id: '',
            productId: toProductId,
            storeId: toStoreId,
            type: StockMovementType.transfer,
            quantity: quantity,
            previousQuantity: previousToQty,
            newQuantity: newToQty,
            createdBy: createdBy,
            createdAt: DateTime.now(),
            comment: 'Transfer IN (sku=$sku)',
          ).toFirestore(),
        );
      });

      // Répliquer dans Hive (source)
      try {
        if (_productsRepo.isReady) {
          final localFrom = await _productsRepo.get(fromProductId);
          if (localFrom != null) {
            await _productsRepo.put(fromProductId, localFrom.copyWith(quantity: newFromQty));
          }

          final localTo = await _productsRepo.get(toProductId);
          if (localTo != null) {
            await _productsRepo.put(toProductId, localTo.copyWith(quantity: newToQty));
          } else {
            await _productsRepo.put(
              toProductId,
              Product(
                id: toProductId,
                name: clonedName,
                category: clonedCategory,
                price: clonedPrice,
                costPrice: clonedCostPrice,
                quantity: newToQty,
                storeId: toStoreId,
                expirationDate: clonedExpirationDate,
                sku: sku,
              ),
            );
          }
        }
      } catch (_) {
        // Ignore
      }

      return transferId;
    } catch (e, st) {
      _debugPrintBoxedStack(e);
      final msg = _unwrapErrorMessage(e, st);
      throw Exception(msg);
    }
  }

  Future<String> _createTransferWindowsSafe({
    required String fromStoreId,
    required String toStoreId,
    required String fromProductId,
    required String toProductId,
    required String sku,
    required int quantity,
    required String createdBy,
    required String transferId,
    required DocumentReference<Map<String, dynamic>> fromProductRef,
    required DocumentReference<Map<String, dynamic>> toProductRef,
    required DocumentReference<Map<String, dynamic>> transferRef,
    required DocumentReference<Map<String, dynamic>> fromInventoryRef,
    required DocumentReference<Map<String, dynamic>> toInventoryRef,
  }) async {
    // 1) Lire source + destination (hors transaction)
    final fromSnap = await fromProductRef.get();
    if (!fromSnap.exists) {
      throw Exception('Produit source introuvable: $fromProductId');
    }
    final fromData = fromSnap.data() ?? <String, dynamic>{};
    final currentStoreId = fromData['storeId']?.toString();
    if (currentStoreId != fromStoreId) {
      throw Exception('Produit $fromProductId n\'appartient pas au store $fromStoreId');
    }
    final currentSku = fromData['sku']?.toString() ?? '';
    if (currentSku != sku) {
      throw Exception('SKU source différent (attendu=$sku, trouvé=$currentSku)');
    }

    final q = fromData['quantity'];
    final previousFromQty = q is num ? q.toInt() : 0;
    final newFromQty = previousFromQty - quantity;
    if (newFromQty < 0) {
      throw Exception('Stock insuffisant pour transfert');
    }

    final clonedName = fromData['name']?.toString() ?? '';
    final clonedCategory = fromData['category']?.toString() ?? '';
    final rawPrice = fromData['price'];
    final clonedPrice = rawPrice is num ? rawPrice.toDouble() : 0.0;
    final rawCost = fromData['costPrice'];
    final clonedCostPrice = rawCost is num ? rawCost.toDouble() : 0.0;
    DateTime? clonedExpirationDate;
    final rawExp = fromData['expirationDate'];
    if (rawExp is Timestamp) clonedExpirationDate = rawExp.toDate();

    final toSnap = await toProductRef.get();
    int previousToQty = 0;
    bool toExists = toSnap.exists;
    if (toExists) {
      final toData = toSnap.data() ?? <String, dynamic>{};
      final currentStoreId2 = toData['storeId']?.toString();
      if (currentStoreId2 != toStoreId) {
        throw Exception('Produit destination $toProductId n\'appartient pas au store $toStoreId');
      }
      final currentSku2 = toData['sku']?.toString() ?? '';
      if (currentSku2 != sku) {
        throw Exception('SKU destination différent (attendu=$sku, trouvé=$currentSku2)');
      }
      final q2 = toData['quantity'];
      previousToQty = q2 is num ? q2.toInt() : 0;
    }
    final newToQty = previousToQty + quantity;

    // 2) Batch d'écriture (pas de runTransaction)
    final batch = _firestore.batch();

    // Source: décrément
    batch.update(fromProductRef, {
      'quantity': FieldValue.increment(-quantity),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    // Inventaire source
    batch.set(
      fromInventoryRef,
      {
        'productId': fromProductId,
        'storeId': fromStoreId,
        'quantity': newFromQty,
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );

    // Transfer doc
    batch.set(transferRef, {
      'sku': sku,
      'quantity': quantity,
      'fromStoreId': fromStoreId,
      'toStoreId': toStoreId,
      'fromProductId': fromProductId,
      'toProductId': toProductId,
      'createdBy': createdBy,
      'createdAt': FieldValue.serverTimestamp(),
      'status': 'completed',
      'confirmedBy': createdBy,
      'confirmedAt': FieldValue.serverTimestamp(),
    });

    // Destination: créer ou incrémenter
    if (!toExists) {
      batch.set(toProductRef, {
        'name': clonedName,
        'category': clonedCategory,
        'price': clonedPrice,
        'costPrice': clonedCostPrice,
        'quantity': newToQty,
        'storeId': toStoreId,
        'sku': sku,
        'expirationDate': clonedExpirationDate != null
            ? Timestamp.fromDate(clonedExpirationDate)
            : null,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } else {
      batch.update(toProductRef, {
        'quantity': FieldValue.increment(quantity),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }

    // Inventaire destination
    batch.set(
      toInventoryRef,
      {
        'productId': toProductId,
        'storeId': toStoreId,
        'quantity': newToQty,
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );

    // Mouvements (source + destination)
    final movementOutRef = _firestore.collection('stock_movements').doc();
    batch.set(
      movementOutRef,
      StockMovement(
        id: '',
        productId: fromProductId,
        storeId: fromStoreId,
        type: StockMovementType.transfer,
        quantity: quantity,
        previousQuantity: previousFromQty,
        newQuantity: newFromQty,
        createdBy: createdBy,
        createdAt: DateTime.now(),
        comment: 'Transfer OUT → $toStoreId (sku=$sku)',
      ).toFirestore(),
    );

    final movementInRef = _firestore.collection('stock_movements').doc();
    batch.set(
      movementInRef,
      StockMovement(
        id: '',
        productId: toProductId,
        storeId: toStoreId,
        type: StockMovementType.transfer,
        quantity: quantity,
        previousQuantity: previousToQty,
        newQuantity: newToQty,
        createdBy: createdBy,
        createdAt: DateTime.now(),
        comment: 'Transfer IN (sku=$sku)',
      ).toFirestore(),
    );

    await batch.commit();

    // Répliquer dans Hive (best-effort)
    try {
      if (_productsRepo.isReady) {
        final localFrom = await _productsRepo.get(fromProductId);
        if (localFrom != null) {
          await _productsRepo.put(fromProductId, localFrom.copyWith(quantity: newFromQty));
        }

        final localTo = await _productsRepo.get(toProductId);
        if (localTo != null) {
          await _productsRepo.put(toProductId, localTo.copyWith(quantity: newToQty));
        } else {
          await _productsRepo.put(
            toProductId,
            Product(
              id: toProductId,
              name: clonedName,
              category: clonedCategory,
              price: clonedPrice,
              costPrice: clonedCostPrice,
              quantity: newToQty,
              storeId: toStoreId,
              expirationDate: clonedExpirationDate,
              sku: sku,
            ),
          );
        }
      }
    } catch (_) {
      // ignore
    }

    return transferId;
  }

  Future<void> confirmTransfer({
    required String transferId,
    required String confirmedBy,
  }) async {
    final transferRef = _firestore.collection('stock_transfers').doc(transferId);

    String toProductId = '';
    String toStoreId = '';
    String sku = '';
    int quantity = 0;
    int previousToQty = 0;
    int newToQty = 0;

    await _firestore.runTransaction((tx) async {
      final transferSnap = await tx.get(transferRef);
      if (!transferSnap.exists) {
        throw Exception('Transfert introuvable: $transferId');
      }
      final data = transferSnap.data();
      final status = data?['status']?.toString() ?? '';
      if (status != 'pending') {
        throw Exception('Transfert déjà traité (status=$status)');
      }

      toProductId = data?['toProductId']?.toString() ?? '';
      toStoreId = data?['toStoreId']?.toString() ?? '';
      sku = data?['sku']?.toString() ?? '';
      final q = data?['quantity'];
      quantity = q is num ? q.toInt() : int.tryParse('$q') ?? 0;
      if (toProductId.isEmpty || toStoreId.isEmpty || quantity <= 0) {
        throw Exception('Données transfert invalides');
      }

      final toProductRef = _firestore.collection('products').doc(toProductId);
      final toSnap = await tx.get(toProductRef);
      if (!toSnap.exists) {
        throw Exception('Produit destination introuvable: $toProductId');
      }
      final toData = toSnap.data();
      final currentStoreId = toData?['storeId']?.toString();
      if (currentStoreId != toStoreId) {
        throw Exception('Produit destination $toProductId n\'appartient pas au store $toStoreId');
      }

      final currentSku = toData?['sku']?.toString() ?? '';
      if (currentSku != sku) {
        throw Exception('SKU destination différent (attendu=$sku, trouvé=$currentSku)');
      }

      final currentQty = toData?['quantity'];
      previousToQty = currentQty is num ? currentQty.toInt() : 0;
      newToQty = previousToQty + quantity;

      tx.update(toProductRef, {
        'quantity': newToQty,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      // Mouvement destination (entrée) typé transfer
      final movementRef = _firestore.collection('stock_movements').doc();
      tx.set(
        movementRef,
        StockMovement(
          id: '',
          productId: toProductId,
          storeId: toStoreId,
          type: StockMovementType.transfer,
          quantity: quantity,
          previousQuantity: previousToQty,
          newQuantity: newToQty,
          createdBy: confirmedBy,
          createdAt: DateTime.now(),
          comment: 'Transfer IN (sku=$sku)',
        ).toFirestore(),
      );

      tx.update(transferRef, {
        'status': 'completed',
        'confirmedBy': confirmedBy,
        'confirmedAt': FieldValue.serverTimestamp(),
      });
    });

    // Répliquer dans Hive (destination)
    try {
      if (_productsRepo.isReady) {
        final localTo = await _productsRepo.get(toProductId);
        if (localTo != null) {
          await _productsRepo.put(toProductId, localTo.copyWith(quantity: newToQty));
        }
      }
    } catch (_) {
      // Ignore
    }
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
      final inventoryId = InventoryItem.makeId(productId: productId, storeId: storeId);
      final inventoryRef = _firestore.collection('inventories').doc(inventoryId);

      // Legacy (pendant migration): on continue à tenter de mettre à jour products/{productId}
      // si ce document représente encore un "produit-store".
      final productRef = _firestore.collection('products').doc(productId);

      int previousQuantity = 0;
      int newQuantity = 0;

      await _firestore.runTransaction((tx) async {
        // Source de vérité: inventory
        final invSnap = await tx.get(inventoryRef);
        final invData = invSnap.data();
        final invQty = invData?['quantity'];
        previousQuantity = invQty is num ? invQty.toInt() : 0;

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
          case StockMovementType.transfer:
            // Un transfert décrémente le stock du magasin source.
            newQuantity = previousQuantity - quantity;
            break;
          case StockMovementType.consignmentOut:
            // Sortie dépôt-vente: décrémenter le stock.
            newQuantity = previousQuantity - quantity;
            break;
        }

        if (newQuantity < 0) {
          throw Exception('Stock négatif impossible pour le produit $productId');
        }

        tx.set(
          inventoryRef,
          {
            'productId': productId,
            'storeId': storeId,
            'quantity': newQuantity,
            'updatedAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );

        // Legacy compatibility: mettre à jour products/{productId} seulement si le doc est store-scopé
        final prodSnap = await tx.get(productRef);
        if (prodSnap.exists) {
          final prodData = prodSnap.data();
          final currentStoreId = prodData?['storeId']?.toString();
          if (currentStoreId == storeId) {
            tx.update(productRef, {
              'quantity': newQuantity,
              'updatedAt': FieldValue.serverTimestamp(),
            });
          }
        }

        // Enregistrer le mouvement dans la même transaction (même si id auto)
        final movementRef = _firestore.collection('stock_movements').doc();
        tx.set(
          movementRef,
          StockMovement(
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
          ).toFirestore(),
        );
      });

      // Répliquer dans Hive (si possible) via le repository local.
      // On évite toute dépendance à ProductService.
      try {
        if (_productsRepo.isReady) {
          final existing = await _productsRepo.get(productId);
          if (existing != null) {
            await _productsRepo.put(productId, existing.copyWith(quantity: newQuantity));
          }
        }

        final inventoryRepo = HiveRepositoryProvider.inventory;
        if (inventoryRepo.isReady) {
          await inventoryRepo.put(
            inventoryId,
            InventoryItem(
              id: inventoryId,
              productId: productId,
              storeId: storeId,
              quantity: newQuantity,
              updatedAt: DateTime.now(),
            ),
          );
        }
      } catch (_) {
        // Ignore: Hive sera rattrapé par la sync Firestore->Hive
      }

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
    String? orderId,
  }) async {
    bool isConsignmentStore = false;
    try {
      if (_storesRepo.isReady) {
        final store = await _storesRepo.get(storeId);
        isConsignmentStore = store?.isConsignment == true;
      }
    } catch (_) {
      // ignore
    }

    final effectiveOrderId = (isConsignmentStore && (orderId == null || orderId.isEmpty))
        ? saleId
        : orderId;

    final saleRef = _firestore.collection('sales').doc(saleId);
    final sale = Sale(
      id: saleId,
      storeId: storeId,
      createdBy: userId,
      createdAt: createdAt,
      totalAmount: totalAmount,
      itemCount: itemCount,
      itemIds: [],
      orderId: effectiveOrderId,
    );
    batch.set(
      saleRef,
      {
        ...sale.toFirestore(),
        if (isConsignmentStore) 'isConsignment': true,
        if (isConsignmentStore) 'isRegularized': false,
      },
    );

    final List<String> saleItemIds = [];

    for (final cartItem in cartItems) {
      final saleItemRef = _firestore.collection('sale_items').doc();
      final saleItem = SaleItem(
        id: saleItemRef.id,
        saleId: saleRef.id,
        productId: cartItem.product.id,
        productName: cartItem.product.name,
        productCategory: cartItem.product.category,
        commercialId: userId,
        createdAt: createdAt,
        quantity: cartItem.quantity,
        unitPrice: cartItem.product.price,
        costPrice: cartItem.product.costPrice,
        totalPrice: cartItem.total,
        storeId: storeId,
      );
      batch.set(saleItemRef, saleItem.toFirestore());
      saleItemIds.add(saleItemRef.id);

      // Récupérer le stock local si possible (pour renseigner l'historique)
      int previousQuantity = 0;
      int newQuantity = 0;
      try {
        if (_productsRepo.isReady) {
          final existing = await _productsRepo.get(cartItem.product.id);
          if (existing != null) {
            previousQuantity = existing.quantity;
            newQuantity = previousQuantity - cartItem.quantity;
          }
        }
      } catch (_) {
        // Ignore
      }

      // Mettre à jour la quantité produit dans Firestore dans le même batch.
      // Ici, on utilise un FieldValue.increment pour éviter tout recalcul.
      final productRef = _firestore.collection('products').doc(cartItem.product.id);
      batch.update(productRef, {
        'quantity': FieldValue.increment(-cartItem.quantity),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      // Enregistrer le mouvement (on ne calcule plus previous/new ici)
      await createMovement(
        productId: cartItem.product.id,
        storeId: storeId,
        type: isConsignmentStore
            ? StockMovementType.consignmentOut
            : StockMovementType.exit,
        quantity: cartItem.quantity,
        previousQuantity: previousQuantity,
        newQuantity: newQuantity,
        createdBy: userId,
        comment: isConsignmentStore ? 'Consignment sale out' : 'Sale exit',
        batch: batch,
      );

      // ❌ SUPPRIMÉ: Mise à jour du stock local déjà faite dans PosService._updateLocalStockOptimistically()
      // Pour éviter les doubles décrémentations qui causent des stocks négatifs
    }

    batch.update(saleRef, {
      'itemIds': saleItemIds,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }
}

