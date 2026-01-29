import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../inventory/models/product.dart';
import '../../inventory/models/stock_movement.dart';
import '../../inventory/services/product_service.dart';
import '../../../core/services/connectivity_service.dart';
import '../../../core/services/session_service.dart';
import '../../orders/services/order_service.dart';
import '../../invoices/services/invoice_service.dart';
import '../../inventory/services/stock_movement_engine.dart';
import '../../../core/storage/hive_repositories.dart';
import '../../../core/storage/hive_safe_wrapper.dart';
import '../models/cart_item.dart';
import '../models/pending_sale.dart';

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
  OrderService? _orderService;
  InvoiceService? _invoiceService;
  StockMovementEngine? _stockMovementEngine;
  ProductService? _productService;

  // REPOSITORIES SÉCURISÉS
  final PendingSalesRepository _pendingSalesRepo =
      HiveRepositoryProvider.pendingSales;
  final ProductsRepository _productsRepo = HiveRepositoryProvider.products;

  Stream<List<Product>>? _productsStream;

  Stream<List<Product>>? get productsStream => _productsStream;

  String _searchQuery = '';

  // Accesseurs immutables pour l'UI
  List<CartItem> get cartItems => List.unmodifiable(_cartItems);
  double get total => _cartItems.fold(0.0, (t, item) => t + item.total);
  int get itemCount => _cartItems.fold(0, (t, item) => t + item.quantity);
  bool get isOnline => _connectivityService?.isOnline ?? false;

  // Constructeur sans dépendances — injection via ChangeNotifierProxyProvider.update
  PosService();

  /// Injection tardive des dépendances ; appelée depuis ChangeNotifierProxyProvider.update
  void setDependencies(
    ConnectivityService connectivityService,
    SessionService sessionService,
    OrderService orderService,
    InvoiceService invoiceService,
    StockMovementEngine stockMovementEngine,
    ProductService productService,
  ) {
    _connectivityService = connectivityService;
    _session_service_set(sessionService);
    _orderService = orderService;
    _invoiceService = invoiceService;
    _stockMovementEngine = stockMovementEngine;
    _productService = productService;
    _productsStream = _productService!.getProductsByStore(
      _sessionService!.currentUserStoreId!,
    );
  }

  void _session_service_set(SessionService session) {
    _session_service_set_impl(session);
  }

  // private setter impl separated to avoid naming confusions
  void _session_service_set_impl(SessionService session) {
    _sessionService = session;
  }

  void updateSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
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
    if (_searchQuery.isEmpty) return products;

    final q = _searchQuery.toLowerCase();
    return products
        .where(
          (p) =>
              p.name.toLowerCase().contains(q) ||
              p.category.toLowerCase().contains(q),
        )
        .toList();
  }

  Future<bool> checkout({
    String paymentMethod = 'Cash',
    bool markAsPending = false,
  }) async {
    if (_cartItems.isEmpty) {
      throw Exception('Le panier est vide');
    }

    final userId = _sessionService!.currentUserId;
    final storeId = _sessionService!.currentUserStoreId;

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

    if (markAsPending) {
      // FACTURE EN ATTENTE: Ne pas décrémenter le stock, créer facture pending
      debugPrint('⏳ PosService: Création facture en attente');
      return await _checkoutAsPending(userId, storeId, paymentMethod);
    } else {
      // VENTE NORMALE: Décrémenter stock et créer facture payée
      if (isOnline) {
        return await _checkoutOnline(userId, storeId, paymentMethod);
      } else {
        return await _checkoutOffline(userId, storeId, paymentMethod);
      }
    }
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

  Future<bool> _checkoutOnline(
    String userId,
    String storeId,
    String paymentMethod,
  ) async {
    final firestore = FirebaseFirestore.instance;
    final batch = firestore.batch();

    try {
      final saleId = firestore.collection('sales').doc().id;
      await _stockMovementEngine!.processSale(
        saleId: saleId,
        storeId: storeId,
        userId: userId,
        totalAmount: total,
        itemCount: itemCount,
        createdAt: DateTime.now(),
        cartItems: _cartItems,
        batch: batch,
      );

      // 4. Commiter le batch de manière atomique
      await batch.commit();

      // 5. Créer automatiquement une commande associée
      final orderId = await _orderService!.createOrder(
        type: 'sale',
        storeId: storeId,
        totalAmount: total,
        status: 'paid', // La commande est payée immédiatement
      );

      // 6. Récupérer la commande créée pour générer la facture
      final order = await _orderService!.getOrderById(orderId);
      if (order != null) {
        debugPrint(
          '📄 Commande récupérée: ${order.id}, montant: ${order.totalAmount}, storeId: ${order.storeId}',
        );
        try {
          // Créer automatiquement la facture associée
          final invoiceId = await _invoiceService!.createInvoiceFromOrder(
            order,
            paymentMethod: paymentMethod
                .toLowerCase(), // Utiliser la méthode de paiement sélectionnée
            status: 'paid', // Facture payée immédiatement
          );
          debugPrint(
            '✅ Facture créée automatiquement: $invoiceId pour la commande: $orderId',
          );
        } catch (e) {
          debugPrint('❌ Erreur lors de la création de la facture: $e');
          // Ne pas échouer la vente si la facture échoue
        }
      } else {
        debugPrint('⚠️ Commande non trouvée après création: $orderId');
      }

      // 7. METTRE À JOUR LES STOCKS APRÈS LA CRÉATION DE LA COMMANDE
      // Boucler sur chaque article du panier et mettre à jour le stock dans Firestore ET Hive
      debugPrint(
        '🔄 PosService: Mise à jour des stocks après vente pour ${_cartItems.length} articles',
      );
      for (final cartItem in _cartItems) {
        try {
          final productId = cartItem.product.id;
          final soldQuantity = cartItem.quantity;

          // Calculer la nouvelle quantité (stock actuel - quantité vendue)
          final currentStock = await _productsRepo.get(productId);
          if (currentStock == null) {
            debugPrint(
              '⚠️ PosService: Produit $productId non trouvé en local pour mise à jour stock',
            );
            continue;
          }

          final newQuantity = currentStock.quantity - soldQuantity;
          if (newQuantity < 0) {
            debugPrint(
              '⚠️ PosService: Stock négatif détecté pour ${currentStock.name}: $newQuantity',
            );
          }

          // Mettre à jour le stock dans ProductService (Firestore + Hive)
          await _productService!.updateProductStock(productId, newQuantity);

          debugPrint(
            '✅ PosService: Stock mis à jour pour ${currentStock.name}: ${currentStock.quantity} → $newQuantity',
          );
        } catch (e) {
          debugPrint(
            '❌ PosService: Erreur mise à jour stock pour ${cartItem.product.name}: $e',
          );
          // Continuer avec les autres articles même si un échoue
        }
      }

      // 8. Vider le panier local
      clearCart();

      return true;
    } catch (e) {
      throw Exception('Erreur lors de l\'encaissement: $e');
    }
  }

  /// Créer une facture en attente (sans décrémenter le stock)
  Future<bool> _checkoutAsPending(
    String userId,
    String storeId,
    String paymentMethod,
  ) async {
    try {
      debugPrint('⏳ PosService: Début création facture en attente');

      // 1. Créer la commande (type 'pending_sale')
      final orderId = await _orderService!.createOrder(
        type: 'pending_sale',
        storeId: storeId,
        totalAmount: total,
        status: 'pending', // Commande en attente
      );

      // 2. Récupérer la commande créée
      final order = await _orderService!.getOrderById(orderId);
      if (order == null) {
        debugPrint(
          '⚠️ PosService: Commande non trouvée après création: $orderId',
        );
        throw Exception('Erreur lors de la création de la commande');
      }

      debugPrint('📄 PosService: Commande en attente créée: ${order.id}');

      // 3. Créer la facture en attente (PAS PAYÉE)
      try {
        final invoiceId = await _invoiceService!.createInvoiceFromOrder(
          order,
          paymentMethod: paymentMethod,
          status: 'pending', // FACTURE EN ATTENTE
        );
        debugPrint('✅ PosService: Facture en attente créée: $invoiceId');
      } catch (e) {
        debugPrint('❌ PosService: Erreur création facture en attente: $e');
        // Ne pas échouer la commande si la facture échoue
      }

      // 4. IMPORTANT: NE PAS décrémenter le stock pour les factures en attente
      debugPrint('⚠️ PosService: Stock NON décrémenté (facture en attente)');

      // 5. Vider le panier local
      clearCart();

      debugPrint('✅ PosService: Facture en attente créée avec succès');
      return true;
    } catch (e) {
      debugPrint('❌ PosService: Erreur création facture en attente: $e');
      throw Exception('Erreur lors de la mise en attente: $e');
    }
  }

  Future<bool> _checkoutOffline(
    String userId,
    String storeId,
    String paymentMethod,
  ) async {
    try {
      // Créer la vente en attente
      final pendingSale = PendingSale(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        items: List.from(_cartItems), // Copie des items
        totalAmount: total,
        itemCount: itemCount,
        createdAt: DateTime.now(),
        userId: userId,
        storeId: storeId,
        paymentMethod: paymentMethod,
      );

      // Sauvegarder de manière sécurisée avec le repository
      final success = await _pendingSalesRepo.put(pendingSale.id, pendingSale);
      if (!success) {
        throw Exception('Échec sauvegarde vente offline');
      }

      // Créer automatiquement une commande offline
      await _orderService!.createOrder(
        type: 'sale',
        storeId: storeId,
        totalAmount: total,
      );

      // METTRE À JOUR LES STOCKS APRÈS LA CRÉATION DE LA COMMANDE OFFLINE
      // Boucler sur chaque article du panier et mettre à jour le stock dans Firestore ET Hive
      debugPrint(
        '🔄 PosService: Mise à jour des stocks après vente offline pour ${_cartItems.length} articles',
      );
      for (final cartItem in _cartItems) {
        try {
          final productId = cartItem.product.id;
          final soldQuantity = cartItem.quantity;

          // Calculer la nouvelle quantité (stock actuel - quantité vendue)
          final currentStock = await _productsRepo.get(productId);
          if (currentStock == null) {
            debugPrint(
              '⚠️ PosService: Produit $productId non trouvé en local pour mise à jour stock',
            );
            continue;
          }

          final newQuantity = currentStock.quantity - soldQuantity;
          if (newQuantity < 0) {
            debugPrint(
              '⚠️ PosService: Stock négatif détecté pour ${currentStock.name}: $newQuantity',
            );
          }

          // Mettre à jour le stock dans ProductService (Firestore + Hive)
          await _productService!.updateProductStock(productId, newQuantity);

          debugPrint(
            '✅ PosService: Stock mis à jour pour ${currentStock.name}: ${currentStock.quantity} → $newQuantity',
          );
        } catch (e) {
          debugPrint(
            '❌ PosService: Erreur mise à jour stock pour ${cartItem.product.name}: $e',
          );
          // Continuer avec les autres articles même si un échoue
        }
      }

      // Vider le panier local
      clearCart();

      debugPrint('Vente sauvegardée en mode offline: ${pendingSale.id}');
      return true;
    } catch (e) {
      throw Exception('Erreur lors de la sauvegarde offline: $e');
    }
  }

  /// Récupère le stock disponible d'un produit de manière sécurisée
  /// Utilise le repository sécurisé au lieu d'accès direct
  Future<int> _getAvailableStock(String productId) async {
    try {
      final product = await _productsRepo.get(productId);
      if (product == null) {
        debugPrint('⚠️ PosService: Produit $productId non trouvé dans Hive');
        return 0;
      }

      final availableStock = product.quantity;
      debugPrint(
        '📦 PosService: Stock disponible pour $productId (${product.name}): $availableStock',
      );
      return availableStock;
    } catch (e) {
      debugPrint(
        '❌ PosService: Erreur lors de la récupération du stock pour $productId: $e',
      );
      return 0;
    }
  }

  /// Décrémente le stock localement pour l'optimistic UI avec sécurité maximale
  /// Utilise les repositories sécurisés au lieu d'accès direct aux boxes
  Future<void> _decrementLocalStock() async {
    debugPrint(
      '🔄 PosService: Début décrémentation stock pour ${_cartItems.length} produits',
    );

    for (final cartItem in _cartItems) {
      final productId = cartItem.product.id;
      final requestedQuantity = cartItem.quantity;

      try {
        // Récupérer le produit de manière sécurisée
        final localProduct = await _productsRepo.get(productId);

        if (localProduct == null) {
          throw Exception('Produit $productId non trouvé en local');
        }

        // APPLIQUER LE MOUVEMENT DE STOCK VIA StockMovementEngine (SEULE SOURCE AUTORISÉE)
        final movementSuccess = await _stockMovementEngine!.applyStockMovement(
          productId: productId,
          storeId: _sessionService!.currentUserStoreId!,
          type: StockMovementType.exit,
          quantity: requestedQuantity,
          createdBy: _sessionService!.currentUserId!,
          comment: 'Vente hors ligne',
        );

        if (!movementSuccess) {
          throw Exception(
            'Échec application mouvement de stock pour le produit $productId',
          );
        }

        debugPrint(
          '✅ PosService: Mouvement de stock appliqué pour ${localProduct.name}',
        );
      } catch (e) {
        debugPrint(
          '❌ PosService: Erreur décrémentation stock pour $productId: $e',
        );
        // Re-throw pour annuler toute la transaction
        rethrow;
      }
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

      final userId = _sessionService!.currentUserId;
      final storeId = _sessionService!.currentUserStoreId;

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
        total += SafeCast.toDoubleDefault(data['totalAmount'], 0.0);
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
  Future<void> _updateLocalStockOptimistically(
    String productId,
    int quantitySold,
  ) async {
    try {
      final existingProduct = await _productsRepo.get(productId);
      if (existingProduct != null) {
        final currentStock = existingProduct.quantity;
        final newQuantity = currentStock - quantitySold;

        // VALIDATION ABSOLUE: Interdire tout passage en négatif
        if (newQuantity < 0) {
          debugPrint(
            '🚫 PosService: BLOQUÉ - Stock deviendrait négatif pour ${existingProduct.name} '
            '(${currentStock} - ${quantitySold} = ${newQuantity}). Vente annulée.',
          );
          throw Exception(
            'Stock insuffisant pour ${existingProduct.name}. '
            'Disponible: $currentStock, Demandé: $quantitySold',
          );
        }

        // Mise à jour seulement si le stock reste positif ou nul
        final updatedProduct = existingProduct.copyWith(quantity: newQuantity);
        await _productsRepo.put(productId, updatedProduct);
        debugPrint(
          '📦 PosService: Stock local mis à jour - ${existingProduct.name}: '
          '${existingProduct.quantity} → $newQuantity ✅',
        );
      } else {
        debugPrint(
          '❌ PosService: Produit $productId non trouvé pour mise à jour stock',
        );
        throw Exception('Produit non trouvé: $productId');
      }
    } catch (e) {
      debugPrint(
        '❌ PosService: Erreur mise à jour stock local pour $productId: $e',
      );
      rethrow; // Re-throw pour annuler la vente
    }
  }
}
