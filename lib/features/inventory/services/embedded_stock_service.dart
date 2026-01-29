import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../../core/services/session_service.dart';
import '../../../core/services/connectivity_service.dart';
import '../../../core/storage/hive_repositories.dart';
import '../models/embedded_stock.dart';

/// Service pour gérer le stock embarqué (chargements pour tournées)
class EmbeddedStockService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final SessionService _sessionService;
  final ConnectivityService _connectivityService;
  final EmbeddedStockRepository _embeddedStockRepo;
  final ProductsRepository _productsRepo;

  // Accès public au repository pour les écrans
  EmbeddedStockRepository get embeddedStockRepo => _embeddedStockRepo;

  // Accès public à Firestore pour les autres services
  FirebaseFirestore get firestore => _firestore;

  EmbeddedStockService(
    this._sessionService,
    this._connectivityService,
    this._embeddedStockRepo,
    this._productsRepo,
  ) {
    // Écouter les changements de connectivité pour synchroniser
    _connectivityService.connectivityStream.listen((isOnline) {
      if (isOnline) {
        debugPrint('🌐 Connectivité revenue - Synchronisation stock embarqué disponible');
      }
    });
  }

  /// Charge des produits dans le stock embarqué
  Future<void> loadStock(Map<String, int> productQuantities) async {
    final userId = _sessionService.currentUserId;
    final storeId = _sessionService.currentUserStoreId;

    if (userId == null || storeId == null) {
      throw Exception('Utilisateur non connecté');
    }

    debugPrint('📦 [EMBEDDED] Chargement de stock embarqué pour user $userId');

    // Vérifier la disponibilité du stock pour chaque produit
    for (final entry in productQuantities.entries) {
      final productId = entry.key;
      final requestedQty = entry.value;

      final product = await _productsRepo.get(productId);
      if (product == null) {
        throw Exception('Produit $productId non trouvé');
      }

      if (product.quantity < requestedQty) {
        throw Exception('Stock insuffisant pour ${product.name}: ${product.quantity} disponible, $requestedQty demandé');
      }

      // Vérifier si ce produit est déjà chargé activement
      final existingStock = await _embeddedStockRepo.getActiveByProduct(productId, userId);
      if (existingStock != null) {
        throw Exception('${product.name} est déjà chargé (${existingStock.currentQty} unités restantes)');
      }
    }

    // Créer les entrées de stock embarqué et décrémenter le stock général
    final batch = _firestore.batch();
    final now = DateTime.now();

    for (final entry in productQuantities.entries) {
      final productId = entry.key;
      final loadQty = entry.value;

      // Créer l'entrée de stock embarqué
      final embeddedStockId = _firestore.collection('embedded_stock').doc().id;
      final product = await _productsRepo.get(productId);
      if (product == null) {
        throw Exception('Produit $productId non trouvé');
      }

      final embeddedStock = EmbeddedStock(
        id: embeddedStockId,
        productId: productId,
        productName: product.name,
        storeId: storeId,
        userId: userId,
        loadedQty: loadQty,
        currentQty: loadQty, // Au départ, quantité restante = quantité chargée
        returnedQty: 0,
        loadedAt: now,
        isActive: true,
      );

      // Sauvegarder dans Hive
      await _embeddedStockRepo.put(embeddedStockId, embeddedStock);

      // Décrémenter le stock général
      final updatedProduct = product.copyWith(
        quantity: product.quantity - loadQty,
      );
      await _productsRepo.put(productId, updatedProduct);

      // Créer mouvement de stock Firestore
      final movementData = {
        'id': '',
        'productId': productId,
        'storeId': storeId,
        'type': 'exit_embedded',
        'quantity': loadQty,
        'previousQuantity': product.quantity,
        'newQuantity': updatedProduct.quantity,
        'createdBy': userId,
        'createdAt': FieldValue.serverTimestamp(),
        'comment': 'Chargement stock embarqué',
      };
      batch.set(
        _firestore.collection('stock_movements').doc(),
        movementData,
      );

      // Synchroniser avec Firestore
      final firestoreData = embeddedStock.toFirestore();
      firestoreData['createdAt'] = FieldValue.serverTimestamp();
      batch.set(
        _firestore.collection('embedded_stock').doc(embeddedStockId),
        firestoreData,
      );

      debugPrint('✅ [EMBEDDED] Produit chargé: ${product.name} x$loadQty');
    }

    // Commit batch
    await batch.commit();

    debugPrint('🎉 [EMBEDDED] Chargement terminé: ${productQuantities.length} produits');
  }

  /// Utilise du stock embarqué lors d'une vente
  Future<void> useEmbeddedStock(String productId, int quantity) async {
    final userId = _sessionService.currentUserId;

    if (userId == null) {
      throw Exception('Utilisateur non connecté');
    }

    final embeddedStock = await _embeddedStockRepo.getActiveByProduct(productId, userId);
    if (embeddedStock == null) {
      throw Exception('Produit non trouvé dans le stock embarqué actif');
    }

    if (embeddedStock.currentQty < quantity) {
      throw Exception('Stock embarqué insuffisant: ${embeddedStock.currentQty} disponible, $quantity demandé');
    }

    // Mettre à jour le stock embarqué
    final updatedStock = embeddedStock.copyWith(
      currentQty: embeddedStock.currentQty - quantity,
    );

    await _embeddedStockRepo.put(embeddedStock.id, updatedStock);

    debugPrint(
      '📦 [EMBEDDED] Stock utilisé: ${embeddedStock.productName} -$quantity (restant: ${updatedStock.currentQty})',
    );

    // Synchroniser avec Firestore
    if (_connectivityService.isOnline) {
      try {
        await _firestore.collection('embedded_stock').doc(embeddedStock.id).update({
          'currentQty': updatedStock.currentQty,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      } catch (e) {
        debugPrint('⚠️ [EMBEDDED] Erreur sync Firestore: $e');
      }
    }
  }

  /// Clôture une tournée et réintègre le stock
  Future<Map<String, dynamic>> closeTour(Map<String, int> returnedQuantities, {String? notes}) async {
    final userId = _sessionService.currentUserId;
    final storeId = _sessionService.currentUserStoreId;

    if (userId == null || storeId == null) {
      throw Exception('Utilisateur non connecté');
    }

    debugPrint('🏁 [EMBEDDED] Clôture de tournée pour user $userId');

    final activeStocks = await _embeddedStockRepo.getActiveByUser(userId);
    if (activeStocks.isEmpty) {
      throw Exception('Aucun stock embarqué actif trouvé');
    }

    final batch = _firestore.batch();
    final results = <String, dynamic>{};
    int totalReturned = 0;
    int totalLost = 0;

    for (final stock in activeStocks) {
      // Calculer la quantité théorique restante (chargée - vendue)
      final theoreticalRemaining = stock.loadedQty - stock.soldQty;

      // La quantité ramenée est celle saisie par l'utilisateur
      final returnedQty = returnedQuantities[stock.productId] ?? 0;

      // Calculer la perte
      final lostQty = theoreticalRemaining - returnedQty;

      // Mettre à jour le stock embarqué avec les quantités finales
      final finalStock = stock.copyWith(
        returnedQty: returnedQty,
        unloadedAt: DateTime.now(),
        isActive: false,
        notes: notes,
      );

      await _embeddedStockRepo.put(stock.id, finalStock);

      // Réintégrer la quantité ramenée au stock général
      if (returnedQty > 0) {
        final product = await _productsRepo.get(stock.productId);
        if (product != null) {
          final updatedProduct = product.copyWith(
            quantity: product.quantity + returnedQty,
          );
          await _productsRepo.put(stock.productId, updatedProduct);

          // Créer mouvement de réintégration
          final movementData = {
            'id': '',
            'productId': stock.productId,
            'storeId': storeId,
            'type': 'entry_return',
            'quantity': returnedQty,
            'previousQuantity': product.quantity,
            'newQuantity': updatedProduct.quantity,
            'createdBy': userId,
            'createdAt': FieldValue.serverTimestamp(),
            'comment': 'Retour stock embarqué',
          };
          batch.set(
            _firestore.collection('stock_movements').doc(),
            movementData,
          );
        }
      }

      // Synchroniser avec Firestore
      final firestoreData = finalStock.toFirestore();
      firestoreData['unloadedAt'] = FieldValue.serverTimestamp();
      batch.set(
        _firestore.collection('embedded_stock').doc(stock.id),
        firestoreData,
      );

      totalReturned += returnedQty;
      totalLost += lostQty > 0 ? lostQty : 0;

      results[stock.productName] = {
        'loaded': stock.loadedQty,
        'sold': stock.soldQty,
        'theoretical_remaining': theoreticalRemaining,
        'returned': returnedQty,
        'lost': lostQty > 0 ? lostQty : 0,
      };

      debugPrint(
        '📊 [EMBEDDED] ${stock.productName}: chargé=${stock.loadedQty}, vendu=${stock.soldQty}, ramené=$returnedQty, perdu=${lostQty > 0 ? lostQty : 0}',
      );
    }

    // Commit batch
    await batch.commit();

    // Clôturer la tournée
    await _embeddedStockRepo.closeTour(userId, notes: notes);

    results['summary'] = {
      'totalProducts': activeStocks.length,
      'totalReturned': totalReturned,
      'totalLost': totalLost,
      'closureDate': DateTime.now(),
    };

    debugPrint('✅ [EMBEDDED] Tournée clôturée: $totalReturned unités réintégrées, $totalLost unités perdues');

    return results;
  }

  /// Récupère le résumé du stock embarqué actif
  Future<Map<String, dynamic>> getActiveStockSummary() async {
    final userId = _sessionService.currentUserId;
    if (userId == null) {
      return {'error': 'Utilisateur non connecté'};
    }

    return await _embeddedStockRepo.getEmbeddedStockSummary(userId);
  }

  /// Vérifie si le mode embarqué est actif (stock embarqué disponible)
  Future<bool> isEmbeddedModeActive() async {
    final summary = await getActiveStockSummary();
    return (summary['productCount'] ?? 0) > 0;
  }
}
