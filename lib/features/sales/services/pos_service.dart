import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';

import '../../../core/services/connectivity_service.dart';
import '../../../core/services/session_service.dart';
import '../../../core/storage/hive_repositories.dart';
import '../../inventory/models/product.dart';
import '../../inventory/models/stock_movement.dart';
import '../../inventory/services/product_service.dart';
import '../../inventory/services/inventory_service.dart';
import '../../inventory/services/stock_movement_engine.dart';
import '../../orders/models/order_hive_model.dart';
import '../models/cart_item.dart';
import '../models/pending_sale.dart';
import '../../debts/services/debt_service.dart';
import '../../inventory/services/embedded_stock_service.dart';
import '../../invoices/services/invoice_service.dart';
import '../../orders/models/order_model.dart';

class _StockValidationResult {
  final bool isValid;
  final String? errorMessage;

  _StockValidationResult({required this.isValid, this.errorMessage});
}

/// Service POS — ChangeNotifier avec injection tardive, robustifié
class PosService extends ChangeNotifier {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final List<CartItem> _cartItems = [];

  // Dépendances injectées (nullable pour éviter crash si lecture avant update)
  ConnectivityService? _connectivityService;
  SessionService? _sessionService;
  InvoiceService? _invoiceService;
  StockMovementEngine? _stockMovementEngine;
  InventoryService? _inventoryService;
  ProductService? _productService;
  EmbeddedStockService? _embeddedStockService;
  DebtService? _debtService;

  // REPOSITORIES SÉCURISÉS
  final ProductsRepository _productsRepo = HiveRepositoryProvider.products;
  final OrdersRepository _ordersRepository = HiveRepositoryProvider.orders;

  Stream<List<Product>>? _productsStream;

  Stream<List<Product>>? get productsStream => _productsStream;

  String? _saleStoreId;

  String? get saleStoreId => _saleStoreId;

  String _searchQuery = '';

  // Accesseurs immutables pour l'UI
  List<CartItem> get cartItems => List.unmodifiable(_cartItems);
  double get total => _cartItems.fold(0.0, (t, item) => t + item.total);
  int get itemCount => _cartItems.fold(0, (t, item) => t + item.quantity);
  bool get isOnline => _connectivityService?.isOnline ?? false;

  // Constructeur sans dépendances — injection via ChangeNotifierProxyProvider.update
  PosService();

  Future<String> _resolveStoreIdSafe(String? storeId) async {
    final raw = storeId?.trim() ?? '';
    if (raw.isEmpty) return '';
    try {
      return await _productService?.resolveStoreId(raw) ?? raw;
    } catch (_) {
      return raw;
    }
  }

  /// Injection tardive des dépendances ; appelée depuis ChangeNotifierProxyProvider.update
  void setDependencies(
    ConnectivityService connectivityService,
    SessionService sessionService,
    InvoiceService invoiceService,
    StockMovementEngine stockMovementEngine,
    ProductService productService,
    InventoryService inventoryService,
  ) {
    _connectivityService = connectivityService;
    _setSessionService(sessionService);
    _invoiceService = invoiceService;
    _stockMovementEngine = stockMovementEngine;
    _inventoryService = inventoryService;
    _productService = productService;

    final storeId = _sessionService?.currentUserStoreId;
    final canViewGlobal = _sessionService?.canViewGlobalStock == true;

    debugPrint(
      '🧾 PosService.setDependencies: role=${_sessionService?.currentUserRole} canViewGlobal=$canViewGlobal sessionStoreId=$storeId',
    );

    if (canViewGlobal) {
      _saleStoreId = null;
      _productsStream = productService.getAllProducts().asBroadcastStream();
      debugPrint('🧾 PosService: productsStream = getAllProducts()');
    } else if (storeId != null && storeId.isNotEmpty) {
      _productsStream = productService.getProductsByStore(storeId).asBroadcastStream();
      debugPrint('🧾 PosService: productsStream = getProductsByStore($storeId)');

      // IMPORTANT: normaliser le storeId de vente avec la même résolution que ProductService.
      // Sinon, si storeId est un alias legacy, le filtre POS peut exclure tous les produits.
      Future.microtask(() async {
        final resolved = await _resolveStoreIdSafe(storeId);
        if (resolved.isNotEmpty) {
          _saleStoreId = resolved;
          debugPrint('🧾 PosService: saleStoreId resolved => $_saleStoreId');
          if (hasListeners) notifyListeners();
        }
      });
    } else {
      debugPrint(
        '⚠️ PosService: StoreId non disponible pour charger les produits',
      );
      _saleStoreId = null;
      _productsStream = Stream.value(const <Product>[]).asBroadcastStream();
    }

    // Important: forcer l'UI à rebuilder quand le stream change.
    // Ne pas notifier pendant un build (sinon: setState/markNeedsBuild during build).
    Future.microtask(() {
      try {
        if (!hasListeners) return;
        notifyListeners();
      } catch (_) {
        // ignore
      }
    });
  }

