import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:untitled/features/inventory/models/stock_movement.dart';
import 'package:untitled/features/sales/models/cart_item.dart';

/// Interface pour la gestion des mouvements de stock
abstract class IStockMovementRepository {
  /// Applique un mouvement de stock (seule source autorisée de modification du stock)
  Future<bool> applyStockMovement({
    required String productId,
    required String storeId,
    required StockMovementType type,
    required int quantity,
    required String createdBy,
    String? comment,
  });

  /// Traite une vente complète avec mouvements de stock
  Future<void> processSale({
    required String saleId,
    required String storeId,
    required String userId,
    required double totalAmount,
    required int itemCount,
    required DateTime createdAt,
    required List<CartItem> cartItems,
    required WriteBatch batch,
  });

  /// Vérifie s'il y a des mouvements de stock en attente de synchronisation
  Future<bool> hasPendingMovements(String storeId);

  /// Synchronise les mouvements de stock en attente vers Firestore
  Future<bool> syncPendingMovements(String storeId);

  /// Retourne le nombre de mouvements synchronisés récemment
  Future<int> getSyncedMovementsCount(String storeId);
}
