import 'package:flutter/foundation.dart';
import 'hive_repository.dart';
import 'debts_repository.dart';
import 'hive_safe_wrapper.dart';

// IMPORTS DES MODÈLES
import '../../features/sales/models/pending_sale.dart';
import '../../features/inventory/models/product.dart';
import '../../features/inventory/models/inventory_item.dart';
import '../../features/orders/models/order_hive_model.dart';
import '../../features/invoices/models/invoice_hive_model.dart';
import '../../features/inventory/models/embedded_stock.dart';
import '../../features/stores/models/store.dart';

/// REPOSITORIES SPÉCIALISÉS - Couche de sécurité pour chaque type de données
/// Chaque repository hérite de HiveRepository (typé) pour sécurité maximale

/// Repository pour les ventes en attente (POS offline)
class PendingSalesRepository extends HiveRepository<PendingSale> {
  PendingSalesRepository() : super('pending_sales');

  /// Récupère les ventes pour un magasin spécifique
  Future<List<PendingSale>> getByStoreId(String storeId) async {
    final all = await getAll();
    return all.where((sale) => sale.storeId == storeId).toList();
  }

  /// Calcule le total des ventes en attente pour un magasin
  Future<double> getTotalAmountByStore(String storeId) async {
    final sales = await getByStoreId(storeId);
    double sum = 0.0;
    for (final sale in sales) {
      sum += sale.totalAmount;
    }
    return sum;
  }

  /// Compte les ventes en attente pour un magasin
  Future<int> countByStoreId(String storeId) async {
    final sales = await getByStoreId(storeId);
    return sales.length;
  }
}

class InventoryRepository extends HiveRepository<InventoryItem> {
  InventoryRepository() : super('inventory_items');

  Future<InventoryItem?> getByProductStore({
    required String productId,
    required String storeId,
  }) async {
    final key = InventoryItem.makeId(productId: productId, storeId: storeId);
    return get(key);
  }

  Future<List<InventoryItem>> getByStoreId(String storeId) async {
    final all = await getAll();
    return all.where((i) => i.storeId == storeId).toList();
  }
}

/// Repository pour les magasins
class StoresRepository extends HiveRepository<Store> {
  StoresRepository() : super('stores');

  /// Récupère seulement les magasins actifs
  Future<List<Store>> getActiveStores() async {
    final all = await getAll();
    return all.where((s) => s.isActive).toList();
  }
}

/// Repository pour les produits (inventaire)
class ProductsRepository extends HiveRepository<Product> {
  ProductsRepository() : super('local_products');

  /// Récupère les produits pour un magasin spécifique
  Future<List<Product>> getByStoreId(String storeId) async {
    final all = await getAll();

    final normalizedStoreId = storeId.trim().toLowerCase();

    final filtered = all
        .where(
          (product) => product.storeId.trim().toLowerCase() == normalizedStoreId,
        )
        .toList();
    return filtered;
  }

  /// Recherche des produits par nom ou catégorie
  Future<List<Product>> search(String query, String storeId) async {
    final products = await getByStoreId(storeId);
    final lowerQuery = query.toLowerCase();
    return products
        .where(
          (product) =>
              product.name.toLowerCase().contains(lowerQuery) ||
              product.category.toLowerCase().contains(lowerQuery),
        )
        .toList();
  }

  /// Calcule la valeur totale du stock pour un magasin
  Future<double> getTotalStockValue(String storeId) async {
    final products = await getByStoreId(storeId);
    return products.fold<double>(
      0.0,
      (total, product) => total + (product.price * product.quantity),
    );
  }

  /// Compte les produits en rupture de stock
  Future<int> getLowStockCount(String storeId, {int threshold = 20}) async {
    final products = await getByStoreId(storeId);
    return products.where((product) => product.quantity < threshold).length;
  }

  /// Met à jour le stock d'un produit (sécurisé)
  Future<bool> updateStock(String productId, int newQuantity) async {
    final product = await get(productId);
    if (product == null) return false;

    final updatedProduct = product.copyWith(quantity: newQuantity);
    return await put(productId, updatedProduct);
  }
}