  /// Injection d'EmbeddedStockService (peut être appelée après initialisation)
  void setEmbeddedStockService(EmbeddedStockService embeddedStockService) {
    _embeddedStockService = embeddedStockService;
  }

  void setDebtService(DebtService debtService) {
    _debtService = debtService;
  }

  void _setSessionService(SessionService session) {
    _sessionService = session;
  }

  void updateSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  void setSaleStoreId(String? storeId) {
    final normalized = storeId?.trim();
    if (normalized == null || normalized.isEmpty) {
      if (_saleStoreId == null) return;
      _saleStoreId = null;
      notifyListeners();
      return;
    }

    Future.microtask(() async {
      final resolved = await _resolveStoreIdSafe(normalized);
      final next = resolved.isNotEmpty ? resolved : normalized;
      if (_saleStoreId == next) return;
      _saleStoreId = next;
      if (hasListeners) notifyListeners();
    });
  }

  String? _getEffectiveSaleStoreId() {
    final canViewGlobal = _sessionService?.canViewGlobalStock == true;
    if (canViewGlobal) return _saleStoreId;

    final resolved = _saleStoreId?.trim() ?? '';
    if (resolved.isNotEmpty) return resolved;

    return _sessionService?.currentUserStoreId;
  }

  /// Ajoute un produit au panier avec vérification du stock sécurisée
  Future<bool> addToCart(Product product) async {
    final existingIndex = _cartItems.indexWhere(
      (item) => item.product.id == product.id,
    );
    final currentQuantityInCart = existingIndex != -1
        ? _cartItems[existingIndex].quantity
        : 0;
    final newTotalQuantity = currentQuantityInCart + 1;

    // Vérifier le stock disponible de manière asynchrone
    final availableStock = await _getAvailableStock(product.id);
    if (newTotalQuantity > availableStock) {
      debugPrint(
        '🚫 PosService: Stock insuffisant pour ${product.name}. Demandé: $newTotalQuantity, Disponible: $availableStock',
      );
      return false; // Stock insuffisant
    }

    if (existingIndex != -1) {
      // Produit déjà dans le panier, augmenter la quantité
      _cartItems[existingIndex] = _cartItems[existingIndex].copyWith(
        quantity: newTotalQuantity,
      );
    } else {
      // Nouveau produit dans le panier
      _cartItems.add(CartItem(product: product));
    }

    debugPrint(
      '✅ PosService: ${product.name} ajouté au panier (quantité: $newTotalQuantity)',
    );
    notifyListeners();
    return true;
  }

  /// Met à jour la quantité d'un produit dans le panier avec vérification du stock sécurisée
  Future<bool> updateQuantity(String productId, int newQuantity) async {
    if (newQuantity <= 0) {
      removeFromCart(productId);
      return true;
    }

    // Vérifier le stock disponible de manière asynchrone
    final availableStock = await _getAvailableStock(productId);
    if (newQuantity > availableStock) {
      debugPrint(
        '🚫 PosService: Stock insuffisant pour $productId. Demandé: $newQuantity, Disponible: $availableStock',
      );
      return false; // Stock insuffisant
    }

    final index = _cartItems.indexWhere((item) => item.product.id == productId);
    if (index != -1) {
      _cartItems[index] = _cartItems[index].copyWith(quantity: newQuantity);
      debugPrint(
        '✅ PosService: Quantité mise à jour pour $productId: $newQuantity',
      );
      notifyListeners();
      return true;
    }

    return false; // Produit non trouvé dans le panier
  }

