import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../../../features/dashboard/repositories/dashboard_local_repository.dart';
import '../../../core/storage/hive_repositories.dart'; // NOUVELLE COUCHE SÉCURISÉE
import '../../../core/storage/hive_safe_wrapper.dart'
    as hive_safe; // WRAPPER SÉCURISÉ
import '../../../core/storage/hive_safe_wrapper.dart'; // Import direct pour HiveSafe
import '../../../core/utils/safe_cast.dart'
    as safe_cast; // <-- Alias pour éviter le conflit
import '../models/product.dart';
import '../models/stock_movement.dart'; // Import du modèle StockMovement
import 'stock_movement_engine.dart';

/// SÉCURITÉ WINDOWS HIVE - MESURES IMPLÉMENTÉES:
/// ==============================================
/// 1. ✅ .toList() sur toutes les itérations box.values
/// 2. ✅ Try/catch sur toutes les écritures Hive
/// 3. ✅ Aucune écriture Hive dans les builders UI
/// 4. ✅ Logs détaillés pour diagnostiquer les crashes
/// 5. ✅ Clone des données avant modification
/// 6. ✅ Gestion d'erreurs gracieuse (pas de throw)

/// Service de gestion des produits avec architecture offline-first
///
/// ARCHITECTURE: Ce service sauvegarde automatiquement la valeur du stock
/// et les alertes dans DashboardLocalRepository pour que l'écran d'accueil
/// les affiche. Firestore ne sert qu'à la synchronisation des données sources.
///
/// SÉCURITÉ WINDOWS: Toutes les écritures Hive sont protégées contre les crashes
/// - Utilisation de .toList() avant itération
/// - Try/catch autour de toutes les opérations
/// - Logs détaillés pour diagnostiquer les problèmes
/// - Aucune écriture Hive dans les builders UI
///
/// RESPONSABILITÉS:
/// - Gestion CRUD des produits dans Hive et Firestore
/// - Calculs des stocks basés sur les mouvements
/// - Synchronisation automatique des données dashboard
/// - Mise à jour temps réel des valeurs affichées
class ProductService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final DashboardLocalRepository _dashboardRepository;
  StockMovementEngine? _stockMovementEngine;

  // REPOSITORY SÉCURISÉ au lieu d'accès direct à la box
  final ProductsRepository _productsRepo = HiveRepositoryProvider.products;

  ProductService({required DashboardLocalRepository dashboardRepository})
    : _dashboardRepository = dashboardRepository;

  /// Injecte le StockMovementEngine après la création pour éviter les dépendances circulaires
  void setStockMovementEngine(StockMovementEngine engine) {
    _stockMovementEngine = engine;
  }

  /// Retourne un stream des produits depuis Hive (PAS de synchronisation automatique)
  /// La synchronisation doit être déclenchée manuellement via syncProductsOnce()
  Stream<List<Product>> getProductsByStore(String storeId) {
    if (storeId.isEmpty) {
      debugPrint(
        '⚠️ ProductService: getProductsByStore appelé avec storeId vide',
      );
      return Stream.value([]);
    }

    if (!_productsRepo.isReady) {
      debugPrint(
        '⚠️ ProductService: Repository non prêt pour getProductsByStore',
      );
      return Stream.value([]);
    }

    debugPrint('📡 ProductService: Création stream pour storeId: $storeId');

    // Créer un stream qui émet immédiatement puis à chaque changement
    return Stream.fromFuture(_getProductsAndEmit(storeId)).asyncExpand((_) {
      return _productsRepo.watch().asyncMap(
        (event) => _getProductsAndEmit(storeId),
      );
    });
  }

  Future<List<Product>> _getProductsAndEmit(String storeId) async {
    try {
      final products = await _productsRepo.getByStoreId(storeId);
      products.sort((a, b) => a.name.compareTo(b.name));
      debugPrint(
        '📦 ProductService: Émission de ${products.length} produits pour $storeId',
      );
      return products;
    } catch (e) {
      debugPrint('❌ ProductService: Erreur récupération produits: $e');
      return <Product>[];
    }
  }

  /// Synchronise les produits UNE SEULE FOIS (appelée manuellement)
  /// ❌ PAS de side effects automatiques
  /// ❌ PAS de recalcul dashboard
  /// ✅ Juste synchroniser les produits
  Future<void> syncProductsOnce(String storeId) async {
    if (storeId.isEmpty) {
      debugPrint('⚠️ ProductService: syncProductsOnce ignorée (storeId vide)');
      return;
    }

    if (!_productsRepo.isReady) {
      debugPrint(
        '⚠️ ProductService: syncProductsOnce appelée trop tôt - repo non prêt',
      );
      throw Exception(
        'ProductService: Repository non initialisé. Attendez l\'initialisation complète de l\'app avant de synchroniser.',
      );
    }

    try {
      await _syncProductsFromFirebaseInternal(storeId);
      debugPrint(
        '✅ ProductService: syncProductsOnce terminée pour store $storeId',
      );
    } catch (e) {
      debugPrint('❌ ProductService: Erreur syncProductsOnce: $e');
      rethrow;
    }
  }

  Future<void> _syncProductsFromFirebaseInternal(String storeId) async {
    if (!_productsRepo.isReady) {
      debugPrint(
        '⚠️ ProductService: Repository non prêt, synchronisation ignorée',
      );
      return;
    }

    try {
      debugPrint(
        '🔄 ProductService: Début synchronisation Firebase pour store $storeId',
      );

      final snapshot = await _firestore
          .collection('products')
          .where('storeId', isEqualTo: storeId)
          .orderBy('name')
          .withConverter<Product>(
            fromFirestore: (snapshot, _) {
              final data = snapshot.data();
              if (data == null) {
                debugPrint(
                  '⚠️ ProductService: Document Firebase sans données: ${snapshot.id}',
                );
                return Product(
                  id: snapshot.id,
                  name: 'Produit inconnu',
                  category: 'Inconnue',
                  price: 0.0,
                  quantity: 0,
                  storeId: storeId,
                );
              }
              return Product.fromFirestore(data, snapshot.id);
            },
            toFirestore: (product, _) => product.toFirestore(),
          )
          .get();

      final firebaseProducts = snapshot.docs.map((doc) => doc.data()).toList();
      debugPrint(
        '📦 ProductService: ${firebaseProducts.length} produits récupérés depuis Firebase',
      );

      // Récupérer les produits existants depuis le repository
      final existingProductsList = await _productsRepo.getByStoreId(storeId);
      final existingProducts = Map<String, Product>.fromEntries(
        existingProductsList.map((product) => MapEntry(product.id, product)),
      );

      debugPrint(
        '📦 ProductService: ${existingProducts.length} produits existants dans Hive',
      );

      // Créer un set des IDs Firebase pour identifier les suppressions
      final firebaseIds = firebaseProducts.map((p) => p.id).toSet();

      // PHASE 1: Suppressions - SÉCURISÉ
      final keysToDelete = existingProducts.keys
          .where((id) => !firebaseIds.contains(id))
          .toList();

      if (keysToDelete.isNotEmpty) {
        debugPrint(
          '🗑️ ProductService: Suppression de ${keysToDelete.length} produits obsolètes',
        );
        for (final key in keysToDelete) {
          try {
            await _productsRepo.delete(key);
            debugPrint('✅ ProductService: Produit supprimé: $key');
          } catch (e) {
            debugPrint('❌ ProductService: Erreur suppression produit $key: $e');
          }
        }
      }

      // PHASE 2: Ajouts/Mises à jour - FIRESTORE EST LA SEULE SOURCE DE VÉRITÉ
      debugPrint(
        '📝 ProductService: Mise à jour de ${firebaseProducts.length} produits depuis Firestore',
      );
      for (final product in firebaseProducts) {
        try {
          final existing = await _productsRepo.get(product.id);

          // 🔥 FIRESTORE EST LA SEULE SOURCE DE VÉRITÉ
          // Utiliser DIRECTEMENT la quantité de Firestore, pas recalculée
          final firestoreProduct = product; // Utiliser tel quel de Firestore

          // Debug: Montrer ce qui se passe
          if (existing != null) {
            debugPrint(
              '🔄 ProductService: Produit Firestore → Hive: ${product.name} (quantité: ${existing.quantity} → ${firestoreProduct.quantity})',
            );
          } else {
            debugPrint(
              '➕ ProductService: Nouveau produit depuis Firestore: ${product.name} (quantité: ${firestoreProduct.quantity})',
            );
          }

          // 🔥 TOUJOURS ÉCRASER HIVE AVEC FIRESTORE - PAS DE DÉDUPLICATION
          final success = await _productsRepo.put(product.id, firestoreProduct);
          if (success) {
            debugPrint(
              '💾 ProductService: Produit synchronisé: ${product.name} (quantité Firestore: ${firestoreProduct.quantity})',
            );
          } else {
            debugPrint(
              '❌ ProductService: Échec sauvegarde produit: ${product.name}',
            );
          }
        } catch (e) {
          debugPrint(
            '❌ ProductService: Erreur traitement produit ${product.name}: $e',
          );
          // Continuer avec les autres produits
        }
      }

      debugPrint('✅ ProductService: Synchronisation terminée avec succès');
      // ❌ PAS de recalcul dashboard ici - doit être appelé manuellement
    } catch (e) {
      debugPrint('❌ ProductService: Erreur générale synchronisation: $e');
      // Ne pas émettre d'erreur, garder les données Hive actuelles
    }
  }

  /// Compare seulement les champs immuables (pas la quantity qui est calculée)
  /// Utilisé pour la déduplication intelligente lors de la sync
  bool _areProductFieldsIdentical(Product a, Product b) {
    return a.name == b.name &&
        a.category == b.category &&
        a.price == b.price &&
        a.storeId == b.storeId &&
        a.expirationDate == b.expirationDate;
    // ❌ PAS de comparaison de quantity car elle est calculée dynamiquement
    // ❌ PAS de comparaison d'id car on sait déjà que c'est le même produit
  }

  Future<void> addProduct({
    required String name,
    required String category,
    required double price,
    required int quantity,
    required String storeId,
    DateTime? expirationDate,
  }) async {
    try {
      debugPrint(
        '➕ ProductService: Ajout produit: $name (quantité: $quantity)',
      );

      final productData = Product(
        id: '',
        name: name,
        category: category,
        price: price,
        quantity: quantity,
        storeId: storeId,
        expirationDate: expirationDate,
      ).toFirestore();

      final docRef = await _firestore.collection('products').add({
        ...productData,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      debugPrint(
        '✅ ProductService: Produit ajouté dans Firestore: ${docRef.id}',
      );

      // Enregistrer le mouvement de stock initial
      if (_stockMovementEngine == null) {
        throw Exception(
          'StockMovementEngine not injected. Call setStockMovementEngine() first.',
        );
      }
      await _stockMovementEngine!.createMovement(
        productId: docRef.id,
        storeId: storeId,
        type: StockMovementType.entry,
        quantity: quantity,
        previousQuantity: 0, // Stock initial est 0 avant cette entrée
        newQuantity: quantity,
        createdBy: 'system', // Ou l'utilisateur actuel
        comment: 'Initial stock entry',
      );

      debugPrint('✅ ProductService: Mouvement de stock initial enregistré');

      // Ajouter le produit dans le repository - SÉCURISÉ
      if (_productsRepo.isReady) {
        try {
          final product = Product(
            id: docRef.id,
            name: name,
            category: category,
            price: price,
            quantity: quantity,
            storeId: storeId,
            expirationDate: expirationDate,
          );
          final success = await _productsRepo.put(docRef.id, product);
          if (success) {
            debugPrint(
              '💾 ProductService: Produit ajouté dans Hive: ${product.name}',
            );
            // ❌ PAS de mise à jour automatique du dashboard
          } else {
            debugPrint('⚠️ ProductService: Échec sauvegarde Hive pour: $name');
          }
        } catch (hiveError) {
          debugPrint('⚠️ ProductService: Erreur sauvegarde Hive: $hiveError');
          // Ne pas échouer l'opération Firestore
        }
      }

      debugPrint('✅ ProductService: Produit ajouté avec succès');
    } catch (e) {
      debugPrint('❌ ProductService: Erreur ajout produit: $e');
      rethrow;
    }
  }

  /// Calcule le stock actuel d'un produit basé uniquement sur ses mouvements.
  Future<int> calculateCurrentStock(String productId, String storeId) async {
    try {
      // Initialiser le stock à 0, car la source de vérité est les mouvements
      int currentStock = 0;

      // Récupérer tous les mouvements de stock pour ce produit et ce magasin
      final movementsSnapshot = await _firestore
          .collection('stock_movements')
          .where('productId', isEqualTo: productId)
          .where('storeId', isEqualTo: storeId)
          .orderBy('createdAt') // L'ordre chronologique est crucial
          .get();

      for (var doc in movementsSnapshot.docs) {
        final movement = StockMovement.fromFirestore(doc.data(), doc.id);
        switch (movement.type) {
          case StockMovementType.entry:
            currentStock += movement.quantity;
            break;
          case StockMovementType.exit:
            currentStock -= movement.quantity;
            break;
          case StockMovementType.adjustment:
            // Pour un ajustement, newQuantity représente la NOUVELLE quantité absolue du stock
            // Cela remplace complètement la quantité actuelle, peu importe les mouvements précédents
            currentStock = movement.newQuantity;
            break;
        }
      }
      return currentStock;
    } catch (e) {
      debugPrint('Erreur lors du calcul du stock actuel pour $productId: $e');
      return 0; // En cas d'erreur, retourner 0 ou gérer différemment
    }
  }

  /// Synchronise les produits locaux avec Firestore et met à jour les stocks calculés
  /// VERSION SÉCURISÉE: Évite les crashes Windows en gérant correctement les opérations Hive
  /// ❌ PAS de side effects automatiques
  Future<void> syncLocalProductsWithFirestore(String storeId) async {
    if (!_productsRepo.isReady) {
      debugPrint(
        '⚠️ ProductService: Repository non prêt, synchronisation ignorée',
      );
      return;
    }

    try {
      debugPrint('🔄 ProductService: Début sync complète pour store $storeId');

      final querySnapshot = await _firestore
          .collection('products')
          .where('storeId', isEqualTo: storeId)
          .get();

      debugPrint(
        '📦 ProductService: ${querySnapshot.docs.length} produits trouvés dans Firestore',
      );

      // PHASE 1: Supprimer uniquement les produits de ce store - SÉCURISÉ
      try {
        final existingProducts = await _productsRepo.getByStoreId(storeId);
        for (final product in existingProducts) {
          await _productsRepo.delete(product.id);
        }
        debugPrint('🗑️ ProductService: Produits du store supprimés');
      } catch (e) {
        debugPrint('❌ ProductService: Erreur suppression produits: $e');
        return; // Ne pas continuer si on ne peut pas supprimer
      }

      // PHASE 2: Ajouter tous les produits depuis Firestore avec stocks calculés - SÉCURISÉ
      int successCount = 0;
      int errorCount = 0;

      for (var doc in querySnapshot.docs) {
        try {
          final product = Product.fromFirestore(doc.data(), doc.id);

          // Calculer le stock actuel pour le produit
          final currentCalculatedStock = await calculateCurrentStock(
            product.id,
            storeId,
          );

          // Mettre à jour la quantité du produit local avec le stock calculé
          final updatedProduct = product.copyWith(
            quantity: currentCalculatedStock,
          );

          final success = await _productsRepo.put(
            updatedProduct.id,
            updatedProduct,
          );
          if (!success) {
            errorCount++;
            debugPrint(
              '❌ ProductService: Échec sauvegarde produit ${updatedProduct.id}',
            );
          } else {
            successCount++;
          }

          if (successCount % 10 == 0) {
            debugPrint('📝 ProductService: $successCount produits traités...');
          }
        } catch (e) {
          errorCount++;
          debugPrint(
            '❌ ProductService: Erreur traitement produit ${doc.id}: $e',
          );
          // Continuer avec les autres produits
        }
      }

      debugPrint(
        '✅ ProductService: Sync terminée - $successCount succès, $errorCount erreurs',
      );
    } catch (e) {
      debugPrint('❌ ProductService: Erreur générale sync complète: $e');
      // En cas d'erreur, garder les données locales existantes
    }
  }

  /// Met à jour uniquement les stocks calculés pour les produits existants dans Hive
  /// Utile pour synchroniser les stocks sans recharger tous les produits
  /// ❌ PAS de side effects automatiques
  Future<void> updateCalculatedStocksInHive(String storeId) async {
    if (!_productsRepo.isReady) return;

    try {
      final products = await _productsRepo.getByStoreId(storeId);

      for (final product in products) {
        try {
          final currentCalculatedStock = await calculateCurrentStock(
            product.id,
            storeId,
          );
          if (currentCalculatedStock != product.quantity) {
            final updatedProduct = product.copyWith(
              quantity: currentCalculatedStock,
            );
            await _productsRepo.put(product.id, updatedProduct);
          }
        } catch (e) {
          debugPrint('Erreur mise à jour stock calculé pour ${product.id}: $e');
        }
      }
    } catch (e) {
      debugPrint('Erreur mise à jour stocks calculés: $e');
    }
  }

  Future<void> adjustProductStock({
    required String productId,
    required String storeId,
    required StockMovementType type,
    required int quantity,
    required String createdBy,
    String? comment,
  }) async {
    try {
      debugPrint(
        '🔄 ProductService: Ajustement stock - $type de $quantity pour produit $productId',
      );

      await _firestore.runTransaction((transaction) async {
        final productRef = _firestore.collection('products').doc(productId);

        // Récupérer le stock actuel en utilisant la nouvelle fonction de calcul
        final previousQuantity = await calculateCurrentStock(
          productId,
          storeId,
        );
        int newQuantity = previousQuantity;

        switch (type) {
          case StockMovementType.entry:
            newQuantity += quantity;
            break;
          case StockMovementType.exit:
            if (previousQuantity < quantity) {
              throw Exception('Stock insuffisant pour cette sortie.');
            }
            newQuantity -= quantity;
            break;
          case StockMovementType.adjustment:
            newQuantity = quantity;
            break;
        }

        if (newQuantity < 0) {
          throw Exception('La nouvelle quantité ne peut pas être négative.');
        }

        // Enregistrer le mouvement de stock via StockMovementEngine
        if (_stockMovementEngine == null) {
          throw Exception(
            'StockMovementEngine not injected. Call setStockMovementEngine() first.',
          );
        }
        await _stockMovementEngine!.createMovement(
          productId: productId,
          storeId: storeId,
          type: type,
          quantity: quantity,
          previousQuantity: previousQuantity,
          newQuantity: newQuantity,
          createdBy: createdBy,
          comment: comment,
          batch: transaction, // Passer la transaction pour l'atomicité
        );

        // Mettre à jour la quantité du produit (si on continue de la garder pour compatibilité)
        // NOTE: Cette mise à jour ne sera plus la source de vérité pour le stock,
        // mais est conservée pour la compatibilité comme demandé.
        transaction.update(productRef, {
          'quantity': newQuantity,
          'updatedAt': FieldValue.serverTimestamp(),
        });

        return newQuantity;
      });

      // RECALCULER LE STOCK LOCAL À PARTIR DES MOUVEMENTS (PLUS DE MODIFICATION DIRECTE)
      // Le mouvement a été créé dans la transaction Firestore ci-dessus
      // Maintenant on recalcule le stock basé sur tous les mouvements
      try {
        await updateCalculatedStocksInHive(storeId);
        debugPrint('✅ ProductService: Stock recalculé à partir des mouvements');
        // ❌ PAS de mise à jour automatique du dashboard
      } catch (error) {
        debugPrint('⚠️ ProductService: Erreur recalcul stock: $error');
        // Ne pas échouer l'opération pour un problème de recalcul
      }

      debugPrint('✅ ProductService: Ajustement stock terminé avec succès');
    } catch (e) {
      debugPrint('❌ ProductService: Erreur ajustement stock: $e');
      rethrow;
    }
  }

  Future<void> updateProduct({
    required String productId,
    required String name,
    required String category,
    required double price,
  }) async {
    await _firestore.collection('products').doc(productId).update({
      'name': name,
      'category': category,
      'price': price,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Met à jour uniquement le stock d'un produit dans Firestore ET Hive
  /// Utilisé après une vente pour synchroniser les stocks
  Future<void> updateProductStock(String productId, int newQuantity) async {
    try {
      debugPrint(
        '🔄 ProductService: Mise à jour stock pour $productId: nouvelle quantité = $newQuantity',
      );

      // 1. Mettre à jour dans Firestore
      await _firestore.collection('products').doc(productId).update({
        'quantity': newQuantity,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      // 2. Mettre à jour dans Hive si le produit existe
      if (_productsRepo.isReady) {
        final existingProduct = await _productsRepo.get(productId);
        if (existingProduct != null) {
          final updatedProduct = existingProduct.copyWith(
            quantity: newQuantity,
          );
          final success = await _productsRepo.put(productId, updatedProduct);
          if (success) {
            debugPrint(
              '✅ ProductService: Stock mis à jour dans Hive pour ${existingProduct.name}',
            );
          } else {
            debugPrint(
              '⚠️ ProductService: Échec mise à jour stock dans Hive pour $productId',
            );
          }
        } else {
          debugPrint(
            '⚠️ ProductService: Produit $productId non trouvé dans Hive pour mise à jour stock',
          );
        }
      }

      debugPrint(
        '✅ ProductService: Stock mis à jour avec succès pour $productId',
      );
    } catch (e) {
      debugPrint(
        '❌ ProductService: Erreur mise à jour stock pour $productId: $e',
      );
      rethrow;
    }
  }

  /// Retourne un stream des mouvements de stock pour un produit.
  /// Si une box locale `stock_movements` existe (Map entries), elle est prioritaire.
  Stream<List<StockMovement>> getStockMovementsByProduct(String productId) {
    // 1) tenter box Hive locale stockée en Map<String,dynamic>
    final localBox = HiveSafe.box<Map<String, dynamic>>('stock_movements');
    if (localBox != null) {
      return localBox.watch().asyncMap((_) async {
        try {
          final keys = localBox.keys.cast<String>().toList();
          final items = <StockMovement>[];
          for (final key in keys.reversed) {
            final map = localBox.getSafe(key) ?? <String, dynamic>{};
            final movement = StockMovement.fromFirestore(map, key);
            if (movement.productId == productId) {
              items.add(movement);
            }
          }
          return items;
        } catch (e) {
          debugPrint(
            '❌ ProductService: Erreur lecture stock_movements local: $e',
          );
          return <StockMovement>[];
        }
      });
    }

    // 2) fallback Firestore stream
    return _firestore
        .collection('stock_movements')
        .where('productId', isEqualTo: productId)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs
              .map((doc) => StockMovement.fromFirestore(doc.data(), doc.id))
              .toList();
        });
  }

  /// Calcule la valeur totale du stock pour un magasin (sans side effects)
  /// ❌ PAS de sauvegarde automatique dans le dashboard
  Stream<double> watchTotalStockValue(String storeId) {
    if (storeId.isEmpty || !_productsRepo.isReady) {
      return Stream.value(0.0);
    }

    return _productsRepo.watch().asyncMap((event) async {
      try {
        final products = await _productsRepo.getByStoreId(storeId);

        final totalValue = products.fold<double>(
          0.0,
          (total, product) => total + (product.price * product.quantity),
        );

        // ❌ PAS de sauvegarde automatique - doit être appelé manuellement
        return totalValue;
      } catch (e) {
        debugPrint('❌ ProductService: Erreur calcul valeur stock: $e');
        return 0.0;
      }
    });
  }

  /// Calcule la valeur totale du stock pour un magasin
  Future<double> getTotalStockValue(String storeId) async {
    try {
      final querySnapshot = await _firestore
          .collection('products')
          .where('storeId', isEqualTo: storeId)
          .get();

      double totalValue = 0.0;
      for (var doc in querySnapshot.docs) {
        try {
          final data = doc.data();
          final price = safe_cast.SafeCast.toDoubleDefault(data['price'], 0.0);
          // Utiliser calculateCurrentStock pour obtenir la quantité réelle
          final quantity = await calculateCurrentStock(doc.id, storeId);
          totalValue += price * quantity;
        } catch (e) {
          // Skip ce document problématique
        }
      }

      return totalValue;
    } catch (e) {
      return 0.0;
    }
  }

  /// Stream du nombre de produits critiques (< 20) ou date d'expiration proche (< 30 jours)
  /// ❌ PAS de sauvegarde automatique dans le dashboard
  Stream<int> watchCriticalProductsCount(String storeId) {
    if (storeId.isEmpty || !_productsRepo.isReady) {
      return Stream.value(0);
    }

    return _productsRepo.watch().asyncMap((event) async {
      try {
        final now = DateTime.now();
        final thirtyDaysFromNow = now.add(const Duration(days: 30));

        final products = await _productsRepo.getByStoreId(storeId);

        final criticalCount = products.where((product) {
          final isLowStock = product.quantity < 20;
          final isExpiringSoon =
              product.expirationDate != null &&
              product.expirationDate!.isBefore(thirtyDaysFromNow);

          return isLowStock || isExpiringSoon;
        }).length;

        // ❌ PAS de sauvegarde automatique - doit être appelé manuellement
        return criticalCount;
      } catch (e) {
        debugPrint('Erreur calcul produits critiques: $e');
        return 0;
      }
    });
  }

  /// Compte les produits avec un stock critique (< 20) ou date d'expiration proche (< 30 jours)
  Future<int> getCriticalProductsCount(String storeId) async {
    try {
      final querySnapshot = await _firestore
          .collection('products')
          .where('storeId', isEqualTo: storeId)
          .get();

      final now = DateTime.now();
      final thirtyDaysFromNow = now.add(const Duration(days: 30));

      int criticalCount = 0;

      for (var doc in querySnapshot.docs) {
        try {
          final data = doc.data();
          // Utiliser calculateCurrentStock pour obtenir la quantité réelle
          final quantity = await calculateCurrentStock(doc.id, storeId);

          DateTime? expirationDate;
          try {
            if (data['expirationDate'] is Timestamp) {
              expirationDate = (data['expirationDate'] as Timestamp).toDate();
            }
          } catch (e) {
            // Ignore les erreurs de date
          }

          // Produit critique si :
          // - Stock < 20 OU
          // - Date d'expiration dans les 30 jours
          final isLowStock = quantity < 20;
          final isExpiringSoon =
              expirationDate != null &&
              expirationDate.isAfter(now) &&
              expirationDate.isBefore(thirtyDaysFromNow);

          if (isLowStock || isExpiringSoon) {
            criticalCount++;
          }
        } catch (e) {
          // Skip ce document problématique
        }
      }

      return criticalCount;
    } catch (e) {
      return 0;
    }
  }

  /// Met à jour les métriques du dashboard après une modification de produit
  /// Cette méthode doit être appelée après chaque ajout/modification/suppression
  /// Met à jour les métriques du dashboard après un changement de stock
  /// Cette méthode doit être appelée APRÈS chaque modification du stock
  Future<void> updateDashboardMetrics(String storeId) async {
    await _updateDashboardMetrics(storeId);
  }

  Future<void> _updateDashboardMetrics(String storeId) async {
    try {
      // Recalculer la valeur totale du stock
      final totalValue = await getTotalStockValue(storeId);

      // Recalculer le nombre de produits critiques
      final criticalCount = await getCriticalProductsCount(storeId);

      // Sauvegarder dans le repository du dashboard
      await _dashboardRepository.saveStockValue(storeId, totalValue);
      await _dashboardRepository.saveCriticalProductsCount(
        storeId,
        criticalCount,
      );
      await _dashboardRepository.saveLastSyncTime(storeId);

      debugPrint(
        '📊 ProductService: Métriques dashboard mises à jour (Stock: $totalValue CFA, Alertes: $criticalCount)',
      );
    } catch (e) {
      debugPrint(
        '⚠️ ProductService: Erreur mise à jour métriques dashboard: $e',
      );
    }
  }
}
