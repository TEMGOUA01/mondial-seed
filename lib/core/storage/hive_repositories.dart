import 'package:flutter/foundation.dart';
import 'hive_repository.dart';

// IMPORTS DES MODÈLES
import '../../features/sales/models/pending_sale.dart';
import '../../features/inventory/models/product.dart';
import '../../features/orders/models/order_hive_model.dart';
import '../../features/invoices/models/invoice_hive_model.dart';

/// REPOSITORIES SPÉCIALISÉS - Couche de sécurité pour chaque type de données
/// Chaque repository hérite de HiveRepository<T> pour sécurité maximale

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

/// Repository pour les produits (inventaire)
class ProductsRepository extends HiveRepository<Product> {
  ProductsRepository() : super('local_products');

  /// Récupère les produits pour un magasin spécifique
  Future<List<Product>> getByStoreId(String storeId) async {
    final all = await getAll();

    // 🔍 DEBUG: Afficher le contenu brut de la box avant filtrage
    debugPrint('🔍 ProductsRepository: CONTENU BRUT DE LA BOX local_products:');
    if (all.isEmpty) {
      debugPrint('🔍 ProductsRepository: ❌ BOX VIDE - Aucun produit dans Hive');
    } else {
      debugPrint('🔍 ProductsRepository: ✅ ${all.length} produits dans Hive:');
      for (var i = 0; i < all.length && i < 5; i++) { // Afficher max 5 premiers
        final product = all[i];
        debugPrint('🔍 ProductsRepository:   - ID: ${product.id}, Name: ${product.name}, StoreId: ${product.storeId}, Quantity: ${product.quantity}');
      }
      if (all.length > 5) {
        debugPrint('🔍 ProductsRepository:   ... et ${all.length - 5} autres produits');
      }
    }

    final filtered = all
        .where((product) => product.storeId == storeId)
        .toList();
    debugPrint(
      '🔍 ProductsRepository: ${all.length} produits totaux, ${filtered.length} pour storeId "$storeId"',
    );
    if (all.isNotEmpty && filtered.isEmpty) {
      debugPrint(
        '🔍 ProductsRepository: StoreIds disponibles: ${all.map((p) => p.storeId).toSet()}',
      );
    }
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

/// Repository générique pour les données non typées (settings, session, etc.)
class GenericRepository extends HiveRepository<Map<String, dynamic>> {
  GenericRepository(String boxName) : super(boxName);

  /// Sauvegarde une valeur dans un sous-objet
  Future<bool> saveNested(
    String parentKey,
    String childKey,
    dynamic value,
  ) async {
    final parent = await get(parentKey) ?? <String, dynamic>{};
    final updated = Map<String, dynamic>.from(parent);
    updated[childKey] = value;
    return await put(parentKey, updated);
  }

  /// Récupère une valeur dans un sous-objet
  Future<dynamic> getNested(String parentKey, String childKey) async {
    final parent = await get(parentKey);
    return parent?[childKey];
  }

  /// Vérifie si une clé existe dans un sous-objet
  Future<bool> hasNested(String parentKey, String childKey) async {
    final parent = await get(parentKey);
    return parent?.containsKey(childKey) ?? false;
  }
}

/// PROVIDERS POUR L'INJECTION DE DÉPENDANCES
/// Utiliser avec Provider ou GetIt pour injecter les repositories

class HiveRepositoryProvider {
  // Singleton instances pour éviter les ouvertures multiples
  static final PendingSalesRepository _pendingSales = PendingSalesRepository();
  static final ProductsRepository _products = ProductsRepository();
  static final OrdersRepository _orders = OrdersRepository();
  static final InvoicesRepository _invoices = InvoicesRepository();
  static final GenericRepository _settings = GenericRepository('settings');
  static final GenericRepository _session = GenericRepository('current_user');

  // Getters pour accéder aux repositories
  static PendingSalesRepository get pendingSales => _pendingSales;
  static ProductsRepository get products => _products;
  static OrdersRepository get orders => _orders;
  static InvoicesRepository get invoices => _invoices;
  static GenericRepository get settings => _settings;
  static GenericRepository get session => _session;

  /// Initialise TOUS les repositories de manière sécurisée
  static Future<bool> initializeAll() async {
    final results = await Future.wait([
      _pendingSales.initialize(),
      _products.initialize(),
      _orders.initialize(),
      _invoices.initialize(),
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
      _products.close(),
      _orders.close(),
      _invoices.close(),
      _settings.close(),
      _session.close(),
    ]);
  }
}