  void removeFromCart(String productId) {
    _cartItems.removeWhere((item) => item.product.id == productId);
    notifyListeners();
  }

  void clearCart() {
    _cartItems.clear();
    notifyListeners();
  }

  // Méthode pour filtrer les produits selon la recherche
  List<Product> filterProducts(List<Product> products) {
    final canViewGlobal = _sessionService?.canViewGlobalStock == true;
    final effectiveStoreId = canViewGlobal ? _saleStoreId : null;

    debugPrint(
      '🧾 PosService.filterProducts: input=${products.length} canViewGlobal=$canViewGlobal saleStoreId=$effectiveStoreId search="$_searchQuery"',
    );

    final base = (canViewGlobal && effectiveStoreId != null)
        ? products.where((p) => p.storeId == effectiveStoreId).toList()
        : products;

    debugPrint('🧾 PosService.filterProducts: afterStoreFilter=${base.length}');

    if (_searchQuery.isEmpty) return base;

    final q = _searchQuery.toLowerCase();
    final out = base
        .where(
          (p) =>
              p.name.toLowerCase().contains(q) ||
              p.category.toLowerCase().contains(q),
        )
        .toList();

    debugPrint('🧾 PosService.filterProducts: afterSearchFilter=${out.length}');
    return out;
  }

  Future<bool> checkout({
    String paymentMethod = 'Cash',
    bool markAsPending = false,
  }) async {
    if (_cartItems.isEmpty) {
      throw Exception('Le panier est vide');
    }

    final userId = _sessionService!.currentUserId;
    final storeIdCandidate = _getEffectiveSaleStoreId();
    final resolvedStoreId = await _resolveStoreIdSafe(storeIdCandidate);
    final storeId = resolvedStoreId.isNotEmpty
        ? resolvedStoreId
        : (storeIdCandidate?.trim().isNotEmpty == true ? storeIdCandidate!.trim() : null);

    if ((_sessionService?.canViewGlobalStock == true) && (storeId == null || storeId.isEmpty)) {
      throw Exception('Magasin de vente non sélectionné');
    }

    if (userId == null || storeId == null) {
      throw Exception('Utilisateur non connecté');
    }

    // VÉRIFICATION CRITIQUE: Contrôler le stock avant toute vente
    final stockValidation = await _validateCartStock();
    if (!stockValidation.isValid) {
      throw Exception(stockValidation.errorMessage);
    }

    debugPrint('✅ PosService: Validation stock réussie, poursuite de la vente');

    // SUPPRESSION: La mise à jour du stock doit se faire APRÈS confirmation de la vente
    // Pas avant pour éviter les stocks négatifs en cas d'échec

    // CRÉATION DE LA COMMANDE HORS-LIGNE D'ABORD (toujours)
    final localOrderId = const Uuid().v4();

    final order = OrderModel(
      id: localOrderId,
      localId: localOrderId,
      type: 'sale',
      storeId: storeId,
      totalAmount: total,
      status: markAsPending ? 'pending' : 'paid',
      createdAt: DateTime.now(),
      isSynced: false, // Pas encore synchronisée
    );

    // Sauvegarder la commande dans Hive immédiatement
    try {
      await _ordersRepository.put(
        localOrderId,
        OrderHiveModel.fromOrderModel(
          localOrderId,
          order,
          fromFirestore: false,
        ),
      );
      debugPrint(
        '📦 PosService: Commande $localOrderId créée localement - $total CFA',
      );
    } catch (e) {
      debugPrint('❌ PosService: Échec création commande locale: $e');
      throw Exception('Impossible de créer la commande localement: $e');
    }

    // MISE À JOUR DU STOCK (seulement pour les ventes confirmées)
    // Pour les ventes en attente, le stock n'est décrémenté que lors de la reprise de la facture
    if (!markAsPending) {
      for (final cartItem in _cartItems) {
        await _updateLocalStockOptimistically(
          cartItem.product.id,
          cartItem.quantity,
        );
      }
    }

    // LANCER LA SYNCHRONISATION EN ARRIÈRE-PLAN (sans await)
    if (isOnline) {
      // Pour les ventes online, synchroniser immédiatement en arrière-plan
      _syncOrderInBackground(order, paymentMethod);
    }
    // Pour les ventes offline, la synchronisation se fera quand la connexion reviendra

    return true; // Retourner immédiatement après la création locale
  }