/// Repository pour les commandes en attente
class OrdersRepository extends HiveRepository<OrderHiveModel> {
  OrdersRepository() : super('orders_pending');

  /// Récupère les commandes pour un magasin spécifique
  Future<List<OrderHiveModel>> getByStoreId(String storeId) async {
    final all = await getAll();
    return all.where((order) => order.storeId == storeId).toList();
  }

  /// Récupère les commandes offline pour un magasin
  Future<List<OrderHiveModel>> getOfflineOrders(String storeId) async {
    final orders = await getByStoreId(storeId);
    return orders.where((order) => order.isOffline).toList();
  }

  /// Calcule le total des commandes en attente pour un magasin
  Future<double> getTotalPendingAmount(String storeId) async {
    final orders = await getByStoreId(storeId);
    double sum = 0.0;
    for (final order in orders) {
      sum += order.totalAmount;
    }
    return sum;
  }
}

/// Repository pour les factures
class InvoicesRepository extends HiveRepository<InvoiceHiveModel> {
  InvoicesRepository() : super('invoices');

  /// Récupère les factures pour un magasin spécifique
  Future<List<InvoiceHiveModel>> getByStoreId(String storeId) async {
    final all = await getAll();
    return all.where((invoice) => invoice.storeId == storeId).toList();
  }

  /// Récupère les factures en attente
  Future<List<InvoiceHiveModel>> getPendingInvoices(String storeId) async {
    final invoices = await getByStoreId(storeId);
    return invoices.where((invoice) => invoice.status == 'pending').toList();
  }

  /// Calcule les statistiques des factures pour un magasin
  Future<Map<String, dynamic>> getInvoiceStats(String storeId) async {
    final invoices = await getByStoreId(storeId);

    double totalRevenue = 0.0;
    int paidCount = 0;
    int pendingCount = 0;
    int cancelledCount = 0;

    for (final invoice in invoices) {
      final amount = invoice.totalAmount;
      switch (invoice.status) {
        case 'paid':
          totalRevenue += amount;
          paidCount++;
          break;
        case 'pending':
          pendingCount++;
          break;
        case 'cancelled':
          cancelledCount++;
          break;
      }
    }

    return {
      'totalRevenue': totalRevenue,
      'paidInvoices': paidCount,
      'pendingInvoices': pendingCount,
      'cancelledInvoices': cancelledCount,
      'totalInvoices': invoices.length,
    };
  }
}

/// Repository pour le stock embarqué (chargements pour tournées)
class EmbeddedStockRepository extends HiveRepository<EmbeddedStock> {
  EmbeddedStockRepository() : super('embedded_stock');

  /// Récupère le stock embarqué actif pour un utilisateur
  Future<List<EmbeddedStock>> getActiveByUser(String userId) async {
    final all = await getAll();
    return all.where((stock) => stock.userId == userId && stock.isActive).toList();
  }

  /// Récupère tout le stock embarqué pour un utilisateur (actif et clôturé)
  Future<List<EmbeddedStock>> getAllByUser(String userId) async {
    final all = await getAll();
    return all.where((stock) => stock.userId == userId).toList();
  }

  /// Vérifie si un produit est déjà chargé pour un utilisateur actif
  Future<EmbeddedStock?> getActiveByProduct(String productId, String userId) async {
    final activeStocks = await getActiveByUser(userId);
    try {
      return activeStocks.firstWhere((stock) => stock.productId == productId);
    } catch (e) {
      return null; // Produit pas trouvé
    }
  }

  /// Calcule le stock embarqué total pour un utilisateur
  Future<Map<String, dynamic>> getEmbeddedStockSummary(String userId) async {
    final activeStocks = await getActiveByUser(userId);

    int totalLoaded = 0;
    int totalRemaining = 0;
    int totalSold = 0;

    for (final stock in activeStocks) {
      totalLoaded += stock.loadedQty;
      totalRemaining += stock.currentQty;
      totalSold += stock.soldQty;
    }

    return {
      'totalLoaded': totalLoaded,
      'totalRemaining': totalRemaining,
      'totalSold': totalSold,
      'productCount': activeStocks.length,
    };
  }

