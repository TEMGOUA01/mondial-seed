import 'package:untitled/features/inventory/models/product.dart';

/// Interface pour l'accès aux produits
/// Définit les opérations disponibles sur les produits
abstract class IProductRepository {
  /// Calcule le stock actuel d'un produit basé sur les mouvements
  Future<int> calculateCurrentStock(String productId, String storeId);

  /// Met à jour les métriques du dashboard
  Future<void> updateDashboardMetrics(String storeId);

  /// Récupère un produit par son ID
  Future<Product?> getProduct(String productId);
}