  Future<bool> checkoutAsDebt({
    required String clientName,
    required String clientType,
    String paymentMethod = 'Cash',
  }) async {
    if (_debtService == null) {
      throw Exception('Service de dettes non initialisé');
    }

    if (_cartItems.isEmpty) {
      throw Exception('Le panier est vide');
    }

    final userId = _sessionService!.currentUserId;
    final storeIdCandidate = _getEffectiveSaleStoreId();
    final resolvedStoreId = await _resolveStoreIdSafe(storeIdCandidate);
    final storeId = resolvedStoreId.isNotEmpty
        ? resolvedStoreId
        : (storeIdCandidate?.trim().isNotEmpty == true
            ? storeIdCandidate!.trim()
            : null);

    if ((_sessionService?.canViewGlobalStock == true) && (storeId == null || storeId.isEmpty)) {
      throw Exception('Magasin de vente non sélectionné');
    }

    if (userId == null || storeId == null) {
      throw Exception('Utilisateur non connecté');
    }

    if (clientName.trim().isEmpty) {
      throw Exception('Nom client requis');
    }

    // VÉRIFICATION STOCK AVANT DETTE (bloquer si insuffisant)
    final stockValidation = await _validateCartStock();
    if (!stockValidation.isValid) {
      throw Exception(stockValidation.errorMessage);
    }

    // Créer commande locale en statut pending
    final localOrderId = const Uuid().v4();
    final order = OrderModel(
      id: localOrderId,
      localId: localOrderId,
      type: 'sale',
      storeId: storeId,
      totalAmount: total,
      status: 'pending',
      createdAt: DateTime.now(),
      isSynced: false,
    );

    await _ordersRepository.put(
      localOrderId,
      OrderHiveModel.fromOrderModel(
        localOrderId,
        order,
        fromFirestore: false,
      ),
    );

    // Créer dette (offline-first)
    await _debtService!.createDebt(
      orderId: localOrderId,
      items: List<CartItem>.from(_cartItems),
      totalAmount: total,
      clientName: clientName,
      clientType: clientType,
    );

    // La dette est créée, on vide le panier
    clearCart();

    // Sync de la commande en arrière-plan (si online)
    if (isOnline) {
      _syncOrderInBackground(order, paymentMethod);
    }

    return true;
  }

  /// Valide que tout le panier peut être vendu avec le stock disponible de manière sécurisée
  Future<_StockValidationResult> _validateCartStock() async {
    debugPrint(
      '🔍 PosService: Validation du stock pour ${_cartItems.length} articles',
    );

    for (final cartItem in _cartItems) {
      final productId = cartItem.product.id;
      final productName = cartItem.product.name;
      final requestedQuantity = cartItem.quantity;

      final availableStock = await _getAvailableStock(productId);

      // VALIDATION RENFORCÉE: Interdire complètement les stocks négatifs
      if (availableStock <= 0) {
        final errorMsg =
            '❌ STOCK ÉPUISÉ: "$productName" n\'est plus disponible '
            '(stock actuel: $availableStock). Retirez cet article du panier.';

        debugPrint('🚫 PosService: $errorMsg');
        return _StockValidationResult(isValid: false, errorMessage: errorMsg);
      }

      if (requestedQuantity > availableStock) {
        final errorMsg =
            'Stock insuffisant pour "$productName". '
            'Demandé: $requestedQuantity, Disponible: $availableStock';

        debugPrint('🚫 PosService: $errorMsg');
        return _StockValidationResult(isValid: false, errorMessage: errorMsg);
      }

      // Vérification supplémentaire: le stock restant doit être >= 0
      final remainingStock = availableStock - requestedQuantity;
      if (remainingStock < 0) {
        final errorMsg =
            '❌ IMPOSSIBLE: Cette vente rendrait le stock négatif pour "$productName". '
            'Stock actuel: $availableStock, Demandé: $requestedQuantity';

        debugPrint('🚫 PosService: $errorMsg');
        return _StockValidationResult(isValid: false, errorMessage: errorMsg);
      }

      debugPrint(
        '✅ PosService: Stock OK pour $productName ($requestedQuantity ≤ $availableStock → reste: $remainingStock)',
      );
    }

    debugPrint(
      '✅ PosService: Validation stock complète réussie - aucun risque de stock négatif',
    );
    return _StockValidationResult(isValid: true);
  }

