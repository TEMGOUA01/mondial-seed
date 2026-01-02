import 'package:untitled/features/sales/models/cart_item.dart';

/// Interface pour la gestion des ventes
/// Définit les opérations de création et gestion des ventes
abstract class ISaleRepository {
  /// Crée une vente en ligne avec synchronisation immédiate
  /// Gère Firestore + mouvements de stock de manière atomique
  Future<String> createOnlineSale({
    required String storeId,
    required String userId,
    required List<CartItem> cartItems,
    required double totalAmount,
    required DateTime createdAt,
  });

  /// Crée une vente hors ligne (stockée localement)
  /// Sera synchronisée plus tard
  Future<String> createOfflineSale({
    required String storeId,
    required String userId,
    required List<CartItem> cartItems,
    required double totalAmount,
  });

  /// Récupère une vente par son ID
  Future<SaleModel?> getSaleById(String saleId);

  /// Vérifie s'il y a des ventes en attente de synchronisation
  Future<bool> hasPendingSales(String storeId);

  /// Synchronise les ventes offline en attente
  Future<bool> syncPendingSales(String storeId);

  /// Retourne le nombre de ventes synchronisées récemment
  Future<int> getSyncedSalesCount(String storeId);
}

/// Stub pour SaleModel - sera remplacé par l'import réel
class SaleModel {
  // Stub - à remplacer par le vrai modèle
}