  /// Clôture une tournée (désactive tous les stocks d'un utilisateur)
  Future<void> closeTour(String userId, {String? notes}) async {
    final activeStocks = await getActiveByUser(userId);

    for (final stock in activeStocks) {
      final updatedStock = stock.copyWith(
        isActive: false,
        unloadedAt: DateTime.now(),
        notes: notes,
      );
      await put(stock.id, updatedStock);
    }

    debugPrint('✅ [EMBEDDED] Tournée clôturée pour user $userId: ${activeStocks.length} produits');
  }
}

/// Repository générique pour les données non typées (settings, session, etc.)
class GenericRepository extends HiveRepository<dynamic> {
  GenericRepository(super.boxName);

  /// Sauvegarde une valeur dans un sous-objet
  Future<bool> saveNested(
    String parentKey,
    String childKey,
    dynamic value,
  ) async {
    final parentRaw = await get(parentKey);
    final parent = SafeCast.toMap(parentRaw) ?? <String, dynamic>{};
    final updated = Map<String, dynamic>.from(parent);
    updated[childKey] = value;
    return await put(parentKey, updated);
  }

  /// Récupère une valeur dans un sous-objet
  Future<dynamic> getNested(String parentKey, String childKey) async {
    final parentRaw = await get(parentKey);
    final parent = SafeCast.toMap(parentRaw);
    return parent?[childKey];
  }

  /// Vérifie si une clé existe dans un sous-objet
  Future<bool> hasNested(String parentKey, String childKey) async {
    final parentRaw = await get(parentKey);
    final parent = SafeCast.toMap(parentRaw);
    return parent?.containsKey(childKey) ?? false;
  }
}

class DynamicRepository extends HiveRepository<dynamic> {
  DynamicRepository(super.boxName);
}

/// PROVIDERS POUR L'INJECTION DE DÉPENDANCES
/// Utiliser avec Provider ou GetIt pour injecter les repositories

class HiveRepositoryProvider {
  // Singleton instances pour éviter les ouvertures multiples
  static final PendingSalesRepository _pendingSales = PendingSalesRepository();
  static final DebtsRepository _debts = DebtsRepository();
  static final ProductsRepository _products = ProductsRepository();
  static final InventoryRepository _inventory = InventoryRepository();
  static final OrdersRepository _orders = OrdersRepository();
  static final InvoicesRepository _invoices = InvoicesRepository();
  static final EmbeddedStockRepository _embeddedStock = EmbeddedStockRepository();
  static final StoresRepository _stores = StoresRepository();
  static final GenericRepository _settings = GenericRepository('settings');
  static final DynamicRepository _session = DynamicRepository('current_user');

  // Getters pour accéder aux repositories
  static PendingSalesRepository get pendingSales => _pendingSales;
  static DebtsRepository get debts => _debts;
  static ProductsRepository get products => _products;
  static InventoryRepository get inventory => _inventory;
  static OrdersRepository get orders => _orders;
  static InvoicesRepository get invoices => _invoices;
  static EmbeddedStockRepository get embeddedStock => _embeddedStock;
  static StoresRepository get stores => _stores;
  static GenericRepository get settings => _settings;
  static DynamicRepository get session => _session;

  /// Initialise TOUS les repositories de manière sécurisée
  static Future<bool> initializeAll() async {
    final results = await Future.wait([
      _pendingSales.initialize(),
      _debts.initialize(),
      _products.initialize(),
      _inventory.initialize(),
      _orders.initialize(),
      _invoices.initialize(),
      _embeddedStock.initialize(),
      _stores.initialize(),
      _settings.initialize(),
      _session.initialize(),
    ]);

    // Tous doivent réussir
    return results.every((success) => success);
  }

  /// Ferme TOUS les repositories
  static Future<void> closeAll() async {
    await Future.wait([
      _pendingSales.close(),
      _debts.close(),
      _products.close(),
      _inventory.close(),
      _orders.close(),
      _invoices.close(),
      _embeddedStock.close(),
      _stores.close(),
      _settings.close(),
      _session.close(),
    ]);
  }
}