  /// SYNCHRONISATION EN ARRIÈRE-PLAN D'UNE COMMANDE
  Future<void> _syncOrderInBackground(
    OrderModel order,
    String paymentMethod,
  ) async {
    try {
      final firestore = FirebaseFirestore.instance;
      final batch = firestore.batch();

      // Créer la vente dans Firestore
      final saleId = firestore.collection('sales').doc().id;
      await _stockMovementEngine!.processSale(
        saleId: saleId,
        storeId: order.storeId,
        userId: _sessionService!.currentUserId!,
        totalAmount: order.totalAmount,
        itemCount: itemCount,
        createdAt: order.createdAt,
        cartItems: _cartItems,
        batch: batch,
      );

      // Créer la commande dans Firestore
      final orderRef = firestore.collection('orders').doc();
      batch.set(orderRef, order.toFirestore());

      // Créer la facture automatiquement
      try {
        final invoiceData = {
          'orderId': orderRef.id,
          'storeId': order.storeId,
          'totalAmount': order.totalAmount,
          'paymentMethod': paymentMethod.toLowerCase(),
          'status': order.status,
          'createdAt': FieldValue.serverTimestamp(),
        };
        final invoiceRef = firestore.collection('invoices').doc();
        batch.set(invoiceRef, invoiceData);
      } catch (e) {
        debugPrint(
          '⚠️ PosService: Erreur création facture en arrière-plan: $e',
        );
        // Continuer même si la facture échoue
      }

      // Commiter le batch
      await batch.commit();

      // METTRE À JOUR LA COMMANDE LOCALE COMME SYNCHRONISÉE
      final syncedOrder = order.copyWith(
        firestoreId: orderRef.id,
        isSynced: true,
      );
      await _ordersRepository.put(
        order.localId!,
        OrderHiveModel.fromOrderModel(
          order.localId!,
          syncedOrder,
          fromFirestore: true,
        ),
      );

      debugPrint(
        '☁️ PosService: Commande ${order.localId} synchronisée avec succès - Firestore ID: ${orderRef.id}',
      );
    } catch (e) {
      debugPrint(
        '❌ PosService: Échec synchronisation arrière-plan pour commande ${order.localId}: $e',
      );
      // La commande reste non synchronisée dans Hive, sera retentée plus tard
    }
  }

  /// Récupère le stock disponible d'un produit de manière sécurisée
  /// Utilise le repository sécurisé au lieu d'accès direct
  Future<int> _getAvailableStock(String productId) async {
    final storeId = _getEffectiveSaleStoreId();
    if (storeId == null || storeId.isEmpty) return 0;

    // New model (preferred): Inventory
    try {
      final inv = _inventoryService;
      if (inv != null) {
        final availableStock = await inv.getAvailableStock(
          productId: productId,
          storeId: storeId,
        );
        return availableStock;
      }
    } catch (e) {
      debugPrint(
        '⚠️ PosService: Erreur InventoryService stock pour $productId: $e',
      );
    }

    // Legacy fallback
    try {
      final product = await _productsRepo.get(productId);
      if (product == null) {
        debugPrint('⚠️ PosService: Produit $productId non trouvé dans Hive');
        return 0;
      }
      return product.quantity;
    } catch (e) {
      debugPrint(
        '❌ PosService: Erreur lors de la récupération du stock legacy pour $productId: $e',
      );
      return 0;
    }
  }

