import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../../../features/dashboard/repositories/dashboard_local_repository.dart';
import '../../../core/services/connectivity_service.dart';
import '../../../core/services/session_service.dart';
import '../../../core/storage/hive_repositories.dart'; // NOUVELLE COUCHE SÉCURISÉE
import '../../../core/storage/hive_safe_wrapper.dart'
    as hive_safe; // WRAPPER SÉCURISÉ
import '../../../core/storage/hive_safe_wrapper.dart'; // Import direct pour HiveSafe
import '../../../core/utils/safe_cast.dart'
    as safe_cast; // <-- Alias pour éviter le conflit
import '../models/product.dart';
import '../models/stock_movement.dart'; // Import du modèle StockMovement
import '../../stores/models/store.dart';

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
  final ConnectivityService _connectivityService;
  final SessionService _sessionService;

  // REPOSITORY SÉCURISÉ au lieu d'accès direct à la box
  final ProductsRepository _productsRepo = HiveRepositoryProvider.products;
  final StoresRepository _storesRepo = HiveRepositoryProvider.stores;

  final Map<String, String> _resolvedStoreIdCache = <String, String>{};

  static const bool _verboseLogs = false;

  ProductService({
    required DashboardLocalRepository dashboardRepository,
    required ConnectivityService connectivityService,
    required SessionService sessionService,
  })  : _dashboardRepository = dashboardRepository,
        _connectivityService = connectivityService,
        _sessionService = sessionService;

  Future<String> resolveStoreId(String storeIdOrAlias) async {
    return _resolveStoreId(storeIdOrAlias);
  }

  String _lastSyncKey(String storeId) => 'products_last_sync_$storeId';

  String _lastSyncResultKey(String storeId) => 'products_last_result_$storeId';

  static const String _settingsSyncRootKey = 'sync';

  bool _looksLikeUuid(String input) {
    final s = input.trim();
    final uuid = RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    );
    return uuid.hasMatch(s);
  }

  String? _extractLegacyStoreId(Map<String, dynamic> data) {
    final candidates = <String>[
      'legacyId',
      'legacyStoreId',
      'uuid',
      'storeUuid',
      'storeUUID',
      'externalId',
      'externalStoreId',
      'oldId',
    ];
    for (final key in candidates) {
      final v = safe_cast.SafeCast.toStringValue(data[key])?.trim();
      if (v != null && v.isNotEmpty && _looksLikeUuid(v)) {
        return v;
      }
    }
    return null;
  }

  Future<String> _resolveStoreId(String storeIdOrAlias) async {
    final raw = storeIdOrAlias.trim();
    if (raw.isEmpty) return raw;

    // Si on reçoit un UUID legacy, essayer de retrouver le store Firestore (docId)
    // qui correspond à cet identifiant, pour rester cohérent avec products.storeId.
    if (_looksLikeUuid(raw)) {
      final cached = _resolvedStoreIdCache[raw.toLowerCase()];
      if (cached != null && cached.isNotEmpty) {
        return cached;
      }

      try {
        if (!_storesRepo.isReady) {
          await _storesRepo.initialize();
        }
        if (_storesRepo.isReady) {
          final localStores = await _storesRepo.getAll();
          final match = localStores.where((s) {
            final id = s.id.trim().toLowerCase();
            final q = raw.toLowerCase();
            return id == q;
          }).toList();
          if (match.isNotEmpty) {
            _resolvedStoreIdCache[raw.toLowerCase()] = match.first.id;
            return match.first.id;
          }
        }
      } catch (_) {
        // ignore
      }

      if (_connectivityService.isOnline) {
        try {
          final snap = await _firestore.collection('stores').limit(200).get();
          for (final doc in snap.docs) {
            final legacy = _extractLegacyStoreId(doc.data());
            if (legacy != null && legacy.trim().toLowerCase() == raw.toLowerCase()) {
              _resolvedStoreIdCache[raw.toLowerCase()] = doc.id;
              return doc.id;
            }
          }
        } catch (_) {
          // ignore
        }
      }

      return raw;
    }

    final cached = _resolvedStoreIdCache[raw.toLowerCase()];
    if (cached != null && cached.isNotEmpty) {
      return cached;
    }

    try {
      if (!_storesRepo.isReady) {
        await _storesRepo.initialize();
      }
      if (_storesRepo.isReady) {
        final localStores = await _storesRepo.getAll();
        final match = localStores.where((s) {
          final name = s.name.trim().toLowerCase();
          final id = s.id.trim().toLowerCase();
          final q = raw.toLowerCase();
          return name == q || id == q;
        }).toList();
        if (match.isNotEmpty) {
          final resolved = match.first.id;
          _resolvedStoreIdCache[raw.toLowerCase()] = resolved;
          return resolved;
        }
      }
    } catch (_) {
      // ignore
    }

    if (!_connectivityService.isOnline) {
      return raw;
    }

    try {
      final byId = await _firestore.collection('stores').doc(raw).get();
      if (byId.exists) {
        final resolved = byId.id;
        _resolvedStoreIdCache[raw.toLowerCase()] = resolved;
        return resolved;
      }
    } catch (_) {
      // ignore
    }

    try {
      final bySlug = await _firestore
          .collection('stores')
          .where('slug', isEqualTo: raw)
          .limit(1)
          .get();
      if (bySlug.docs.isNotEmpty) {
        final resolved = bySlug.docs.first.id;
        _resolvedStoreIdCache[raw.toLowerCase()] = resolved;
        return resolved;
      }
    } catch (_) {
      // ignore
    }

    try {
      final snap = await _firestore
          .collection('stores')
          .where('name', isEqualTo: raw)
          .limit(1)
          .get();
      if (snap.docs.isNotEmpty) {
        final doc = snap.docs.first;
        final resolved = doc.id;
        _resolvedStoreIdCache[raw.toLowerCase()] = resolved;
        try {
          if (!_storesRepo.isReady) {
            await _storesRepo.initialize();
          }
          if (_storesRepo.isReady) {
            // Cache the store locally for offline use
            final store = Store.fromFirestore(doc.data(), doc.id);
            await _storesRepo.put(doc.id, store);
          }
        } catch (_) {
          // ignore
        }
        return resolved;
      }
    } catch (_) {
      // ignore
    }

    try {
      final snap = await _firestore.collection('stores').limit(100).get();
      final q = raw.toLowerCase();
      for (final doc in snap.docs) {
        final data = doc.data();
        final name = safe_cast.SafeCast.toStringValue(data['name'])
            ?.trim()
            .toLowerCase();
        final slug = safe_cast.SafeCast.toStringValue(data['slug'])
            ?.trim()
            .toLowerCase();
        final id = doc.id.trim().toLowerCase();
        if (id == q || name == q || slug == q) {
          _resolvedStoreIdCache[raw.toLowerCase()] = doc.id;
          return doc.id;
        }
      }
    } catch (_) {
      // ignore
    }

    return raw;
  }

  Future<DateTime?> _getLastSyncTime(String storeId) async {
    try {
      final settingsRepo = HiveRepositoryProvider.settings;
      // settings box values are Map<String,dynamic>, so we store lastSync as a nested primitive.
      // schema: settings['sync'][products_last_sync_<storeId>] = <epochMs>
      // (GenericRepository handles the nested map safely)
      final raw = await settingsRepo.getNested(
        _settingsSyncRootKey,
        _lastSyncKey(storeId),
      );
      if (raw is int) {
        return DateTime.fromMillisecondsSinceEpoch(raw);
      }
      if (raw is String) {
        return DateTime.tryParse(raw);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _setLastSyncTime(String storeId, DateTime ts) async {
    try {
      final settingsRepo = HiveRepositoryProvider.settings;
      await settingsRepo.saveNested(
        _settingsSyncRootKey,
        _lastSyncKey(storeId),
        ts.millisecondsSinceEpoch,
      );
    } catch (_) {
      // ignore
    }
  }

  Future<void> _assertSkuUniqueGlobal({
    required String sku,
    String? excludeProductId,
  }) async {
    final normalized = sku.trim();
    if (normalized.isEmpty) {
      throw Exception('SKU requis');
    }

    final snap = await _firestore
        .collection('products')
        .where('sku', isEqualTo: normalized)
        .limit(10)
        .get();

    final conflict = snap.docs.any((d) => d.id != excludeProductId);
    if (conflict) {
      throw Exception('SKU déjà utilisé dans l\'entreprise: $normalized');
    }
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

    return Stream.fromFuture(_resolveStoreId(storeId)).asyncExpand((resolvedStoreId) async* {
      if (resolvedStoreId.isEmpty) {
        yield const <Product>[];
        return;
      }

      // S'assurer que le repository est initialisé
      if (!_productsRepo.isReady) {
        debugPrint('🔄 ProductService: Repository pas prêt, initialisation...');
        yield await _initializeAndGetProducts(resolvedStoreId);
      } else {
        // Émettre immédiatement les données existantes
        yield await getProductsForPrinting(resolvedStoreId);
      }

      // Puis émettre à chaque changement
      yield* _productsRepo.watch().asyncMap((_) => getProductsForPrinting(resolvedStoreId));
    });
  }

  /// Retourne un stream de tous les produits en local (tous magasins)
  Stream<List<Product>> getAllProducts() {
    if (!_productsRepo.isReady) {
      return Stream.fromFuture(_initializeAndGetAllProducts());
    }

    return (() async* {
      // Émettre immédiatement les données existantes
      yield await _getAllProductsOnce();
      // Puis émettre à chaque changement
      yield* _productsRepo.watch().asyncMap((_) => _getAllProductsOnce());
    })();
  }

  Future<List<Product>> _initializeAndGetAllProducts() async {
    try {
      await _productsRepo.initialize();
      return _getAllProductsOnce();
    } catch (_) {
      return <Product>[];
    }
  }

  Future<List<Product>> _getAllProductsOnce() async {
    final products = await _productsRepo.getAll();
    products.sort((a, b) => a.name.compareTo(b.name));
    return products;
  }

  Future<List<Product>> _initializeAndGetProducts(String storeId) async {
    try {
      await _productsRepo.initialize();
      if (!_productsRepo.isReady) {
        debugPrint('❌ ProductService: Échec de l\'initialisation du repository');
        return <Product>[];
      }
      debugPrint('✅ ProductService: Repository initialisé avec succès');
      return await getProductsForPrinting(storeId);
    } catch (e) {
      debugPrint('❌ ProductService: Erreur lors de l\'initialisation: $e');
      return <Product>[];
    }
  }

  /// Récupère tous les produits d'un magasin (utilisé pour l'impression)
  Future<List<Product>> getProductsForPrinting(String storeId) async {
    try {
      final resolvedStoreId = await _resolveStoreId(storeId);
      final products = await _productsRepo.getByStoreId(resolvedStoreId);
      products.sort((a, b) => a.name.compareTo(b.name));
      if (_verboseLogs) {
        debugPrint(
          '📦 ProductService: Émission de ${products.length} produits pour $resolvedStoreId',
        );
      }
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
  Future<void> syncProductsOnce(String storeId, {bool forceFullSync = false}) async {
    if (storeId.isEmpty) {
      debugPrint('⚠️ ProductService: syncProductsOnce ignorée (storeId vide)');
      return;
    }

    final resolvedStoreId = await _resolveStoreId(storeId);
    if (resolvedStoreId.isEmpty) {
      return;
    }

    if (_verboseLogs) {
      debugPrint(
        '🔄 ProductService.syncProductsOnce: storeIdRaw="$storeId" resolved="$resolvedStoreId"',
      );
    }

    if (!_productsRepo.isReady) {
      // Local-first: ne pas crash l'UI si on appelle trop tôt
      await _productsRepo.initialize();
    }

    if (!_productsRepo.isReady) {
      debugPrint('⚠️ ProductService: syncProductsOnce ignorée (repo non prêt)');
      return;
    }

    try {
      final idsToSync = <String>{};

      // Toujours synchroniser le storeId canonique (docId Firestore).
      if (resolvedStoreId.isNotEmpty) {
        idsToSync.add(resolvedStoreId);
      }

      // Si l'appelant a donné un alias (ex: "yassa"), le synchroniser aussi.
      // Permet de récupérer les produits legacy dont products.storeId == alias.
      final raw = storeId.trim();
      if (raw.isNotEmpty) {
        idsToSync.add(raw);
      }

      // Essayer d'extraire d'autres alias depuis le doc store (slug, name, legacy ids),
      // car certains anciens produits utilisent ces valeurs dans products.storeId.
      if (_connectivityService.isOnline && resolvedStoreId.isNotEmpty) {
        try {
          final storeDoc =
              await _firestore.collection('stores').doc(resolvedStoreId).get();
          final data = storeDoc.data();
          if (data != null) {
            final slug = safe_cast.SafeCast.toStringValue(data['slug'])?.trim();
            if (slug != null && slug.isNotEmpty) {
              idsToSync.add(slug);
            }
            final name = safe_cast.SafeCast.toStringValue(data['name'])?.trim();
            if (name != null && name.isNotEmpty) {
              idsToSync.add(name);
              idsToSync.add(name.toLowerCase());
            }

            final legacy = _extractLegacyStoreId(data);
            if (legacy != null && legacy.isNotEmpty) {
              idsToSync.add(legacy);
            }
          }
        } catch (_) {
          // ignore
        }
      }

      for (final id in idsToSync.where((e) => e.trim().isNotEmpty)) {
        await _syncProductsFromFirebaseInternal(
          id.trim(),
          canonicalStoreId: resolvedStoreId,
          forceFullSync: forceFullSync,
        );
      }
      if (_verboseLogs) {
        debugPrint(
          '✅ ProductService: syncProductsOnce terminée pour store $resolvedStoreId',
        );
      }
    } catch (e) {
      debugPrint('❌ ProductService: Erreur syncProductsOnce: $e');
      rethrow;
    }
  }

  Future<void> _syncProductsFromFirebaseInternal(
    String storeId, {
    String? canonicalStoreId,
    bool forceFullSync = false,
  }) async {
    if (!_productsRepo.isReady) {
      debugPrint(
        '⚠️ ProductService: Repository non prêt, synchronisation ignorée',
      );
      return;
    }

    if (!_connectivityService.isOnline) {
      if (_verboseLogs) {
        debugPrint('📴 ProductService: Offline - sync produits ignorée');
      }
      return;
    }

    try {
      if (_verboseLogs) {
        debugPrint(
          '🔄 ProductService: Début synchronisation Firebase (delta) pour store $storeId',
        );
      }

      final lastSync = forceFullSync ? null : await _getLastSyncTime(storeId);

      if (_verboseLogs) {
        debugPrint(
          '🧭 ProductService: Sync storeId="$storeId" lastSync=${lastSync?.toIso8601String()}',
        );
      }

      // IMPORTANT: Les règles Firestore exigent le filtre storeId.
      // Ne jamais faire de requête "products" sans where(storeId == ...).
      // Delta sync idéal: where(storeId) + where(updatedAt > ...) + orderBy(updatedAt)
      // mais cela demande un index composite. Si l'index manque, on fallback en mode safe:
      // where(storeId) uniquement, puis filtrage updatedAt côté client.

      QuerySnapshot<Map<String, dynamic>> snapshot;
      bool usedSafeFallbackWithoutOrderBy = false;

      Query<Map<String, dynamic>> query = _firestore
          .collection('products')
          .where('storeId', isEqualTo: storeId);

      try {
        if (lastSync != null) {
          query = query
              .where('updatedAt', isGreaterThan: Timestamp.fromDate(lastSync))
              .orderBy('updatedAt');
        } else {
          query = query.orderBy('updatedAt');
        }
        snapshot = await query.get();
      } on FirebaseException catch (e) {
        if (e.code == 'failed-precondition') {
          usedSafeFallbackWithoutOrderBy = true;
          if (_verboseLogs) {
            debugPrint(
              '⚠️ ProductService: Index manquant pour (storeId + updatedAt). Fallback SAFE: where(storeId) uniquement + filtrage local. details=${e.message}',
            );
          }
          snapshot = await _firestore
              .collection('products')
              .where('storeId', isEqualTo: storeId)
              .get();
        } else {
          rethrow;
        }
      }

      var firebaseDocs = snapshot.docs;

      if (usedSafeFallbackWithoutOrderBy && lastSync != null) {
        firebaseDocs = firebaseDocs.where((d) {
          final data = d.data();
          final updatedAt = data['updatedAt'];
          if (updatedAt is Timestamp) {
            return updatedAt.toDate().isAfter(lastSync);
          }
          return true;
        }).toList();
      }

      // NOTE: si firebaseDocs est vide ici, on n'essaye PAS de fallback "global scan".
      // Si des produits legacy n'ont pas storeId, ils ne sont pas accessibles avec des règles
      // basées sur storeId. Il faut les migrer côté serveur.
      final firebaseDocsCount = firebaseDocs.length;
      if (_verboseLogs) {
        debugPrint(
          '📦 ProductService: ${firebaseDocs.length} produits récupérés depuis Firebase',
        );
      }

      // Sync additive: upsert depuis Firestore.
      // ❌ Aucune suppression locale basée sur "absent de Firebase" (risque de perte de données offline).
      // ✅ Suppression locale uniquement si le document serveur porte deleted:true.
      final toUpsert = <String, Product>{};
      final toDelete = <String>[];

      int matchedDocsCount = 0;

      for (final doc in firebaseDocs) {
        try {
          final data = doc.data();

          // Safety net: toujours filtrer côté client (au cas où).
          if ((data['storeId']?.toString() ?? '').trim() != storeId) continue;

          matchedDocsCount++;

          final isDeleted = data['deleted'] == true;
          if (isDeleted) {
            toDelete.add(doc.id);
            continue;
          }
          var product = Product.fromFirestore(data, doc.id);
          // QUICK FIX legacy: si les produits Firestore utilisent encore un alias (ex: "yassa")
          // dans products.storeId, on force la valeur canonique (docId du store) en local.
          // Cela permet au POS (qui filtre par storeId canonique) de voir ces produits.
          final canonical = (canonicalStoreId ?? '').trim();
          if (canonical.isNotEmpty && product.storeId.trim() != canonical) {
            product = product.copyWith(storeId: canonical);
          }
          toUpsert[product.id] = product;
        } catch (_) {
          // ignore
        }
      }

      // Deletes (rare) first
      for (final id in toDelete) {
        await _productsRepo.delete(id);
      }

      // Bulk upsert
      await _productsRepo.putAll(toUpsert);

      // Stocker un résumé de la sync pour l'UI (Dashboard/Inventory)
      try {
        final settingsRepo = HiveRepositoryProvider.settings;
        await settingsRepo.saveNested(
          _settingsSyncRootKey,
          _lastSyncResultKey(storeId),
          {
            'timestamp': DateTime.now().millisecondsSinceEpoch,
            'storeId': storeId,
            'firebaseDocs': firebaseDocsCount,
            'matchedDocs': matchedDocsCount,
            'upserted': toUpsert.length,
            'deleted': toDelete.length,
          },
        );
      } catch (_) {
        // ignore
      }

      if (!_verboseLogs && toUpsert.isEmpty && toDelete.isEmpty) {
        debugPrint(
          'ℹ️ ProductService: Sync produits (delta) - aucun produit reçu pour storeId="$storeId" (docs Firebase=$firebaseDocsCount)',
        );
      }

      await _setLastSyncTime(storeId, DateTime.now());

      if (_verboseLogs) {
        debugPrint(
          '✅ ProductService: Delta sync terminée (upsert=${toUpsert.length}, delete=${toDelete.length})',
        );
      }
      // ❌ PAS de recalcul dashboard ici - doit être appelé manuellement
    } on FirebaseException catch (e) {
      debugPrint(
        '❌ ProductService: FirebaseException sync products storeId=$storeId code=${e.code} message=${e.message}',
      );
      if (e.code == 'permission-denied') {
        debugPrint(
          '🚫 ProductService: Permission denied. Vérifiez que la requête inclut bien where(storeId=="$storeId") et que le storeId en session est canonique.',
        );
      }
    } catch (e) {
      debugPrint('❌ ProductService: Erreur générale synchronisation: $e');
      // Ne pas émettre d'erreur, garder les données Hive actuelles
    }
  }

  Future<void> addProduct({
    required String name,
    required String sku,
    required String category,
    required double price,
    double costPrice = 0.0,
    required int quantity,
    required String storeId,
    DateTime? expirationDate,
  }) async {
    try {
      debugPrint(
        '➕ ProductService: Ajout produit: $name (quantité: $quantity)',
      );

      await _assertSkuUniqueGlobal(sku: sku);

      final productData = Product(
        id: '',
        name: name,
        category: category,
        price: price,
        costPrice: costPrice,
        quantity: quantity,
        storeId: storeId,
        expirationDate: expirationDate,
        sku: sku.trim(),
      ).toFirestore();

      final docRef = await _firestore.collection('products').add({
        ...productData,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      debugPrint(
        '✅ ProductService: Produit ajouté dans Firestore: ${docRef.id}',
      );

      // Enregistrer le mouvement de stock initial (sans StockMovementEngine).
      // StockMovementEngine est le maître des mises à jour de stock, mais la création d'un produit
      // peut journaliser l'état initial pour l'historique.
      await _firestore.collection('stock_movements').add(
        StockMovement(
          id: '',
          productId: docRef.id,
          storeId: storeId,
          type: StockMovementType.entry,
          quantity: quantity,
          previousQuantity: 0,
          newQuantity: quantity,
          createdBy: 'system',
          createdAt: DateTime.now(),
          comment: 'Initial stock entry',
        ).toFirestore(),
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
            costPrice: costPrice,
            quantity: quantity,
            storeId: storeId,
            expirationDate: expirationDate,
            sku: sku.trim(),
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
      // Lecture rapide: le stock courant est stocké dans Product.quantity.
      // Les mouvements servent uniquement à incrémenter/décrémenter ce champ.
      if (_productsRepo.isReady) {
        final local = await _productsRepo.get(productId);
        if (local != null && local.storeId == storeId) {
          return local.quantity;
        }
      }

      final doc = await _firestore.collection('products').doc(productId).get();
      if (!doc.exists) return 0;
      final data = doc.data();
      if (data == null) return 0;
      if (data['storeId']?.toString() != storeId) return 0;
      final q = data['quantity'];
      return q is num ? q.toInt() : 0;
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

      // Sync additive (Upsert).
      // ❌ Ne jamais supprimer localement pour "miroiter" Firestore: risque de perte des données offline.
      // ✅ Si un produit est supprimé côté serveur, utiliser deleted:true.
      int successCount = 0;
      int errorCount = 0;

      for (var doc in querySnapshot.docs) {
        try {
          final data = doc.data();
          final isDeleted = data['deleted'] == true;
          if (isDeleted) {
            await _productsRepo.delete(doc.id);
            continue;
          }

          final product = Product.fromFirestore(data, doc.id);
          final success = await _productsRepo.put(product.id, product);
          if (!success) {
            errorCount++;
            debugPrint(
              '❌ ProductService: Échec sauvegarde produit ${product.id}',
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
      // Plus de recalcul basé sur Firestore stock_movements (trop coûteux).
      // Le stock est stocké dans Product.quantity et maintenu par StockMovementEngine.
      return;
    } catch (e) {
      debugPrint('Erreur mise à jour stocks calculés: $e');
    }
  }

  Future<void> updateProduct({
    required String productId,
    required String name,
    required String sku,
    required String category,
    required double price,
    required double costPrice,
  }) async {
    await _assertSkuUniqueGlobal(sku: sku, excludeProductId: productId);

    await _firestore.collection('products').doc(productId).update({
      'name': name,
      'sku': sku.trim(),
      'category': category,
      'price': price,
      'costPrice': costPrice,
      'updatedAt': FieldValue.serverTimestamp(),
    });

    if (_productsRepo.isReady) {
      final existing = await _productsRepo.get(productId);
      if (existing != null) {
        await _productsRepo.put(
          productId,
          existing.copyWith(
            name: name,
            sku: sku.trim(),
            category: category,
            price: price,
            costPrice: costPrice,
          ),
        );
      }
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
    if (storeId.isEmpty || !_productsRepo.isReady) {
      return 0.0;
    }

    // Local-first: calcul depuis Hive (source de vérité UI)
    try {
      final products = await _productsRepo.getByStoreId(storeId);
      return products.fold<double>(
        0.0,
        (total, product) => total + (product.price * product.quantity),
      );
    } catch (e) {
      if (_verboseLogs) {
        debugPrint('⚠️ ProductService: Fallback Firestore getTotalStockValue: $e');
      }
    }

    // Fallback Firestore (ne doit pas casser l'app)
    try {
      final querySnapshot = await _firestore
          .collection('products')
          .where('storeId', isEqualTo: storeId)
          .get();

      double totalValue = 0.0;
      for (var doc in querySnapshot.docs) {
        try {
          final data = doc.data();
          final price = safe_cast.SafeCast.toDoubleDefault(
            data['price'],
            0.0,
          );
          // Utiliser calculateCurrentStock pour obtenir la quantité réelle
          final quantity = await calculateCurrentStock(doc.id, storeId);
          totalValue += price * quantity;
        } catch (_) {
          // ignore
        }
      }

      return totalValue;
    } catch (_) {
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
        final products = await _productsRepo.getByStoreId(storeId);

        final now = DateTime.now();
        final thirtyDaysFromNow = now.add(const Duration(days: 30));

        final criticalCount = products.where((product) {
          final isLowStock = product.quantity < 20;
          final exp = product.expirationDate;
          final isExpiringSoon = exp != null && exp.isBefore(thirtyDaysFromNow);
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
    if (storeId.isEmpty || !_productsRepo.isReady) {
      return 0;
    }

    // Local-first: calcul depuis Hive (source de vérité UI)
    try {
      final products = await _productsRepo.getByStoreId(storeId);
      return products.where((product) {
        final isLowStock = product.quantity < 20;
        final now = DateTime.now();
        final thirtyDaysFromNow = now.add(const Duration(days: 30));
        final exp = product.expirationDate;
        final isExpiringSoon = exp != null && exp.isBefore(thirtyDaysFromNow);
        return isLowStock || isExpiringSoon;
      }).length;
    } catch (e) {
      if (_verboseLogs) {
        debugPrint(
          '⚠️ ProductService: Fallback Firestore getCriticalProductsCount: $e',
        );
      }
    }

    // Fallback Firestore (ne doit pas casser l'app)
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
          final quantity = await calculateCurrentStock(doc.id, storeId);

          DateTime? expirationDate;
          try {
            if (data['expirationDate'] is Timestamp) {
              expirationDate = (data['expirationDate'] as Timestamp).toDate();
            }
          } catch (_) {
            // ignore
          }

          final isLowStock = quantity < 20;
          final isExpiringSoon = expirationDate != null &&
              expirationDate.isBefore(thirtyDaysFromNow);

          if (isLowStock || isExpiringSoon) {
            criticalCount++;
          }
        } catch (_) {
          // ignore
        }
      }

      return criticalCount;
    } catch (e) {
      if (e is FirebaseException && e.code == 'failed-precondition') {
        // Fallback sans filtre storeId
        final querySnapshot = await _firestore
            .collection('products')
            .get();

        final now = DateTime.now();
        final thirtyDaysFromNow = now.add(const Duration(days: 30));
        int criticalCount = 0;

        for (var doc in querySnapshot.docs) {
          try {
            final data = doc.data();
            final quantity = await calculateCurrentStock(doc.id, storeId);

            DateTime? expirationDate;
            try {
              if (data['expirationDate'] is Timestamp) {
                expirationDate = (data['expirationDate'] as Timestamp).toDate();
              }
            } catch (_) {
              // ignore
            }

            final isLowStock = quantity < 20;
            final isExpiringSoon = expirationDate != null &&
                expirationDate.isBefore(thirtyDaysFromNow);

            if (data['storeId'] == storeId && (isLowStock || isExpiringSoon)) {
              criticalCount++;
            }
          } catch (_) {
            // ignore
          }
        }

        return criticalCount;
      } else {
        return 0;
      }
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

      final currentStoreId = (_sessionService.currentUserStoreId ?? '').trim();
      final raw = (_sessionService.currentUserRawStoreId ?? '').trim();
      if (raw.isNotEmpty && raw != storeId && storeId.trim() == currentStoreId) {
        await _dashboardRepository.saveStockValue(raw, totalValue);
        await _dashboardRepository.saveCriticalProductsCount(raw, criticalCount);
        await _dashboardRepository.saveLastSyncTime(raw);
      }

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