  /// Reprendre une facture en attente et la marquer comme payée
  /// Décrémente le stock et met à jour la caisse
  Future<bool> resumePendingInvoice({
    required String invoiceId,
    required String paymentMethod,
  }) async {
    try {
      debugPrint('🔄 PosService: Reprise facture en attente: $invoiceId');

      if (_cartItems.isEmpty) {
        throw Exception('Le panier est vide');
      }

      final userId = _sessionService!.currentUserId;
      final storeId = _getEffectiveSaleStoreId();

      if ((_sessionService?.canViewGlobalStock == true) && (storeId == null || storeId.isEmpty)) {
        throw Exception('Magasin de vente non sélectionné');
      }

      if (userId == null || storeId == null) {
        throw Exception('Utilisateur non connecté');
      }

      // 1. Récupérer la facture
      final invoice = await _invoiceService!.getInvoiceById(invoiceId);
      if (invoice == null) {
        throw Exception('Facture non trouvée');
      }

      if (!invoice.isPending) {
        throw Exception('Cette facture n\'est pas en attente');
      }

      // 2. Vérifier le stock disponible avant de reprendre
      final items = await _invoiceService!.getInvoiceItems(invoiceId);
      for (final item in items) {
        final availableStock = await _getAvailableStock(item.productId);
        if (item.quantity > availableStock) {
          throw Exception(
            'Stock insuffisant pour reprendre "${item.productName}". '
            'Demandé: ${item.quantity}, Disponible: $availableStock',
          );
        }
      }

      debugPrint('✅ PosService: Stock vérifié pour reprise facture');

      // 3. Décrémenter le stock (maintenant que c'est confirmé)
      for (final item in items) {
        await _decrementStockForProduct(item.productId, item.quantity);
      }

      // 4. Marquer la facture comme payée
      await _invoiceService!.markInvoiceAsPaid(invoiceId, paymentMethod);

      // 5. La commande reste en statut 'pending_sale' (ce n'est pas critique pour la compta)

      // 6. Le dashboard sera mis à jour automatiquement via les watchers ProductService

      debugPrint('✅ PosService: Facture reprise avec succès: $invoiceId');
      return true;
    } catch (e) {
      debugPrint('❌ PosService: Erreur reprise facture: $e');
      throw Exception('Erreur lors de la reprise de la facture: $e');
    }
  }

  /// Décrémente le stock pour un produit spécifique de manière sécurisée (utilisé pour reprise facture)
  Future<void> _decrementStockForProduct(String productId, int quantity) async {
    final localProduct = await _productsRepo.get(productId);
    if (localProduct == null) {
      throw Exception('Produit non trouvé en local: $productId');
    }

    // APPLIQUER LE MOUVEMENT DE STOCK VIA StockMovementEngine (SEULE SOURCE AUTORISÉE)
    final movementSuccess = await _stockMovementEngine!.applyStockMovement(
      productId: productId,
      storeId: _sessionService!.currentUserStoreId!,
      type: StockMovementType.exit,
      quantity: quantity,
      createdBy: _sessionService!.currentUserId!,
      comment: 'Reprise facture en attente',
    );

    if (!movementSuccess) {
      throw Exception(
        'Échec application mouvement de stock pour le produit $productId',
      );
    }

    debugPrint(
      '✅ PosService: Mouvement de stock appliqué pour ${localProduct.name}',
    );
  }

  /// Calcule le total des ventes du jour pour un magasin
  Future<double> getTodaySalesTotal(String storeId) async {
    try {
      final today = DateTime.now();
      final startOfDay = DateTime(today.year, today.month, today.day);
      final endOfDay = startOfDay.add(const Duration(days: 1));

      final querySnapshot = await _firestore
          .collection('sales')
          .where('storeId', isEqualTo: storeId)
          .where(
            'createdAt',
            isGreaterThanOrEqualTo: Timestamp.fromDate(startOfDay),
          )
          .where('createdAt', isLessThan: Timestamp.fromDate(endOfDay))
          .get();

      double total = 0.0;
      for (var doc in querySnapshot.docs) {
        final data = doc.data();
        total += (data['totalAmount'] is num) ? (data['totalAmount'] as num).toDouble() : 0.0;
      }

      return total;
    } catch (e) {
      debugPrint('Erreur lors du calcul des ventes du jour: $e');
      return 0.0;
    }
  }

  /// Reprend une vente en attente et remplit le panier actuel avec ses items
  void resumePendingSale(PendingSale pendingSale) {
    // Vider le panier actuel
    clearCart();

    // Ajouter tous les items de la vente en attente dans le panier
    for (final cartItem in pendingSale.items) {
      final existingIndex = _cartItems.indexWhere(
        (item) => item.product.id == cartItem.product.id,
      );

      if (existingIndex != -1) {
        // Produit déjà dans le panier, augmenter la quantité
        _cartItems[existingIndex] = _cartItems[existingIndex].copyWith(
          quantity: _cartItems[existingIndex].quantity + cartItem.quantity,
        );
      } else {
        // Nouveau produit dans le panier
        _cartItems.add(cartItem);
      }
    }

    debugPrint(
      '✅ PosService: Vente en attente reprise - ${_cartItems.length} articles dans le panier',
    );
    notifyListeners();
  }

  /// Met à jour le stock local de manière optimiste (UI instantanée)
  /// Appelé au début du checkout pour refléter immédiatement la baisse de stock
  /// VALIDATION RENFORCÉE: Empêche TOUS les stocks négatifs
  /// MODE EMBARQUÉ: Utilise le stock embarqué si disponible
  Future<void> _updateLocalStockOptimistically(
    String productId,
    int quantitySold,
  ) async {
    try {
      // VÉRIFIER D'ABORD LE STOCK EMBARQUÉ (priorité)
      final userId = _sessionService!.currentUserId;
      if (userId != null && _embeddedStockService != null) {
        final embeddedStock = await _embeddedStockService!.embeddedStockRepo
            .getActiveByProduct(productId, userId);

        if (embeddedStock != null) {
          debugPrint(
            '🚚 PosService: Mode embarqué détecté pour ${embeddedStock.productName}',
          );

          // Vérifier si le stock embarqué est suffisant
          if (embeddedStock.currentQty < quantitySold) {
            throw Exception(
              'Stock embarqué insuffisant pour ${embeddedStock.productName}. '
              'Disponible: ${embeddedStock.currentQty}, Demandé: $quantitySold',
            );
          }

          // Décrémenter le stock embarqué
          final newEmbeddedQty = embeddedStock.currentQty - quantitySold;
          final updatedEmbeddedStock = embeddedStock.copyWith(
            currentQty: newEmbeddedQty,
          );
          await _embeddedStockService!.embeddedStockRepo.put(
            embeddedStock.id,
            updatedEmbeddedStock,
          );

          debugPrint(
            '🚚 PosService: Stock embarqué mis à jour - ${embeddedStock.productName}: '
            '${embeddedStock.currentQty} → $newEmbeddedQty ✅',
          );

          // Mettre à jour le stock embarqué dans Firestore si connecté
          if (_connectivityService!.isOnline) {
            try {
              await _embeddedStockService!.firestore
                  .collection('embedded_stock')
                  .doc(embeddedStock.id)
                  .update({'currentQty': newEmbeddedQty});
            } catch (e) {
              debugPrint(
                '⚠️ PosService: Erreur sync stock embarqué Firestore: $e',
              );
            }
          }

          return; // Sortie précoce - stock embarqué utilisé
        }
      }

      // MODE NORMAL: Utiliser le stock général
      debugPrint('🏪 PosService: Mode normal - utilisation stock général');

      final storeId = _getEffectiveSaleStoreId();
      if (storeId == null || storeId.isEmpty) {
        throw Exception('Magasin non défini');
      }

      final currentStock = await _getAvailableStock(productId);
      final newQuantity = currentStock - quantitySold;
      if (newQuantity < 0) {
        throw Exception(
          'Stock insuffisant. Disponible: $currentStock, Demandé: $quantitySold',
        );
      }

      // Preferred: update Inventory
      try {
        final inv = _inventoryService;
        if (inv != null) {
          await inv.upsertInventory(
            productId: productId,
            storeId: storeId,
            quantity: newQuantity,
          );
        }
      } catch (e) {
        debugPrint('⚠️ PosService: Erreur mise à jour inventory: $e');
      }

      // Legacy compatibility: keep Product.quantity updated until full migration
      final existingProduct = await _productsRepo.get(productId);
      if (existingProduct != null) {
        final updatedProduct = existingProduct.copyWith(quantity: newQuantity);
        await _productsRepo.put(productId, updatedProduct);
      }
    } catch (e) {
      debugPrint('❌ PosService: Erreur mise à jour stock pour $productId: $e');
      rethrow; // Re-throw pour annuler la vente
    }
  }
}
